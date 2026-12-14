@tool
extends RefCounted
## Resolves where the addon keeps its on-disk cache.
##
## The cache lives in the *editor's* per-user cache dir rather than under
## `user://`. In the editor `user://` is project-scoped, and since the API key
## is stored globally in EditorSettings a project-scoped cache would re-download
## every asset pack once per project. Matching the key's scope keeps one copy.
##
## All paths returned here are absolute OS paths, which FileAccess, DirAccess
## and ZIPReader all accept.

const ItchConst = preload("res://addons/itch_library_viewer/core/itch_const.gd")

const COVERS_SUBDIR: String = "covers"
const DOWNLOADS_SUBDIR: String = "downloads"


## Absolute path to the addon's cache root, created on demand by ensure_dirs().
static func cache_root() -> String:
	var base: String = ""
	if Engine.is_editor_hint():
		var paths: EditorPaths = EditorInterface.get_editor_paths()
		if is_instance_valid(paths):
			base = paths.get_cache_dir()
	if base.is_empty():
		base = OS.get_cache_dir()
	if base.is_empty():
		base = OS.get_user_data_dir()
	return base.path_join(ItchConst.ADDON_ID)


## Library snapshot path, keyed by a hash of the API key.
##
## Hashing the key (rather than naming the file after the itch.io user id)
## means the cache can be loaded on startup *before* any network call has told
## us who we are, and swapping accounts automatically switches caches instead
## of reading a stale one. The hash is one-way, so the filename leaks nothing.
static func library_json_path(api_key: String) -> String:
	if api_key.is_empty():
		return cache_root().path_join("library_anonymous.json")
	return cache_root().path_join("library_%s.json" % api_key.sha256_text().substr(0, 16))


static func covers_dir() -> String:
	return cache_root().path_join(COVERS_SUBDIR)


## Cover images are keyed by a hash of their URL so the (long, query-laden)
## itch.zone URLs never hit filesystem name-length limits.
static func cover_path(url: String) -> String:
	var ext: String = url.get_extension().to_lower()
	if ext.is_empty() or ext.length() > 4:
		ext = "img"
	return covers_dir().path_join("%s.%s" % [url.sha256_text().substr(0, 32), ext])


## Where downloaded uploads land. `override` is the user's `download_dir`
## setting; empty means "use the cache root".
static func downloads_dir(override: String = "") -> String:
	if not override.strip_edges().is_empty():
		return override.strip_edges()
	return cache_root().path_join(DOWNLOADS_SUBDIR)


## Final on-disk path for one upload. Namespaced by game id so two packs that
## both ship "assets.zip" cannot collide, and prefixed by upload id so two
## uploads within one game cannot either.
static func download_path(game_id: int, upload_id: int, filename: String, override: String = "") -> String:
	var safe_name: String = sanitize_filename(filename)
	return downloads_dir(override).path_join("%d" % game_id).path_join("%d_%s" % [upload_id, safe_name])


## Creates the cache directory tree. Returns OK or the first failing error.
static func ensure_dirs(download_override: String = "") -> Error:
	for dir_path: String in [cache_root(), covers_dir(), downloads_dir(download_override)]:
		if DirAccess.dir_exists_absolute(dir_path):
			continue
		var err: Error = DirAccess.make_dir_recursive_absolute(dir_path)
		if err != OK:
			return err
	return OK


## Strips path separators and characters that are illegal on Windows/macOS from
## a filename supplied by the API, so a hostile `filename` can never escape its
## directory or produce an unopenable file.
static func sanitize_filename(name: String) -> String:
	var cleaned: String = name.replace("\\", "/").get_file()
	for bad: String in ["<", ">", ":", "\"", "|", "?", "*"]:
		cleaned = cleaned.replace(bad, "_")
	# Strip control characters (including NUL) that some archives smuggle in.
	var out: String = ""
	for i: int in cleaned.length():
		if cleaned.unicode_at(i) >= 32:
			out += cleaned[i]
	out = out.strip_edges()
	while out.begins_with("."):
		out = out.substr(1)
	if out.is_empty():
		out = "unnamed"
	return out.substr(0, 180)


## Total size in bytes of everything under `path`. Used by the "Clear cache"
## button so the user can see what they are about to delete.
static func dir_size_bytes(path: String) -> int:
	if not DirAccess.dir_exists_absolute(path):
		return 0
	var total: int = 0
	for file_name: String in DirAccess.get_files_at(path):
		var file: FileAccess = FileAccess.open(path.path_join(file_name), FileAccess.READ)
		if file != null:
			total += file.get_length()
			file.close()
	for sub_dir: String in DirAccess.get_directories_at(path):
		total += dir_size_bytes(path.path_join(sub_dir))
	return total


## Recursively deletes `path` and everything under it.
static func remove_dir_recursive(path: String) -> Error:
	if not DirAccess.dir_exists_absolute(path):
		return OK
	for file_name: String in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	for sub_dir: String in DirAccess.get_directories_at(path):
		remove_dir_recursive(path.path_join(sub_dir))
	return DirAccess.remove_absolute(path)
