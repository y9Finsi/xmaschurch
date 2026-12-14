@tool
extends RefCounted
## State for one upload download. Handed to the UI row so it can show progress
## without knowing anything about HTTP.

signal progress(downloaded: int, total: int)
signal state_changed(state: State)
## Emitted exactly once when the job reaches a terminal state.
signal finished(job: RefCounted)

enum State {
	QUEUED,
	DOWNLOADING,
	VERIFYING,
	DONE,
	FAILED,
	CANCELLED,
}

var game_id: int = 0
var upload_id: int = 0
var download_key_id: int = 0
var filename: String = ""
var expected_size: int = 0
var expected_md5: String = ""

## Absolute path the finished file lands at, and the partial it is built in.
var target_path: String = ""
var part_path: String = ""

var state: State = State.QUEUED
var downloaded_bytes: int = 0
var total_bytes: int = -1
var error_message: String = ""

var _task: RefCounted = null


func set_state(new_state: State) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)
	if is_terminal():
		finished.emit(self)


func is_terminal() -> bool:
	return state == State.DONE or state == State.FAILED or state == State.CANCELLED


func is_active() -> bool:
	return state == State.QUEUED or state == State.DOWNLOADING or state == State.VERIFYING


func attach_task(task: RefCounted) -> void:
	_task = task


## Drops the reference to the HTTP ticket. Both are RefCounted and the ticket's
## progress connection captures this job, so holding on to each other after the
## transfer ends is a cycle that never gets collected.
func detach_task() -> void:
	_task = null


func cancel() -> void:
	if is_terminal():
		return
	if _task != null:
		_task.cancel()
	# The queue emits `finished` for a cancelled task, so the manager unwinds
	# and deletes the .part there rather than here.


func describe_progress() -> String:
	if total_bytes > 0:
		return "%s / %s" % [String.humanize_size(downloaded_bytes), String.humanize_size(total_bytes)]
	return String.humanize_size(downloaded_bytes)
