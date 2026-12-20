@tool
extends Node
## Runs upload downloads: streams to a .part file, verifies the checksum, then
## atomically renames into place so a half-written file is never mistaken for a
## complete one.

const ItchPaths = preload("res://addons/itch_library_viewer/core/itch_paths.gd")
const ItchHttpQueue = preload("res://addons/itch_library_viewer/core/itch_http_queue.gd")
const ItchApiClient = preload("res://addons/itch_library_viewer/core/itch_api_client.gd")
const ItchSettings = preload("res://addons/itch_library_viewer/core/itch_settings.gd")
const ItchDownloadJob = preload("res://addons/itch_library_viewer/core/itch_download_job.gd")

signal job_started(job: ItchDownloadJob)
signal job_finished(job: ItchDownloadJob)

var _queue: ItchHttpQueue = null
var _client: ItchApiClient = null
var _settings: ItchSettings = null

## upload_id -> ItchDownloadJob, for the jobs that are still running.
var _active: Dictionary = {}


func configure(queue: ItchHttpQueue, client: ItchApiClient, settings: ItchSettings) -> void:
	_queue = queue
	_client = client
	_settings = settings


## Absolute path an upload would land at, whether or not it exists yet.
func path_for(game_id: int, upload_id: int, filename: String) -> String:
	return ItchPaths.download_path(game_id, upload_id, filename, _settings.get_download_dir())


func get_active_job(upload_id: int) -> ItchDownloadJob:
	return _active.get(upload_id, null)


func delete_download(game_id: int, upload_id: int, filename: String) -> void:
	DirAccess.remove_absolute(path_for(game_id, upload_id, filename))


## Starts (or returns the already-running) download for one upload.
func start(game_id: int, download_key_id: int, upload: Dictionary) -> ItchDownloadJob:
	var upload_id: int = int(upload.get("id", 0))
	if _active.has(upload_id):
		return _active[upload_id]

	var job: ItchDownloadJob = ItchDownloadJob.new()
	job.game_id = game_id
	job.upload_id = upload_id
	job.download_key_id = download_key_id
	job.filename = str(upload.get("filename", upload.get("display_name", "download.bin")))
	job.expected_size = int(upload.get("size", 0))
	job.expected_md5 = str(upload.get("md5_hash", "")).strip_edges().to_lower()
	job.target_path = path_for(game_id, upload_id, job.filename)
	job.part_path = job.target_path + ".part"

	_active[upload_id] = job
	job_started.emit(job)
	_run(job)
	return job


func _run(job: ItchDownloadJob) -> void:
	var dir: String = job.target_path.get_base_dir()
	var err: Error = DirAccess.make_dir_recursive_absolute(dir)
	if err != OK and not DirAccess.dir_exists_absolute(dir):
		_fail(job, "Couldn't create %s (%s)." % [dir, error_string(err)])
		return

	# A stale partial from a previous run must not be appended to.
	DirAccess.remove_absolute(job.part_path)

	var url: String = _client.build_download_url(job.upload_id, job.download_key_id)
	# No Authorization header here on purpose — see build_download_url().
	var task: RefCounted = _queue.enqueue(url, PackedStringArray(), job.part_path, 10)
	job.attach_task(task)
	job.set_state(ItchDownloadJob.State.DOWNLOADING)

	# Held in a local so it can be disconnected again: this Callable captures
	# `job`, and `job` holds `task`, so leaving it connected past the transfer
	# forms a RefCounted cycle and leaks both objects per download.
	var on_progress: Callable = func(downloaded: int, total: int) -> void:
		if not is_instance_valid(job):
			return
		job.downloaded_bytes = downloaded
		# Fall back to the size itch.io advertised when there is no Content-Length.
		job.total_bytes = total if total > 0 else job.expected_size
		job.progress.emit(job.downloaded_bytes, job.total_bytes)
	task.progress.connect(on_progress)

	await task.finished

	if task.progress.is_connected(on_progress):
		task.progress.disconnect(on_progress)
	job.detach_task()

	if not is_instance_valid(self):
		return

	if task.cancelled:
		DirAccess.remove_absolute(job.part_path)
		_settle(job, ItchDownloadJob.State.CANCELLED)
		return

	if task.result != HTTPRequest.RESULT_SUCCESS:
		_discard(job, _transport_message(task.result))
		return

	if task.response_code < 200 or task.response_code >= 300:
		_discard(job, _status_message(task.response_code))
		return

	if not FileAccess.file_exists(job.part_path):
		_fail(job, "The download completed but no file was written. Check that %s is writable." % job.part_path.get_base_dir())
		return

	if not await _verify(job):
		return

	DirAccess.remove_absolute(job.target_path)
	err = DirAccess.rename_absolute(job.part_path, job.target_path)
	if err != OK:
		_discard(job, "Couldn't finalise the download (%s)." % error_string(err))
		return

	_settle(job, ItchDownloadJob.State.DONE)


## Compares the finished file against the md5 itch.io advertised. Returns false
## (and fails the job) on a mismatch.
func _verify(job: ItchDownloadJob) -> bool:
	if job.expected_md5.is_empty() or not _settings.get_verify_md5():
		return true

	job.set_state(ItchDownloadJob.State.VERIFYING)
	# FileAccess.get_md5 is synchronous and reads the whole file, so give the
	# UI a frame to paint the "Verifying…" state before it blocks.
	await get_tree().process_frame
	if not is_instance_valid(self):
		return false

	var actual: String = FileAccess.get_md5(job.part_path).to_lower()
	if actual == job.expected_md5:
		return true

	_discard(job, "Checksum mismatch — the download looks corrupt. Try again.")
	return false


## Fails a job and deletes its partial file, so a later run can never mistake
## an abandoned transfer for resumable state.
func _discard(job: ItchDownloadJob, message: String) -> void:
	DirAccess.remove_absolute(job.part_path)
	_fail(job, message)


func _fail(job: ItchDownloadJob, message: String) -> void:
	job.error_message = message
	_settle(job, ItchDownloadJob.State.FAILED)


func _settle(job: ItchDownloadJob, state: ItchDownloadJob.State) -> void:
	_active.erase(job.upload_id)
	job.set_state(state)
	job_finished.emit(job)


func _transport_message(result: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CONNECTION_ERROR:
			return "Lost the connection to itch.io."
		HTTPRequest.RESULT_TIMEOUT:
			return "The download stalled and was abandoned."
		HTTPRequest.RESULT_DOWNLOAD_FILE_CANT_OPEN, HTTPRequest.RESULT_DOWNLOAD_FILE_WRITE_ERROR:
			return "Couldn't write to the download folder. Check permissions and free space."
		HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED:
			return "itch.io redirected too many times."
	return "The download failed (code %d)." % result


func _status_message(code: int) -> String:
	match code:
		401, 403:
			return "itch.io refused the download (%d). Downloads require an unscoped personal API key." % code
		404:
			return "This upload is no longer available (404)."
		429:
			return "Rate limited by itch.io (429). Try again shortly."
	return "itch.io returned %d for this download." % code
