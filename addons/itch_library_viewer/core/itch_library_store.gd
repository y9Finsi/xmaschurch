@tool
extends Node
## Holds the user's owned-keys library: in memory, on disk, and the refresh
## that reconciles the two.
##
## The UI reads from here and never talks to the API client for library data.
## On startup the disk snapshot renders immediately and a network refresh runs
## behind it only if the snapshot is stale, so opening the tab is never a wait.

const ItchConst = preload("res://addons/itch_library_viewer/core/itch_const.gd")
const ItchPaths = preload("res://addons/itch_library_viewer/core/itch_paths.gd")
const ItchApiClient = preload("res://addons/itch_library_viewer/core/itch_api_client.gd")
const ItchApiResult = preload("res://addons/itch_library_viewer/core/itch_api_result.gd")
const ItchSettings = preload("res://addons/itch_library_viewer/core/itch_settings.gd")

## The in-memory library changed (loaded from disk, or a refresh completed).
signal library_changed()
signal refresh_started()
signal refresh_progress(loaded: int)
signal refresh_finished(count: int, was_partial: bool)
signal refresh_failed(result: RefCounted)

var _client: ItchApiClient = null
var _settings: ItchSettings = null

var _entries: Array[Dictionary] = []
var _fetched_at: int = 0
var _refreshing: bool = false
## Bumped on every refresh so a superseded run discards its own results rather
## than racing the newer one.
var _generation: int = 0
## game_id -> Array[Dictionary]. Session-only: build ids change often and the
## payload is small, so there is nothing worth persisting.
var _uploads_cache: Dictionary = {}


func configure(client: ItchApiClient, settings: ItchSettings) -> void:
	_client = client
	_settings = settings
	if not _client.owned_keys_page_loaded.is_connected(_on_page_loaded):
		_client.owned_keys_page_loaded.connect(_on_page_loaded)


# --- Accessors -------------------------------------------------------------

func get_entries() -> Array[Dictionary]:
	return _entries


func is_empty() -> bool:
	return _entries.is_empty()


func is_refreshing() -> bool:
	return _refreshing


func is_stale() -> bool:
	if _fetched_at <= 0:
		return true
	var ttl: int = _settings.get_cache_ttl_seconds() if is_instance_valid(_settings) else 86400
	return Time.get_unix_time_from_system() - _fetched_at > ttl


## Human-readable age of the snapshot, for the toolbar.
func describe_age() -> String:
	if _fetched_at <= 0:
		return "never refreshed"
	var seconds: int = int(Time.get_unix_time_from_system()) - _fetched_at
	if seconds < 60:
		return "updated just now"
	if seconds < 3600:
		return "updated %d min ago" % (seconds / 60)
	if seconds < 86400:
		return "updated %d h ago" % (seconds / 3600)
	return "updated %d d ago" % (seconds / 86400)


# --- Disk cache ------------------------------------------------------------

func _cache_path() -> String:
	return ItchPaths.library_json_path(_settings.get_api_key() if is_instance_valid(_settings) else "")


## Loads the snapshot for the current API key. Returns true if anything loaded.
func load_from_disk() -> bool:
	var path: String = _cache_path()
	if not FileAccess.file_exists(path):
		return false

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	file.close()

	var parser: JSON = JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		push_warning("[itch] Library cache was unreadable; it will be re-fetched.")
		return false

	var payload: Dictionary = parser.data as Dictionary
	# A schema change forces a re-fetch rather than a confusing partial render.
	if int(payload.get("cache_version", -1)) != ItchConst.CACHE_VERSION:
		return false

	var raw_entries: Variant = payload.get("entries", null)
	if not (raw_entries is Array):
		return false

	_entries = []
	for entry: Variant in raw_entries as Array:
		if entry is Dictionary:
			_entries.append(entry)
	_fetched_at = int(payload.get("fetched_at", 0))

	library_changed.emit()
	return not _entries.is_empty()


func save_to_disk() -> void:
	var err: Error = ItchPaths.ensure_dirs()
	if err != OK:
		push_error("[itch] Could not create the cache directory: %s" % error_string(err))
		return

	var path: String = _cache_path()
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("[itch] Could not write the library cache to %s (%s)." % [path, error_string(FileAccess.get_open_error())])
		return

	file.store_string(JSON.stringify({
		"cache_version": ItchConst.CACHE_VERSION,
		"fetched_at": _fetched_at,
		"entries": _entries,
	}))
	file.close()


## Deletes the on-disk snapshot for the current key and empties memory.
func clear() -> void:
	DirAccess.remove_absolute(_cache_path())
	_entries = []
	_fetched_at = 0
	_uploads_cache.clear()
	library_changed.emit()


# --- Refresh ---------------------------------------------------------------

## Re-fetches the whole library. Safe to call repeatedly: a second call
## supersedes the first rather than running two fetches at once.
func refresh() -> void:
	if not is_instance_valid(_client) or not is_instance_valid(_settings):
		return
	if not _settings.has_api_key():
		return

	_generation += 1
	var generation: int = _generation
	_refreshing = true
	refresh_started.emit()

	# Fetched first purely as an auth gate: a bad key fails here, in one request,
	# rather than after walking several pages of the library.
	var profile: ItchApiResult = await _client.fetch_profile()
	if not is_instance_valid(self) or generation != _generation:
		return
	if not profile.ok:
		_refreshing = false
		refresh_failed.emit(profile)
		return

	var library: ItchApiResult = await _client.fetch_all_owned_keys()
	if not is_instance_valid(self) or generation != _generation:
		return

	_refreshing = false

	if not library.ok and not library.is_partial:
		refresh_failed.emit(library)
		return

	var fetched: Array[Dictionary] = []
	for entry: Variant in library.data as Array:
		if entry is Dictionary:
			fetched.append(entry)

	_entries = fetched
	_fetched_at = int(Time.get_unix_time_from_system())
	_uploads_cache.clear()
	save_to_disk()

	library_changed.emit()
	refresh_finished.emit(_entries.size(), library.is_partial)


func _on_page_loaded(_page: int, loaded_so_far: int) -> void:
	refresh_progress.emit(loaded_so_far)


# --- Uploads ---------------------------------------------------------------

## Files for one owned game. Cached for the session so re-selecting an item in
## the grid is instant.
func fetch_uploads(game_id: int, download_key_id: int) -> ItchApiResult:
	if _uploads_cache.has(game_id):
		var cached: ItchApiResult = ItchApiResult.new()
		cached.ok = true
		cached.data = _uploads_cache[game_id]
		return cached

	var result: ItchApiResult = await _client.fetch_uploads(game_id, download_key_id)
	if not is_instance_valid(self):
		return result
	if result.ok:
		_uploads_cache[game_id] = result.data
	return result
