@tool
extends ConfirmationDialog
## Confirms where a downloaded archive should be unpacked, then runs the
## extraction with live progress.

const ItchZipExtractor = preload("res://addons/itch_library_viewer/core/itch_zip_extractor.gd")
const ItchServices = preload("res://addons/itch_library_viewer/core/itch_services.gd")

## Extraction completed; `summary` is the extractor's report.
signal extracted(summary: Dictionary)

@onready var _archive_label: Label = %ArchiveLabel
@onready var _target_edit: LineEdit = %TargetEdit
@onready var _browse_button: Button = %BrowseButton
@onready var _strip_check: CheckBox = %StripRootCheck
@onready var _conflict_option: OptionButton = %ConflictOption
@onready var _preview_label: Label = %PreviewLabel
@onready var _progress: ProgressBar = %Progress
@onready var _progress_label: Label = %ProgressLabel

var _services: ItchServices = null
var _archive_path: String = ""
var _common_root: String = ""
var _file_dialog: EditorFileDialog = null


func _ready() -> void:
	_conflict_option.clear()
	_conflict_option.add_item("Skip existing files", ItchZipExtractor.ConflictPolicy.SKIP_EXISTING)
	_conflict_option.add_item("Overwrite existing files", ItchZipExtractor.ConflictPolicy.OVERWRITE)
	_conflict_option.select(0)

	_browse_button.pressed.connect(_on_browse_pressed)
	_target_edit.text_changed.connect(func(_t: String) -> void: _update_preview())
	_strip_check.toggled.connect(func(_on: bool) -> void: _update_preview())
	confirmed.connect(_on_confirmed)


func configure(services: ItchServices) -> void:
	_services = services


func _exit_tree() -> void:
	if is_instance_valid(_file_dialog):
		_file_dialog.queue_free()
		_file_dialog = null


## Opens the dialog for one archive. `suggested_name` seeds the destination
## folder, normally the sanitised game title.
func open_for(archive_path: String, suggested_dir: String) -> void:
	_archive_path = archive_path
	_archive_label.text = archive_path.get_file()
	_target_edit.text = suggested_dir
	_progress.visible = false
	_progress_label.visible = false
	get_ok_button().disabled = false

	var info: Dictionary = _services.extractor.inspect(archive_path)
	if not bool(info.get("ok", false)):
		_common_root = ""
		_preview_label.text = str(info.get("message", "Couldn't read this archive."))
		_strip_check.visible = false
		get_ok_button().disabled = true
		popup_centered()
		return

	_common_root = str(info.get("common_root", ""))
	# Asset packs are usually wrapped in one redundant folder; offer to drop it
	# and pre-check the box when we can see that is the case.
	_strip_check.visible = not _common_root.is_empty()
	_strip_check.button_pressed = not _common_root.is_empty()
	_strip_check.text = "Strip top-level folder \"%s\"" % _common_root

	_preview_label.set_meta("count", int(info.get("count", 0)))
	_update_preview()
	popup_centered()


func _update_preview() -> void:
	var count: int = int(_preview_label.get_meta("count", 0))
	var target: String = _target_edit.text.strip_edges()
	if target.is_empty():
		_preview_label.text = "Choose a destination folder."
		return
	_preview_label.text = "%d file%s → %s" % [count, "" if count == 1 else "s", target]


func _strip_root() -> String:
	return _common_root if _strip_check.visible and _strip_check.button_pressed else ""


func _on_browse_pressed() -> void:
	if not is_instance_valid(_file_dialog):
		_file_dialog = EditorFileDialog.new()
		_file_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_file_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_DIR
		_file_dialog.title = "Choose a destination inside the project"
		_file_dialog.dir_selected.connect(func(dir: String) -> void:
			_target_edit.text = dir
			_update_preview())
		# Parented to the editor base control so it renders above the main screen.
		EditorInterface.get_base_control().add_child(_file_dialog)
	_file_dialog.popup_centered_ratio(0.6)


func _on_confirmed() -> void:
	var target: String = _target_edit.text.strip_edges()
	if target.is_empty() or _services == null:
		return
	if _services.extractor.is_running():
		return

	get_ok_button().disabled = true
	_progress.visible = true
	_progress.value = 0.0
	_progress_label.visible = true
	_progress_label.text = "Extracting…"

	if not _services.extractor.progress.is_connected(_on_progress):
		_services.extractor.progress.connect(_on_progress)
	if not _services.extractor.finished.is_connected(_on_finished):
		_services.extractor.finished.connect(_on_finished)
	if not _services.extractor.failed.is_connected(_on_failed):
		_services.extractor.failed.connect(_on_failed)

	var policy: ItchZipExtractor.ConflictPolicy = _conflict_option.get_selected_id() as ItchZipExtractor.ConflictPolicy
	_services.extractor.extract(_archive_path, target, _strip_root(), policy)


func _on_progress(done: int, total: int) -> void:
	_progress.max_value = maxi(1, total)
	_progress.value = done
	_progress_label.text = "Extracting %d / %d…" % [done, total]


func _on_finished(summary: Dictionary) -> void:
	get_ok_button().disabled = false
	_progress.visible = false
	_progress_label.visible = false
	hide()
	extracted.emit(summary)


func _on_failed(message: String) -> void:
	get_ok_button().disabled = false
	_progress.visible = false
	_progress_label.text = message
	_progress_label.visible = true
