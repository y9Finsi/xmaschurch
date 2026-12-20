@tool
extends Node
## Typed wrapper over the addon's EditorSettings entries.
##
## In the editor these live under `itch_library_viewer/` in Editor Settings —
## per-user, shared across every project, and never written into project.godot
## so an API key can't be committed by accident.
##
## Outside the editor (the headless smoke test) EditorSettings does not exist,
## so the key is read from the ITCH_API_KEY environment variable and everything
## else falls back to its default. That is what lets the whole service layer be
## exercised without an editor.

signal api_key_changed(new_key: String)

const SETTINGS_PREFIX: String = "itch_library_viewer/"

const KEY_API_KEY: String = SETTINGS_PREFIX + "api_key"
const KEY_CACHE_TTL_HOURS: String = SETTINGS_PREFIX + "cache_ttl_hours"
const KEY_DEFAULT_CLASSIFICATION: String = SETTINGS_PREFIX + "default_classification"
const KEY_DOWNLOAD_DIR: String = SETTINGS_PREFIX + "download_dir"
const KEY_DEFAULT_EXTRACT_DIR: String = SETTINGS_PREFIX + "default_extract_dir"
const KEY_VERIFY_MD5: String = SETTINGS_PREFIX + "verify_md5"
const KEY_THUMBNAIL_SIZE: String = SETTINGS_PREFIX + "thumbnail_size"
const KEY_RESCAN_AFTER_EXTRACT: String = SETTINGS_PREFIX + "rescan_after_extract"

const ENV_API_KEY: String = "ITCH_API_KEY"

## key -> [default_value, PropertyHint, hint_string]
const DEFAULTS: Dictionary = {
	KEY_API_KEY: ["", PROPERTY_HINT_PASSWORD, ""],
	KEY_CACHE_TTL_HOURS: [24, PROPERTY_HINT_RANGE, "1,720,1"],
	KEY_DEFAULT_CLASSIFICATION: ["assets", PROPERTY_HINT_ENUM, "all,assets,tool,game,soundtrack,game_mod,book,comic,physical_game,other"],
	KEY_DOWNLOAD_DIR: ["", PROPERTY_HINT_GLOBAL_DIR, ""],
	KEY_DEFAULT_EXTRACT_DIR: ["res://itch_assets", PROPERTY_HINT_DIR, ""],
	KEY_VERIFY_MD5: [true, PROPERTY_HINT_NONE, ""],
	KEY_THUMBNAIL_SIZE: [128, PROPERTY_HINT_RANGE, "64,256,8"],
	KEY_RESCAN_AFTER_EXTRACT: [true, PROPERTY_HINT_NONE, ""],
}

var _editor_settings: EditorSettings = null
var _last_api_key: String = ""


## _enter_tree, not _ready: the plugin builds the service layer during its own
## _enter_tree and reads settings immediately afterwards, before _ready runs.
func _enter_tree() -> void:
	if not Engine.is_editor_hint():
		return
	_editor_settings = EditorInterface.get_editor_settings()
	if not is_instance_valid(_editor_settings):
		push_warning("[itch] EditorSettings unavailable; using defaults.")
		return
	_register_defaults()
	_last_api_key = get_api_key()
	if not _editor_settings.settings_changed.is_connected(_on_editor_settings_changed):
		_editor_settings.settings_changed.connect(_on_editor_settings_changed)


func _exit_tree() -> void:
	if is_instance_valid(_editor_settings) and _editor_settings.settings_changed.is_connected(_on_editor_settings_changed):
		_editor_settings.settings_changed.disconnect(_on_editor_settings_changed)


## Seeds any missing setting with its default and (re-)registers the property
## metadata that makes it render nicely in Editor Settings. The metadata is not
## persisted by Godot, so this must run on every _enter_tree().
func _register_defaults() -> void:
	for key: String in DEFAULTS:
		var spec: Array = DEFAULTS[key]
		if not _editor_settings.has_setting(key):
			_editor_settings.set_setting(key, spec[0])
		_editor_settings.set_initial_value(key, spec[0], false)
		_editor_settings.add_property_info({
			"name": key,
			"type": typeof(spec[0]),
			"hint": spec[1],
			"hint_string": spec[2],
		})


func _on_editor_settings_changed() -> void:
	var current: String = get_api_key()
	if current != _last_api_key:
		_last_api_key = current
		api_key_changed.emit(current)


## Reads one setting, falling back to its registered default. Never returns a
## value of a different type than the default, so callers can trust the cast.
func get_value(key: String) -> Variant:
	var fallback: Variant = DEFAULTS[key][0] if DEFAULTS.has(key) else null
	if not is_instance_valid(_editor_settings) or not _editor_settings.has_setting(key):
		return fallback
	var value: Variant = _editor_settings.get_setting(key)
	if fallback == null:
		return value
	# Numeric settings can come back as either int or float depending on how
	# they were edited; treat those as interchangeable rather than discarding
	# the user's value and silently reverting to the default.
	if _is_numeric(value) and _is_numeric(fallback):
		return value
	if typeof(value) != typeof(fallback):
		return fallback
	return value


static func _is_numeric(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT


func set_value(key: String, value: Variant) -> void:
	if not is_instance_valid(_editor_settings):
		push_warning("[itch] Cannot persist '%s' outside the editor." % key)
		return
	_editor_settings.set_setting(key, value)
	if key == KEY_API_KEY:
		_last_api_key = str(value)
		api_key_changed.emit(_last_api_key)


# --- Typed accessors -------------------------------------------------------

func get_api_key() -> String:
	if not Engine.is_editor_hint() or not is_instance_valid(_editor_settings):
		return OS.get_environment(ENV_API_KEY).strip_edges()
	return str(get_value(KEY_API_KEY)).strip_edges()


func set_api_key(key: String) -> void:
	set_value(KEY_API_KEY, key.strip_edges())


func has_api_key() -> bool:
	return not get_api_key().is_empty()


func get_cache_ttl_seconds() -> int:
	return int(get_value(KEY_CACHE_TTL_HOURS)) * 3600


func get_default_classification() -> String:
	return str(get_value(KEY_DEFAULT_CLASSIFICATION))


func get_download_dir() -> String:
	return str(get_value(KEY_DOWNLOAD_DIR))


func get_default_extract_dir() -> String:
	return str(get_value(KEY_DEFAULT_EXTRACT_DIR))


func get_verify_md5() -> bool:
	return bool(get_value(KEY_VERIFY_MD5))


func get_thumbnail_size() -> int:
	return int(get_value(KEY_THUMBNAIL_SIZE))


func get_rescan_after_extract() -> bool:
	return bool(get_value(KEY_RESCAN_AFTER_EXTRACT))


## Replaces the API key with a placeholder anywhere it appears. Every log line,
## error message and URL the addon emits goes through this.
func redact(text: String) -> String:
	var key: String = get_api_key()
	if key.length() < 6:
		return text
	return text.replace(key, "<api-key>")
