@tool
extends Node
## Extracts a downloaded asset pack into the project.
##
## Two things matter here beyond "unzip it":
##
## 1. Archive entry names are attacker-controlled data. Every one is sanitized
##    and confined to the target directory before a single byte is written.
## 2. Extraction is spread across frames under a time budget, so unpacking a
##    few thousand sprites does not freeze the editor.

signal progress(done: int, total: int)
## `summary` matches the shape returned by inspect(), plus counts.
signal finished(summary: Dictionary)
signal failed(message: String)

enum ConflictPolicy {
	SKIP_EXISTING,
	OVERWRITE,
}

## Milliseconds of each frame we are willing to spend unpacking.
const FRAME_BUDGET_MSEC: int = 12

## Archive members that are packaging noise rather than content.
const JUNK_PREFIXES: Array[String] = ["__MACOSX/"]
const JUNK_NAMES: Array[String] = [".DS_Store", "Thumbs.db", "desktop.ini"]

var _reader: ZIPReader = null
var _entries: PackedStringArray = PackedStringArray()
var _index: int = 0
var _target_dir: String = ""
var _strip_root: String = ""
var _policy: ConflictPolicy = ConflictPolicy.SKIP_EXISTING
var _extracted: int = 0
var _skipped_existing: int = 0
var _rejected: Array[String] = []
var _errors: Array[String] = []
var _running: bool = false


func is_running() -> bool:
	return _running


# --- Inspection ------------------------------------------------------------

## Reads the archive's table of contents without extracting anything, so the
## dialog can show a file count and pre-select "strip top-level folder".
##
## Returns {ok, message, files, count, common_root}.
func inspect(zip_path: String) -> Dictionary:
	var reader: ZIPReader = ZIPReader.new()
	if reader.open(zip_path) != OK:
		return {"ok": false, "message": "This file isn't a valid ZIP archive.", "files": PackedStringArray(), "count": 0, "common_root": ""}

	var files: PackedStringArray = _content_entries(reader)
	reader.close()

	return {
		"ok": true,
		"message": "",
		"files": files,
		"count": files.size(),
		"common_root": common_root(files),
	}


## The single top-level directory shared by every entry, or "" if there isn't
## one. Asset packs are very often wrapped in a redundant folder.
static func common_root(files: PackedStringArray) -> String:
	if files.is_empty():
		return ""
	var root: String = ""
	for entry: String in files:
		var normalized: String = entry.replace("\\", "/")
		var slash: int = normalized.find("/")
		if slash <= 0:
			return ""
		var candidate: String = normalized.substr(0, slash)
		if root.is_empty():
			root = candidate
		elif root != candidate:
			return ""
	return root


# --- Extraction ------------------------------------------------------------

## Begins extraction. Progress arrives via `progress`, and exactly one of
## `finished` or `failed` fires.
func extract(zip_path: String, target_dir: String, strip_root: String = "",
		policy: ConflictPolicy = ConflictPolicy.SKIP_EXISTING) -> void:
	if _running:
		failed.emit("An extraction is already running.")
		return

	_reader = ZIPReader.new()
	if _reader.open(zip_path) != OK:
		# Dropped rather than closed: close() on a reader that never opened is
		# an error in itself, and would print one into the Output dock.
		_reader = null
		_abort("This file isn't a valid ZIP archive.")
		return

	_target_dir = normalize_dir(target_dir)
	if _target_dir.is_empty():
		_abort("Pick a destination folder first.")
		return

	var err: Error = _make_dir(_target_dir)
	if err != OK:
		_abort("Couldn't create %s (%s)." % [_target_dir, error_string(err)])
		return

	_entries = _content_entries(_reader)
	_strip_root = strip_root
	_policy = policy
	_index = 0
	_extracted = 0
	_skipped_existing = 0
	_rejected = []
	_errors = []
	_running = true
	set_process(true)


## Closes the archive and reports why it could not be unpacked. Only for
## failures before extraction starts, when nothing has been written yet.
func _abort(message: String) -> void:
	_teardown()
	failed.emit(message)


## The archive members worth extracting: real files, minus the packaging noise
## that macOS and Windows leave behind.
static func _content_entries(reader: ZIPReader) -> PackedStringArray:
	var files: PackedStringArray = PackedStringArray()
	for entry: String in reader.get_files():
		if not _is_junk(entry) and not entry.ends_with("/"):
			files.append(entry)
	return files


func _process(_delta: float) -> void:
	if not _running:
		set_process(false)
		return

	var deadline: int = Time.get_ticks_msec() + FRAME_BUDGET_MSEC
	while _index < _entries.size() and Time.get_ticks_msec() < deadline:
		_extract_one(_entries[_index])
		_index += 1

	progress.emit(_index, _entries.size())

	if _index >= _entries.size():
		var summary: Dictionary = {
			"extracted": _extracted,
			"skipped_existing": _skipped_existing,
			"rejected": _rejected.duplicate(),
			"errors": _errors.duplicate(),
			"target_dir": _target_dir,
			"total": _entries.size(),
		}
		_teardown()
		finished.emit(summary)


func _extract_one(entry: String) -> void:
	var relative: String = entry.replace("\\", "/")

	if not _strip_root.is_empty():
		var prefix: String = _strip_root + "/"
		if relative.begins_with(prefix):
			relative = relative.substr(prefix.length())
		if relative.is_empty():
			return

	var destination: String = safe_destination(relative, _target_dir)
	if destination.is_empty():
		_rejected.append(entry)
		return

	if FileAccess.file_exists(destination):
		if _policy == ConflictPolicy.SKIP_EXISTING:
			_skipped_existing += 1
			return

	# Directories are created from the sanitized destination, never from the
	# raw entry name, so a hostile path cannot mkdir its way out of the target.
	var parent: String = destination.get_base_dir()
	var err: Error = _make_dir(parent)
	if err != OK and not DirAccess.dir_exists_absolute(parent):
		_errors.append("%s: %s" % [entry, error_string(err)])
		return

	var file: FileAccess = FileAccess.open(destination, FileAccess.WRITE)
	if file == null:
		_errors.append("%s: %s" % [entry, error_string(FileAccess.get_open_error())])
		return
	file.store_buffer(_reader.read_file(entry))
	file.close()
	_extracted += 1


func _teardown() -> void:
	_running = false
	set_process(false)
	if _reader != null:
		_reader.close()
		_reader = null
	_entries = PackedStringArray()


# --- Path safety -----------------------------------------------------------

## Maps an archive entry to an absolute destination inside `target_dir`, or
## returns "" if the entry cannot be placed there safely.
##
## Rejects: parent traversal ("../x", "a/../../x"), absolute paths, Windows
## drive prefixes, and control characters. Everything is resolved with
## simplify_path() first and then required to still sit under the target, which
## catches encodings of traversal that a naive "contains .." check would miss.
static func safe_destination(entry: String, target_dir: String) -> String:
	var relative: String = entry.replace("\\", "/")

	for i: int in relative.length():
		if relative.unicode_at(i) < 32:
			return ""

	# Windows drive prefix, e.g. "C:/evil.txt".
	if relative.length() >= 2 and relative[1] == ":":
		return ""

	while relative.begins_with("/"):
		relative = relative.substr(1)
	if relative.is_empty():
		return ""

	for segment: String in relative.split("/"):
		if segment == "..":
			return ""

	var root: String = normalize_dir(target_dir)
	var joined: String = root.path_join(relative).simplify_path()
	if not joined.begins_with(root + "/"):
		return ""
	return joined


## Trailing-slash-free, simplified form of a directory path.
##
## Leaves a bare scheme ("res://", "user://") alone: stripping its trailing
## slashes would turn it into "res:", which then fails every containment check.
static func normalize_dir(path: String) -> String:
	var normalized: String = path.strip_edges().replace("\\", "/").simplify_path()
	if normalized.ends_with("://"):
		return normalized
	while normalized.length() > 1 and normalized.ends_with("/"):
		normalized = normalized.substr(0, normalized.length() - 1)
	return normalized


static func _make_dir(path: String) -> Error:
	if DirAccess.dir_exists_absolute(path):
		return OK
	return DirAccess.make_dir_recursive_absolute(path)


static func _is_junk(entry: String) -> bool:
	var normalized: String = entry.replace("\\", "/")
	for prefix: String in JUNK_PREFIXES:
		if normalized.begins_with(prefix):
			return true
	return JUNK_NAMES.has(normalized.get_file())
