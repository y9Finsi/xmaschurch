@tool
extends PanelContainer
## One downloadable file belonging to a selected library item.
##
## Drives its own download job and reports upward when the user wants the
## finished archive extracted into the project.

const ItchConst = preload("res://addons/itch_library_viewer/core/itch_const.gd")
const ItchServices = preload("res://addons/itch_library_viewer/core/itch_services.gd")
const ItchDownloadJob = preload("res://addons/itch_library_viewer/core/itch_download_job.gd")

## The user asked to unpack `archive_path` into the project.
signal extract_requested(archive_path: String, upload: Dictionary)

@onready var _name_label: Label = %NameLabel
@onready var _meta_label: Label = %MetaLabel
@onready var _progress: ProgressBar = %Progress
@onready var _progress_label: Label = %ProgressLabel
@onready var _download_button: Button = %DownloadButton
@onready var _cancel_button: Button = %CancelButton
@onready var _extract_button: Button = %ExtractButton
@onready var _show_button: Button = %ShowButton
@onready var _delete_button: Button = %DeleteButton
@onready var _message_label: Label = %MessageLabel

var _services: ItchServices = null
var _game_id: int = 0
var _download_key_id: int = 0
var _upload: Dictionary = {}
var _job: ItchDownloadJob = null


func _ready() -> void:
	_download_button.pressed.connect(_on_download_pressed)
	_cancel_button.pressed.connect(_on_cancel_pressed)
	_extract_button.pressed.connect(_on_extract_pressed)
	_show_button.pressed.connect(_on_show_pressed)
	_delete_button.pressed.connect(_on_delete_pressed)


func setup(services: ItchServices, game_id: int, download_key_id: int, upload: Dictionary) -> void:
	_services = services
	_game_id = game_id
	_download_key_id = download_key_id
	_upload = upload

	var display: String = str(upload.get("display_name", "")).strip_edges()
	if display.is_empty():
		display = str(upload.get("filename", "Unnamed file"))
	_name_label.text = display

	_meta_label.text = " · ".join(_meta_parts())

	# Reattach to an already-running job, so switching away from an item and
	# back does not lose the progress bar.
	var running: ItchDownloadJob = _services.downloads.get_active_job(int(upload.get("id", 0)))
	if running != null:
		_attach(running)
	else:
		_refresh_buttons()


func _meta_parts() -> PackedStringArray:
	var parts: PackedStringArray = PackedStringArray()
	var size: int = int(_upload.get("size", 0))
	if size > 0:
		parts.append(String.humanize_size(size))

	var traits: Variant = _upload.get("traits", null)
	if traits is Array:
		var platforms: PackedStringArray = ItchConst.platform_names(traits as Array)
		if not platforms.is_empty():
			parts.append(", ".join(platforms))

	var filename: String = str(_upload.get("filename", ""))
	if not filename.is_empty() and filename != _name_label.text:
		parts.append(filename)
	return parts


func _archive_path() -> String:
	return _services.downloads.path_for(_game_id, int(_upload.get("id", 0)), str(_upload.get("filename", "download.bin")))


func _is_downloaded() -> bool:
	return FileAccess.file_exists(_archive_path())


func _looks_like_zip() -> bool:
	return str(_upload.get("filename", "")).to_lower().ends_with(".zip")


func _refresh_buttons() -> void:
	var active: bool = _job != null and _job.is_active()
	var downloaded: bool = _is_downloaded()

	_download_button.visible = not active and not downloaded
	_cancel_button.visible = active
	_extract_button.visible = not active and downloaded and _looks_like_zip()
	_show_button.visible = not active and downloaded
	_delete_button.visible = not active and downloaded
	_progress.visible = active
	_progress_label.visible = active

	if downloaded and not active:
		_set_message("Downloaded.", false)


func _set_message(text: String, is_error: bool) -> void:
	_message_label.text = text
	_message_label.visible = not text.is_empty()
	_message_label.modulate = Color(1, 0.45, 0.45) if is_error else Color(1, 1, 1, 0.6)


# --- Download --------------------------------------------------------------

func _on_download_pressed() -> void:
	if _services == null:
		return
	_set_message("", false)
	_attach(_services.downloads.start(_game_id, _download_key_id, _upload))


func _attach(job: ItchDownloadJob) -> void:
	_job = job
	if not job.progress.is_connected(_on_job_progress):
		job.progress.connect(_on_job_progress)
	if not job.state_changed.is_connected(_on_job_state_changed):
		job.state_changed.connect(_on_job_state_changed)
	_on_job_state_changed(job.state)
	_on_job_progress(job.downloaded_bytes, job.total_bytes)


func _on_cancel_pressed() -> void:
	if _job != null:
		_job.cancel()


func _on_job_progress(downloaded: int, total: int) -> void:
	if not is_instance_valid(self) or _job == null:
		return
	if total > 0:
		_progress.max_value = total
		_progress.value = downloaded
		_progress.indeterminate = false
	else:
		# No Content-Length: show bytes moved rather than a lying percentage.
		_progress.indeterminate = true
	_progress_label.text = _job.describe_progress()


func _on_job_state_changed(state: ItchDownloadJob.State) -> void:
	if not is_instance_valid(self) or _job == null:
		return
	match state:
		ItchDownloadJob.State.QUEUED:
			_set_message("Queued…", false)
		ItchDownloadJob.State.DOWNLOADING:
			_set_message("", false)
		ItchDownloadJob.State.VERIFYING:
			_set_message("Verifying checksum…", false)
		ItchDownloadJob.State.DONE:
			_set_message("Downloaded.", false)
		ItchDownloadJob.State.FAILED:
			_set_message(_job.error_message, true)
		ItchDownloadJob.State.CANCELLED:
			_set_message("Cancelled.", false)

	if _job.is_terminal():
		_job = null
	_refresh_buttons()


# --- Post-download actions -------------------------------------------------

func _on_extract_pressed() -> void:
	extract_requested.emit(_archive_path(), _upload)


func _on_show_pressed() -> void:
	OS.shell_open("file://" + _archive_path().get_base_dir())


func _on_delete_pressed() -> void:
	_services.downloads.delete_download(_game_id, int(_upload.get("id", 0)), str(_upload.get("filename", "")))
	_set_message("", false)
	_refresh_buttons()
