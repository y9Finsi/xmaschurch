@tool
extends Node
## A small pool of HTTPRequest nodes fronted by a priority FIFO.
##
## HTTPRequest must live in the scene tree and can only serve one request at a
## time, so every network call in the addon goes through one of these. Callers
## get a ticket back and `await` it, which yields to the editor's main loop —
## nothing here blocks, and there are no threads to reason about.
##
## The HTTPRequest slots are created in code rather than declared in the scene
## because the pool size is configurable per queue; the queues themselves are
## declared in itch_services.tscn.

const ItchHttpTask = preload("res://addons/itch_library_viewer/core/itch_http_task.gd")

## Transport failures worth another attempt. Everything else either succeeded
## or failed in a way a retry cannot fix.
const RETRYABLE_RESULTS: Array[int] = [
	HTTPRequest.RESULT_CANT_CONNECT,
	HTTPRequest.RESULT_CANT_RESOLVE,
	HTTPRequest.RESULT_TIMEOUT,
	HTTPRequest.RESULT_CONNECTION_ERROR,
]

## Concurrent in-flight requests.
@export var slot_count: int = 1
## Seconds before a request is abandoned. 0 disables it (used for downloads,
## which are guarded by the stall watchdog instead).
@export var timeout_seconds: float = 30.0
@export var accept_gzip: bool = true
## Minimum gap between dispatches, to stay well clear of API rate limits.
@export var min_interval_msec: int = 0
@export var max_attempts: int = 3
## Fail a transfer whose byte count has not moved for this long. Only applied
## while a body is actually streaming.
@export var stall_timeout_seconds: float = 60.0


class Slot extends RefCounted:
	var request: HTTPRequest = null
	var task: RefCounted = null
	var last_bytes: int = -1
	var last_change_msec: int = 0
	## The exact bound Callable connected to request_completed. Kept because a
	## bound Callable cannot be looked up by its unbound method, and because
	## cancel_request() does not emit the signal — so the one-shot connection
	## survives and must be torn down by hand or the next dispatch double-connects.
	var connection: Callable = Callable()


var _slots: Array[Slot] = []
## Every ticket handed out and not yet finished.
##
## Callers `await task.finished`, and those awaits nest — the detail panel
## awaits the library store, which awaits the API client, which awaits the
## ticket. If a ticket is ever dropped without emitting, it is freed, its
## connections die, and every function state up that chain is released; each
## waiter then reports "Object was deleted while awaiting a callback" on repeat.
## Holding a strong reference until `finished` fires makes that impossible.
var _live: Array[RefCounted] = []
var _pending: Array[RefCounted] = []
## Tasks waiting out a retry backoff: [{task, ready_msec}].
var _retry_queue: Array[Dictionary] = []
var _last_dispatch_msec: int = 0
var _pump_scheduled: bool = false
var _shutting_down: bool = false
## Drives the rate-limit gate and retry backoff. A Timer node rather than
## `await create_timer()` because an awaited SceneTreeTimer leaves a suspended
## coroutine behind if it never fires — on shutdown, or when the editor quits
## mid-backoff.
var _tick: Timer = null


## _enter_tree, not _ready: the plugin builds the service layer during its own
## _enter_tree, so _ready does not run until later and the pool must already
## exist if the UI enqueues immediately.
func _enter_tree() -> void:
	set_process(false)
	_shutting_down = false
	if not _slots.is_empty():
		return
	for i: int in maxi(1, slot_count):
		var slot: Slot = Slot.new()
		slot.request = HTTPRequest.new()
		slot.request.name = "Slot%d" % i
		slot.request.use_threads = false
		slot.request.accept_gzip = accept_gzip
		slot.request.timeout = timeout_seconds
		slot.request.max_redirects = 8
		add_child(slot.request)
		_slots.append(slot)

	if _tick == null:
		_tick = Timer.new()
		_tick.name = "Tick"
		_tick.wait_time = 0.05
		_tick.one_shot = false
		_tick.timeout.connect(_pump)
		add_child(_tick)


func _exit_tree() -> void:
	shutdown()


## Last line of defence. If the queue is freed while anything is still
## outstanding — a hot-reload of a @tool script, say — settle every ticket
## first so no coroutine is left awaiting an object that is about to vanish.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_finish_all_live()


func _finish_all_live() -> void:
	# _abort() mutates _live, so iterate a copy.
	for task: RefCounted in _live.duplicate():
		_abort(task, true)
	_live.clear()


## Queues a request and returns its ticket. Never returns null.
func enqueue(url: String, headers: PackedStringArray = PackedStringArray(),
		download_path: String = "", priority: int = 0) -> RefCounted:
	var task: RefCounted = ItchHttpTask.new()
	_live.append(task)
	task.url = url
	task.headers = headers
	task.download_path = download_path
	task.priority = priority
	if _shutting_down:
		_abort(task, false)
		return task
	_pending.append(task)
	_schedule_pump()
	return task


## Cancels everything queued and in flight.
##
## `immediate` finishes queued tickets synchronously instead of deferring them.
## Teardown must use it: the plugin calls shutdown() and then queue_free()s the
## queue in the same frame, so a deferred finish would be dropped and every
## coroutine sitting on `await task.finished` would be orphaned. Finishing now
## lets them unwind while their objects are still alive.
func cancel_all(immediate: bool = false) -> void:
	var queued: Array[RefCounted] = _pending.duplicate()
	for waiting: Dictionary in _retry_queue:
		queued.append(waiting["task"])
	_pending.clear()
	_retry_queue.clear()
	for task: RefCounted in queued:
		_abort(task, immediate)

	for slot: Slot in _slots:
		if slot.task != null:
			slot.task.cancelled = true
			slot.request.cancel_request()
			_release(slot, HTTPRequest.RESULT_REQUEST_FAILED)


func shutdown() -> void:
	_shutting_down = true
	cancel_all(true)
	# Anything the cancel sweep missed (a slot whose HTTPRequest never called
	# back, for instance) still has to be settled.
	_finish_all_live()
	set_process(false)
	if is_instance_valid(_tick):
		_tick.stop()


func is_busy() -> bool:
	if not _pending.is_empty() or not _retry_queue.is_empty():
		return true
	for slot: Slot in _slots:
		if slot.task != null:
			return true
	return false


# --- Dispatch --------------------------------------------------------------

func _schedule_pump() -> void:
	if _pump_scheduled:
		return
	_pump_scheduled = true
	_pump.call_deferred()


func _pump() -> void:
	_pump_scheduled = false
	if _shutting_down:
		return

	_promote_ready_retries()

	while not _pending.is_empty():
		var slot: Slot = _free_slot()
		if slot == null:
			break

		var since: int = Time.get_ticks_msec() - _last_dispatch_msec
		if min_interval_msec > 0 and since < min_interval_msec:
			# Rate-limit gate: come back on the next tick rather than spinning.
			_start_tick()
			return

		var task: RefCounted = _take_next()
		if task == null:
			break
		if task.cancelled:
			_abort(task, true)
			continue

		_dispatch(slot, task)

	if _pending.is_empty() and _retry_queue.is_empty():
		_stop_tick()


## Moves tasks whose backoff has elapsed back onto the pending queue.
func _promote_ready_retries() -> void:
	if _retry_queue.is_empty():
		return
	var now: int = Time.get_ticks_msec()
	var still_waiting: Array[Dictionary] = []
	for waiting: Dictionary in _retry_queue:
		if int(waiting["ready_msec"]) <= now:
			_pending.append(waiting["task"])
		else:
			still_waiting.append(waiting)
	_retry_queue = still_waiting


func _start_tick() -> void:
	if is_instance_valid(_tick) and _tick.is_stopped() and not _shutting_down:
		_tick.start()


func _stop_tick() -> void:
	if is_instance_valid(_tick) and not _tick.is_stopped():
		_tick.stop()


func _dispatch(slot: Slot, task: RefCounted) -> void:
	slot.task = task
	slot.last_bytes = -1
	slot.last_change_msec = Time.get_ticks_msec()
	_last_dispatch_msec = slot.last_change_msec

	slot.request.download_file = task.download_path
	slot.connection = _on_request_completed.bind(slot)
	slot.request.request_completed.connect(slot.connection, CONNECT_ONE_SHOT)

	var err: Error = slot.request.request(task.url, task.headers, task.method)
	if err != OK:
		_release(slot, HTTPRequest.RESULT_CANT_CONNECT)
		return

	set_process(true)


## Drops the slot's connection, disconnecting it if it has not already fired.
##
## Clearing the stored Callable matters even when the disconnect is a no-op: it
## is bound to the slot, so a slot holding on to it references itself and the
## pair never gets collected.
func _clear_connection(slot: Slot) -> void:
	if slot.connection.is_valid() and slot.request.request_completed.is_connected(slot.connection):
		slot.request.request_completed.disconnect(slot.connection)
	slot.connection = Callable()


func _free_slot() -> Slot:
	for slot: Slot in _slots:
		if slot.task == null:
			return slot
	return null


## Highest priority first, oldest first within a priority.
func _take_next() -> RefCounted:
	if _pending.is_empty():
		return null
	var best: int = 0
	for i: int in range(1, _pending.size()):
		if _pending[i].priority > _pending[best].priority:
			best = i
	return _pending.pop_at(best)


# --- Completion ------------------------------------------------------------

func _on_request_completed(result: int, response_code: int, headers: PackedStringArray,
		body: PackedByteArray, slot: Slot) -> void:
	var task: RefCounted = slot.task
	if task == null:
		return

	_clear_connection(slot)

	if not task.cancelled and _should_retry(result, response_code) and task.attempt + 1 < max_attempts:
		var delay: float = _retry_delay(task.attempt, headers)
		slot.task = null
		task.attempt += 1
		# A partially written download must not be resumed from.
		if not task.download_path.is_empty():
			DirAccess.remove_absolute(task.download_path)
		_requeue_after(task, delay)
		_schedule_pump()
		return

	_release(slot, result, response_code, headers, body)


func _release(slot: Slot, result: int, response_code: int = 0,
		headers: PackedStringArray = PackedStringArray(),
		body: PackedByteArray = PackedByteArray()) -> void:
	_clear_connection(slot)
	var task: RefCounted = slot.task
	slot.task = null
	slot.last_bytes = -1
	if task != null:
		_finish(task, result, response_code, headers, body)
	if not is_busy():
		set_process(false)
	_schedule_pump()


## Settles a task that never got a transport — cancelled, superseded, or caught
## by a shutdown.
##
## `immediate` finishes it synchronously. Teardown must use that, because the
## queue is freed in the same frame and a deferred call would simply never run,
## orphaning every coroutine sitting on `await task.finished`. Everywhere else
## defers, because a cancel can land in the same frame as the enqueue — before
## the caller has reached its `await` — and a signal emitted before that await
## is missed entirely.
func _abort(task: RefCounted, immediate: bool) -> void:
	task.cancelled = true
	if immediate:
		_finish(task, HTTPRequest.RESULT_REQUEST_FAILED)
	else:
		_finish.call_deferred(task, HTTPRequest.RESULT_REQUEST_FAILED)


func _finish(task: RefCounted, result: int, response_code: int = 0,
		headers: PackedStringArray = PackedStringArray(),
		body: PackedByteArray = PackedByteArray()) -> void:
	if task.is_done:
		return
	task.is_done = true
	_live.erase(task)
	task.result = result
	task.response_code = response_code
	task.response_headers = headers
	task.body = body
	task.finished.emit(task)


func _requeue_after(task: RefCounted, seconds: float) -> void:
	if _shutting_down or task.cancelled:
		_abort(task, true)
		return
	_retry_queue.append({
		"task": task,
		"ready_msec": Time.get_ticks_msec() + int(seconds * 1000.0),
	})
	_start_tick()


func _should_retry(result: int, response_code: int) -> bool:
	if RETRYABLE_RESULTS.has(result):
		return true
	if result != HTTPRequest.RESULT_SUCCESS:
		return false
	return response_code == 429 or response_code >= 500


## Exponential backoff with jitter, honouring Retry-After when the server sends it.
func _retry_delay(attempt: int, headers: PackedStringArray) -> float:
	for header: String in headers:
		if header.to_lower().begins_with("retry-after:"):
			var raw: String = header.substr(12).strip_edges()
			if raw.is_valid_int():
				return clampf(float(raw.to_int()), 1.0, 60.0)
	return minf(float(1 << attempt) + randf(), 30.0)


# --- Progress / stall watchdog --------------------------------------------

func _process(_delta: float) -> void:
	var any_active: bool = false
	var now: int = Time.get_ticks_msec()

	for slot: Slot in _slots:
		if slot.task == null:
			continue
		any_active = true

		if slot.task.cancelled:
			slot.request.cancel_request()
			_release(slot, HTTPRequest.RESULT_REQUEST_FAILED)
			continue

		var downloaded: int = slot.request.get_downloaded_bytes()
		if downloaded != slot.last_bytes:
			slot.last_bytes = downloaded
			slot.last_change_msec = now
			slot.task.progress.emit(downloaded, slot.request.get_body_size())
		elif stall_timeout_seconds > 0.0 and downloaded > 0 \
				and now - slot.last_change_msec > int(stall_timeout_seconds * 1000.0):
			slot.request.cancel_request()
			_release(slot, HTTPRequest.RESULT_TIMEOUT)

	if not any_active:
		set_process(false)
