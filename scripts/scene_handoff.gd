extends Node
## One actual destination draw is required before releasing the cover.
## The opaque cover lives above gameplay, outside SceneTree.current_scene.
signal destination_drawn(path: String)
signal destination_revealed(path: String)
signal transition_finished(path: String, result: Error)
signal start_dawn_flight

const Dawn := preload("res://scenes/dreams/dream_0/dawn_effect.gd")
const SnowWake := preload("res://scenes/dreams/snow_road/dream3_wake_profile.gd")
const SnowSound := preload("res://scenes/dreams/snow_road/dream3_wake_sound.gd")
const WorldStream := preload("res://scripts/world_scene_stream.gd")
const SNOW_ROAD_MORNING := &"snow_road_morning"
const SNOW_ROAD := "res://scenes/dreams/dream_3.tscn"
const DREAM_DAWN := &"dream1_dawn"
const MORNING := &"morning"
const NORMAL := &"normal"
const NORMAL_CLOSE := .42
const NORMAL_REVEAL := .44
const MenuLoadingCover := preload("res://scenes/ui/main_menu/game_loading_cover.gd")
const TITLE_MENU := "res://scenes/ui/main_menu/main_menu.tscn"
const NEW_GAME := "res://main.tscn"
const SWAP_LIMIT_MS := 10_000
const FIRST_DRAW_LIMIT_MS := 2200
const TITLE_PREFETCH_DRAW_LIMIT_MS := 500
const WAKE_ACTOR_LIMIT_MS := 8000
const PREFETCH_TTL_USEC := 12_000_000
const MENU_PREFETCH_TTL_USEC := 45_000_000
const STARTUP_TRACE_FILE := "user://xmaschurch-last-startup.log"
const STARTUP_PIPELINE_MONITORS := [
	Performance.PIPELINE_COMPILATIONS_CANVAS,
	Performance.PIPELINE_COMPILATIONS_MESH,
	Performance.PIPELINE_COMPILATIONS_SURFACE,
	Performance.PIPELINE_COMPILATIONS_DRAW,
	Performance.PIPELINE_COMPILATIONS_SPECIALIZATION,
]

# Worker progress is coarse under scheduling/driver compilation. A short
# fixed deadline mislabels cold loads as broken, but a worker can also stall.
class ResourceWatch:
	const IDLE_MS := 120_000
	const HARD_MS := 180_000
	const PROGRESS_EPSILON := .0001

	var started_ms: int
	var last_progress_ms: int
	var furthest := 0.0
	var mesh_pipeline_count: int
	var timeout := &""

	func _init(now_ms: int, pipeline_count: int) -> void:
		started_ms = now_ms
		last_progress_ms = now_ms
		mesh_pipeline_count = pipeline_count

	func hard_expired(now_ms: int) -> bool:
		if now_ms - started_ms >= HARD_MS:
			timeout = &"absolute"
		return timeout == &"absolute"

	func timed_out(now_ms: int, ratio: float, pipeline_count: int) -> bool:
		if hard_expired(now_ms):
			return true
		if is_finite(ratio) and clampf(ratio, 0.0, 1.0) > furthest + PROGRESS_EPSILON:
			furthest = clampf(ratio, 0.0, 1.0)
			last_progress_ms = now_ms
		if pipeline_count > mesh_pipeline_count:
			mesh_pipeline_count = pipeline_count
			last_progress_ms = now_ms
		if now_ms - last_progress_ms >= IDLE_MS:
			timeout = &"inactive"
		return not timeout.is_empty()

	func piece_completed(now_ms: int) -> void:
		last_progress_ms = now_ms
		furthest = 0.0


var busy := false
var _destination := ""
var _origin := ""
var _style := NORMAL
var _panel: ColorRect
var _layer: CanvasLayer
var _draw_index := 0
var _dawn_paused_by_cover := false
var _actors: Dictionary = {}
var _snow_sound: Node
var _snow_rising_actor := 0
var _origin_mouse := Input.MOUSE_MODE_VISIBLE
var _title_quit_source_id := 0
var _prefetch_path := ""
var _prefetch_source := 0
var _prefetch_expires := 0
var _world_prefetch_expires: Dictionary[String, int] = {}
var _local_world_requests: Dictionary[String, int] = {}
var _world_arrival_chunks: Dictionary[String, Node3D] = {}
var _world_arrival_paths: PackedStringArray = []
var _menu_loading: MenuLoadingCover
var _draining: Dictionary[String, bool] = {}
var _menu_trace: FileAccess
var _menu_trace_scene_hook: Callable
var _menu_trace_pre_hook: Callable
var _menu_trace_post_hook: Callable


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	_layer = CanvasLayer.new()
	_layer.name = "PersistentSceneCover"
	_layer.layer = 100
	add_child(_layer)
	_panel = ColorRect.new()
	_panel.name = "OpaqueCover"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.hide()


func _input(event: InputEvent) -> void:
	if busy:
		var pause_router := get_node_or_null("/root/DebugMenu")
		if is_instance_valid(pause_router) and pause_router.is_pause_press(event):
			pause_router.defer_pause_after_transition()
		get_viewport().set_input_as_handled()


func covering(path: String) -> bool:
	return busy and path == _destination


func coming_from(path: String) -> bool:
	return busy and path == _origin


func dream_dawn_arrival() -> bool:
	return busy and _style == DREAM_DAWN


func snow_road_arrival() -> bool:
	return busy and _style == SNOW_ROAD_MORNING and _origin == SNOW_ROAD


func snow_road_rise_begin(player: Node) -> void:
	if snow_road_arrival() and is_instance_valid(player):
		_snow_rising_actor = player.get_instance_id()
		_gate_actor(player)


func snow_road_rise_finished(player: Node) -> void:
	if is_instance_valid(player) and _snow_rising_actor == player.get_instance_id():
		_snow_rising_actor = 0


func snow_road_linen() -> void:
	if is_instance_valid(_snow_sound):
		_snow_sound.sit_up()


## Start reading the one known destination during an authored lead-in.
## This is not a scene change; state, loading cover, audio and input are untouched.
func prepare(path: String, retention_usec := PREFETCH_TTL_USEC) -> void:
	if busy or not _prefetch_path.is_empty():
		return
	# Other authored flows can already own a request. Never take their ticket early.
	if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return
	var source := get_tree().current_scene
	if not _request_packed(path):
		return
	_prefetch_path = path
	_prefetch_source = source.get_instance_id() if is_instance_valid(source) else 0
	_prefetch_expires = Time.get_ticks_usec() + retention_usec
	set_process(true)


## Native title prefetch is optional, and cannot start before menu paint.
func prepare_title_start(title: Node) -> void:
	var tree := get_tree()
	await tree.process_frame
	await tree.process_frame
	if not _title_prefetch_matches(tree, title):
		return
	if DisplayServer.get_name() != "headless" and not await _await_title_prefetch_draw(tree, title):
		return
	if _title_prefetch_matches(tree, title):
		prepare(NEW_GAME, MENU_PREFETCH_TTL_USEC)


func _title_prefetch_matches(tree: SceneTree, title: Node) -> bool:
	return is_instance_valid(title) and tree.current_scene == title and not busy \
			and _title_quit_source_id != title.get_instance_id()


## Never destroy a live Godot resource loader beneath its own dependency parser.
## The exit button is the only caller: do not claim a gameplay/scene-change ticket.
func finish_title_prefetch_for_quit(title: Node) -> void:
	var tree := get_tree()
	if not is_instance_valid(title) or tree.current_scene != title or busy:
		return
	_title_quit_source_id = title.get_instance_id()
	if _prefetch_source != _title_quit_source_id or _prefetch_path != NEW_GAME:
		return
	var path := _prefetch_path
	_clear_prefetch()
	_draining.erase(path)
	# Keep the event loop responsive. A stalled driver must not make Quit hang.
	var deadline := Time.get_ticks_msec() + 4000
	var status := ResourceLoader.load_threaded_get_status(path)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and Time.get_ticks_msec() < deadline:
		await tree.process_frame
		status = ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_LOADED or status == ResourceLoader.THREAD_LOAD_FAILED:
		ResourceLoader.load_threaded_get(path)
		await tree.process_frame


func _await_title_prefetch_draw(tree: SceneTree, title: Node) -> bool:
	if not DisplayServer.window_can_draw():
		return false
	var painted := [false]
	var flag_painted := func() -> void: painted[0] = true
	var deadline := Time.get_ticks_msec() + TITLE_PREFETCH_DRAW_LIMIT_MS
	RenderingServer.frame_post_draw.connect(flag_painted, CONNECT_ONE_SHOT)
	while not painted[0] and _title_prefetch_matches(tree, title) and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	if RenderingServer.frame_post_draw.is_connected(flag_painted):
		RenderingServer.frame_post_draw.disconnect(flag_painted)
	# If the window does not paint or Start is already underway just skip
	# prefetch; the button can always open its own bounded background ticket.
	return painted[0] and _title_prefetch_matches(tree, title)


## An authored dream can warm the incoming day's art while its ending plays.
## On an unrelated level or ordinary title start the manifest is empty.
func prepare_world_return(path: String) -> void:
	if not busy:
		_prepare_overlapping_world_chunk(WorldStream.required_for(path, _story_day_after_night()))


func request_world_return_base(path: String) -> bool:
	return _request_packed(path)


func _story_day_after_night() -> int:
	return GameState.day + int(GameState.phase == GameState.Phase.NIGHT)


func _prepare_overlapping_world_chunk(planned: PackedStringArray) -> void:
	if not TapePreferences.use_parallel_scene_loading() or planned.is_empty():
		return
	var chunk := planned[0]
	# At most one extra standalone worker alongside the main package.
	if _world_prefetch_expires.is_empty() or _world_prefetch_expires.has(chunk):
		_request_world_chunk(chunk)


func _request_world_chunk(chunk: String) -> bool:
	if not _request_packed(chunk):
		return false
	_draining.erase(chunk)
	_world_prefetch_expires[chunk] = Time.get_ticks_usec() + MENU_PREFETCH_TTL_USEC
	set_process(true)
	return true


## Load a room owned by the current world, without a new cover or scene swap.
## A simultaneous route owns the outstanding ticket; the old world must not
## collect it ahead of that route or join a still-running worker on the main thread.
func load_local_world_pack(path: String, owner: Node) -> PackedScene:
	var tree := get_tree()
	if busy or not is_instance_valid(owner) or tree.current_scene != owner \
			or _local_world_requests.has(path) or not _request_world_chunk(path):
		return null
	var owner_id := owner.get_instance_id()
	_local_world_requests[path] = owner_id
	var watch := ResourceWatch.new(_menu_load_clock(), _load_mesh_pipeline_count())
	var progress := []
	var status := _menu_load_status(path, progress)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if busy or not _arrival_is_current(tree, owner_id):
			_local_world_requests.erase(path)
			return null
		if watch.timed_out(_menu_load_clock(), _reported_progress(progress), _load_mesh_pipeline_count()):
			_local_world_requests.erase(path)
			_world_prefetch_expires.erase(path)
			_abandon_load(path)
			return null
		await tree.process_frame
		status = _menu_load_status(path, progress)
	_local_world_requests.erase(path)
	if busy or not _arrival_is_current(tree, owner_id):
		return null
	_world_prefetch_expires.erase(path)
	if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return null
	return ResourceLoader.load_threaded_get(path) as PackedScene


func take_prepared_world_chunk(path: String) -> Node3D:
	var piece: Node3D = _world_arrival_chunks.get(path)
	_world_arrival_chunks.erase(path)
	return piece


func _collect_world_chunks(story_paths: PackedStringArray, tree: SceneTree, watch: ResourceWatch) -> bool:
	for chunk: String in story_paths:
		# Balanced starts this only after the base loaded. Parallel reuses
		# the one available earlier ticket, without ever starting it twice.
		if not _request_world_chunk(chunk):
			return false
		var packed := await _await_packed(chunk, tree, watch)
		_world_prefetch_expires.erase(chunk)
		if packed == null or not packed.can_instantiate():
			return false
		# Prepare one whole authored subtree per frame. Never attach a
		# half-built chunk, and keep construction out of the world's enter.
		await tree.process_frame
		if watch.hard_expired(_menu_load_clock()):
			return false
		var piece := packed.instantiate() as Node3D
		if piece == null:
			return false
		_world_arrival_chunks[chunk] = piece
	return true


## Incoming scene logic can hold its loud cues/timeline until the cover is gone.
## A failed transfer also wakes the waiter; it must not start a failed arrival.
func wait_until_revealed(scene: Node) -> bool:
	if not is_instance_valid(scene):
		return false
	var scene_id := scene.get_instance_id()
	var path := scene.scene_file_path
	if not covering(path):
		return not busy and get_tree().current_scene == scene
	var finished: Array = await transition_finished
	return int(finished[1]) == OK and str(finished[0]) == path and _arrival_is_current(get_tree(), scene_id)


func _process(_delta: float) -> void:
	for chunk: String in _world_prefetch_expires.keys():
		if not _local_world_requests.has(chunk) and chunk not in _world_arrival_paths \
				and Time.get_ticks_usec() >= _world_prefetch_expires[chunk]:
			_world_prefetch_expires.erase(chunk)
			_abandon_load(chunk)
	for path: String in _draining.keys():
		if busy and path == _destination:
			continue
		var pending := ResourceLoader.load_threaded_get_status(path)
		if pending != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			if pending != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				ResourceLoader.load_threaded_get(path)
			_draining.erase(path)
	if _prefetch_path.is_empty():
		set_process(not _draining.is_empty() or not _world_prefetch_expires.is_empty())
		return
	if busy and _destination == _prefetch_path:
		return
	var source := get_tree().current_scene
	var source_id := source.get_instance_id() if is_instance_valid(source) else 0
	if source_id == _prefetch_source and Time.get_ticks_usec() < _prefetch_expires:
		return
	# A skipped lead-in must not block the main thread or pin a loaded pack.
	_abandon_load(_prefetch_path)


func _clear_prefetch() -> void:
	_prefetch_path = ""
	set_process(not _draining.is_empty() or not _world_prefetch_expires.is_empty())


func _abandon_load(path: String) -> void:
	_draining[path] = true
	if _prefetch_path == path:
		_clear_prefetch()
	set_process(true)


func _request_packed(path: String) -> bool:
	if not ResourceLoader.exists(path, "PackedScene"):
		return false
	# Do not increment the request count for an already warm/loading scene.
	var pending := ResourceLoader.load_threaded_get_status(path)
	if pending == ResourceLoader.THREAD_LOAD_FAILED:
		ResourceLoader.load_threaded_get(path)
	elif pending != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		return true
	# Nested dependency fan-out can lock Godot's main thread before any
	# UI or watchdog runs. Never use it; overlap only separate pack tickets.
	return ResourceLoader.load_threaded_request(path, "PackedScene", false) == OK


func _await_packed(path: String, tree: SceneTree, watch: ResourceWatch) -> PackedScene:
	var progress := []
	var status := _menu_load_status(path, progress)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if watch.timed_out(_menu_load_clock(), _reported_progress(progress), _load_mesh_pipeline_count()):
			_abandon_load(path)
			return null
		await tree.process_frame
		status = _menu_load_status(path, progress)
	var scene: PackedScene
	if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		scene = ResourceLoader.load_threaded_get(path) as PackedScene
	if _prefetch_path == path:
		_clear_prefetch()
	if scene != null:
		watch.piece_completed(_menu_load_clock())
	# No synchronous fallback: it would make the cover and timeout unresponsive.
	return scene


func go_snow_road(path: String, father: bool, departure: Callable, before_load: Callable) -> Error:
	return await go(path, SNOW_ROAD_MORNING, before_load, false, null, departure, father)


## The story callback runs only after Godot accepts the scene switch, under
## the opaque cover and before the destination enters the tree.
func go(path: String, style := NORMAL, before_load := Callable(), already_black := false,
		cached: PackedScene = null, departure := Callable(), father := false, arrival_day := -1) -> Error:
	if busy:
		return ERR_BUSY
	busy = true
	_destination = path
	var source := get_tree().current_scene
	_origin = source.scene_file_path if is_instance_valid(source) else ""
	var source_id := source.get_instance_id() if is_instance_valid(source) else 0
	_style = style
	_draining.erase(path)
	_origin_mouse = Input.mouse_mode
	if style == NORMAL and _origin == TITLE_MENU and path == NEW_GAME:
		return await _go_from_title(path, before_load)
	_gate_actor()
	_panel.color = Color.BLACK if already_black else Color(0.0, 0.0, 0.0, 0.0)
	_panel.show()
	# Overlap disk/dependency loading with the departure/fade, never with the
	# story commit. Destination instantiation and its first draw are still fenced.
	var load_watch := ResourceWatch.new(_menu_load_clock(), _load_mesh_pipeline_count())
	var snow_cut := style == SNOW_ROAD_MORNING
	var next_day_wake := before_load.is_valid() and style in [DREAM_DAWN, MORNING, SNOW_ROAD_MORNING]
	var story_day := arrival_day if arrival_day >= 0 else (_story_day_after_night() if next_day_wake else GameState.day)
	if cached == null and not _request_packed(path):
		_release(ERR_CANT_OPEN)
		return ERR_CANT_OPEN
	_world_arrival_paths = WorldStream.required_for(path, story_day)
	_prepare_overlapping_world_chunk(_world_arrival_paths)
	if snow_cut:
		_snow_sound = SnowSound.new()
		_snow_sound.name = "Day4MatchSound"
		add_child(_snow_sound)
		if departure.is_valid():
			await departure.call(_snow_sound)
		if not already_black:
			if not father:
				_panel.material = SnowWake.family_cover()
			await _alpha(1.0, SnowWake.FATHER_CLOSE if father else SnowWake.FAMILY_CLOSE)
			_panel.material = null
	elif not already_black:
		await _alpha(1.0, NORMAL_CLOSE if style == NORMAL else .61)

	var tree := get_tree()
	var scene := cached
	if scene == null:
		scene = await _await_packed(path, tree, load_watch)
	else:
		load_watch.piece_completed(_menu_load_clock())
	if scene == null or not scene.can_instantiate():
		var failure := ERR_TIMEOUT if not load_watch.timeout.is_empty() else ERR_CANT_OPEN
		push_warning("[Xmaschurch handoff] cannot load %s (code=%d, reason=%s)" % [path, failure, load_watch.timeout])
		await _alpha(0.0, .22)
		_release(failure)
		return failure
	# Streamed story packs join the same bounded load, before state is
	# committed and before any view, quests or collision can see the arrival.
	if not await _collect_world_chunks(_world_arrival_paths, tree, load_watch):
		var failure := ERR_TIMEOUT if not load_watch.timeout.is_empty() else ERR_CANT_OPEN
		push_warning("[Xmaschurch handoff] cannot prepare story assets for %s (code=%d, reason=%s)" % [path, failure, load_watch.timeout])
		await _alpha(0.0, .22)
		_release(failure)
		return failure
	# This one authored flight and the existing bell should not silently
	# elapse while a new renderer/scene is still producing its first frame.
	if style == DREAM_DAWN and not tree.paused:
		_dawn_paused_by_cover = true
		tree.paused = true
	var result := _change_scene_and_commit(tree, scene, before_load)
	if result != OK:
		await _alpha(0.0, .22)
		_release(result)
		return result
	var loaded := await _await_arrival(tree, path, source_id)
	if not is_instance_valid(loaded):
		push_warning("[Xmaschurch handoff] destination never entered: " + path)
		# A missing active scene is not recoverable by merely hiding the cover.
		if not is_instance_valid(tree.current_scene):
			tree.change_scene_to_file(TITLE_MENU)
		_release(ERR_TIMEOUT)
		return ERR_TIMEOUT
	# Let deferred morning teleport/camera selection run before the draw fence.
	await tree.process_frame
	_gate_actor()
	var loaded_id := loaded.get_instance_id()
	var drew := await _wait_for_covered_draw(tree, loaded_id)
	if not _arrival_is_current(tree, loaded_id):
		_release(ERR_CANT_CREATE)
		return ERR_CANT_CREATE
	if not drew:
		push_warning("[Xmaschurch handoff] first draw timed out; revealing valid scene: " + path)
	if style == DREAM_DAWN:
		_resume_dawn()
		start_dawn_flight.emit()
	if snow_cut and is_instance_valid(_snow_sound):
		_snow_sound.room_pre_lap()
	destination_drawn.emit(path)

	if style == DREAM_DAWN:
		await Dawn.reveal(_layer, _panel, tree)
	elif snow_cut:
		await tree.create_timer(SnowWake.ROOM_LEAD, true, false, true).timeout
		await _alpha(0.0, SnowWake.REVEAL)
		# A held W cannot move the actor after the cover becomes clear but
		# before the authored camera has fully returned to its player pivot.
		var wake_deadline := Time.get_ticks_msec() + WAKE_ACTOR_LIMIT_MS
		while _snow_rising_actor != 0 and is_instance_id_valid(_snow_rising_actor) and tree.current_scene == loaded:
			if Time.get_ticks_msec() >= wake_deadline:
				push_warning("[Xmaschurch handoff] wake actor did not signal completion; releasing input.")
				break
			await tree.process_frame
	elif style == MORNING:
		await _alpha(0.0, 1.65)
	else:
		await _alpha(0.0, NORMAL_REVEAL)
	_release(OK)
	return OK


## Ordinary title-screen entry has its own recovery policy. Authored dream,
## morning and pause transitions keep their existing cover and timing.
func _go_from_title(path: String, before_load: Callable) -> Error:
	var tree := get_tree()
	var started := _menu_load_clock()
	_menu_trace = FileAccess.open(STARTUP_TRACE_FILE, FileAccess.WRITE)
	_menu_phase("attempt_begin", started, "driver=%s renderer=%s window=%s" % [
		RenderingServer.get_current_rendering_driver_name(),
		RenderingServer.get_current_rendering_method(), DisplayServer.get_name()])
	# Keep the tiny title scene available as an escape hatch if the destination
	# never enters the tree. The menu is already on screen at this point.
	var title_scene := ResourceLoader.load(TITLE_MENU, "PackedScene") as PackedScene
	if not is_instance_valid(_menu_loading):
		_menu_loading = MenuLoadingCover.new()
		_menu_loading.name = "NewGameLoading"
		_layer.add_child(_menu_loading)
	_panel.color = Color(0, 0, 0, 0)
	_panel.show()
	_menu_loading.modulate.a = 0.0
	_menu_loading.begin()
	var load_watch := ResourceWatch.new(started, _load_mesh_pipeline_count())
	var warmed := _prefetch_path == path
	var requested := _request_packed(path)
	_menu_phase("request", started, "accepted=%s prefetched=%s worker=single" % [requested, warmed])
	await _menu_fade(1.0, .28)
	if not requested:
		return await _menu_failed(ERR_CANT_OPEN, "Не удалось открыть игру", tree, title_scene, started)

	var next_log_ms := started + 15_000
	var progress := []
	var status := _menu_load_status(path, progress)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		var now := _menu_load_clock()
		var ratio := _reported_progress(progress)
		var timed_out := load_watch.timed_out(now, ratio, _load_mesh_pipeline_count())
		if now >= next_log_ms or timed_out:
			_menu_phase("resource_wait", started, "resource=%.3f idle_ms=%d reason=%s" % [
				load_watch.furthest, now - load_watch.last_progress_ms, load_watch.timeout])
			next_log_ms = now + 15_000
		if timed_out:
			# Godot does not cancel pending threaded tickets. Drain it
			# asynchronously; don't lock the UI or start a duplicate worker.
			_abandon_load(path)
			var message := "Загрузка перестала продвигаться" if load_watch.timeout == &"inactive" else "Загрузка превысила лимит ожидания"
			return await _menu_failed(ERR_TIMEOUT, message, tree, title_scene, started)
		_menu_loading.report(ratio * .86)
		await tree.process_frame
		status = _menu_load_status(path, progress)

	var loaded: PackedScene
	if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		# Collect completed and failed tickets; this cannot block on loading.
		loaded = ResourceLoader.load_threaded_get(path) as PackedScene
	if _prefetch_path == path:
		_clear_prefetch()
	if status != ResourceLoader.THREAD_LOAD_LOADED or loaded == null or not loaded.can_instantiate():
		return await _menu_failed(ERR_CANT_OPEN, "Не удалось загрузить сцену", tree, title_scene, started)

	_menu_loading.report(.86, "Подготовка мира…")
	_menu_phase("resource_loaded", started)
	# Paint this update before the engine's synchronous scene instantiation.
	await tree.process_frame
	_menu_trace_scene_hook = _trace_menu_scene_attached.bind(started)
	tree.scene_changed.connect(_menu_trace_scene_hook, CONNECT_ONE_SHOT)
	_menu_phase("scene_change_begin", started)
	var result := _change_scene_and_commit(tree, loaded, before_load)
	_menu_phase("scene_change_returned", started, "code=%d" % result)
	if result != OK:
		return await _menu_failed(result, "Не удалось начать игру", tree, title_scene, started)

	var arrived := await _await_arrival(tree, path)
	if not is_instance_valid(arrived):
		return await _menu_failed(ERR_TIMEOUT, "Сцена не запустилась", tree, title_scene, started)

	_gate_actor()
	_menu_loading.report(.94, "Запуск игры…")
	_menu_phase("scene_changed", started)
	var arrived_id := arrived.get_instance_id()
	var drew := await _wait_for_covered_draw(tree, arrived_id)
	if not _arrival_is_current(tree, arrived_id):
		return await _menu_failed(ERR_CANT_CREATE, "Игра не запустилась", tree, title_scene, started)
	if drew:
		_menu_phase("first_frame", started)
		_menu_loading.complete()
	else:
		push_warning("[Xmaschurch startup] first_frame timed out; releasing the verified gameplay scene.")
		_menu_phase("first_frame_fallback", started)
	destination_drawn.emit(path)
	await _menu_fade(0.0, NORMAL_REVEAL)
	_menu_phase("revealed", started)
	_release(OK)
	return OK


func _change_scene_and_commit(tree: SceneTree, scene: PackedScene, commit: Callable) -> Error:
	var result := tree.change_scene_to_packed(scene)
	if result == OK and commit.is_valid():
		# Godot queues the new scene for the end of this frame. Its _ready can
		# observe the committed day, but a rejected switch leaves it untouched.
		commit.call()
	return result


func _menu_load_status(path: String, progress: Array) -> ResourceLoader.ThreadLoadStatus:
	return ResourceLoader.load_threaded_get_status(path, progress)


func _menu_load_clock() -> int:
	return Time.get_ticks_msec()


func _reported_progress(progress: Array) -> float:
	if progress.is_empty() or not is_finite(float(progress[0])):
		return 0.0
	return clampf(float(progress[0]), 0.0, 1.0)


func _load_mesh_pipeline_count() -> int:
	return int(Performance.get_monitor(Performance.PIPELINE_COMPILATIONS_MESH))


## A monotonic deadline bounds the wait *between* process frames; it cannot
## preempt the engine while change_scene_to_packed/_ready owns the main thread.
func _await_arrival(tree: SceneTree, path: String, source_id := 0) -> Node:
	var deadline := Time.get_ticks_msec() + SWAP_LIMIT_MS
	while true:
		var arrived := tree.current_scene
		if is_instance_valid(arrived) and arrived.get_instance_id() != source_id and arrived.scene_file_path == path:
			return arrived
		if Time.get_ticks_msec() >= deadline:
			return null
		await tree.process_frame
	return null


func _wait_for_covered_draw(tree: SceneTree, arrived_id: int) -> bool:
	if DisplayServer.get_name() == "headless":
		await tree.process_frame
		return _arrival_is_current(tree, arrived_id)
	var begin := _draw_index
	var deadline := Time.get_ticks_msec() + FIRST_DRAW_LIMIT_MS
	if not RenderingServer.frame_post_draw.is_connected(_on_draw):
		RenderingServer.frame_post_draw.connect(_on_draw, CONNECT_ONE_SHOT)
	# Never force a renderer sync: the watchdog must keep yielding normally.
	while _draw_index == begin and Time.get_ticks_msec() < deadline:
		await tree.process_frame
		if not _arrival_is_current(tree, arrived_id):
			break
	if RenderingServer.frame_post_draw.is_connected(_on_draw):
		RenderingServer.frame_post_draw.disconnect(_on_draw)
	return _draw_index != begin and _arrival_is_current(tree, arrived_id)


func _arrival_is_current(tree: SceneTree, arrived_id: int) -> bool:
	return is_instance_id_valid(arrived_id) and tree.current_scene == instance_from_id(arrived_id)


func _menu_failed(result: Error, message: String, tree: SceneTree, title_scene: PackedScene, started: int) -> Error:
	push_warning("[Xmaschurch startup] %s (code=%d)." % [message, result])
	_menu_phase("failed", started, "code=%d" % result)
	# Don't mistake the fallback title scene for successful world attachment.
	_disconnect_menu_trace_hooks()
	_menu_loading.fail(message)
	Input.mouse_mode = _origin_mouse
	var current := tree.current_scene
	if (not is_instance_valid(current) or current.scene_file_path != TITLE_MENU) and title_scene != null and title_scene.can_instantiate():
		var return_result := tree.change_scene_to_packed(title_scene)
		_menu_phase("return_to_menu", started, "code=%d" % return_result)

	await tree.create_timer(2.2, true, false, true).timeout
	await _menu_fade(0.0, .26)
	_release(result)
	return result


func _menu_fade(value: float, seconds: float) -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true).set_parallel()
	tween.tween_property(_panel, "color:a", value, seconds)
	tween.tween_property(_menu_loading, "modulate:a", value, seconds)
	await tween.finished


func _trace_menu_scene_attached(started: int) -> void:
	_menu_phase("scene_tree_attached", started)
	if DisplayServer.get_name() == "headless":
		return
	# These are emitted by the main render loop; they don't force a draw or
	# synchronize with the GPU. Capture the first draw after attaching the world.
	_menu_trace_pre_hook = _menu_phase.bind("world_draw_begin", started)
	_menu_trace_post_hook = _menu_phase.bind("world_draw_end", started)
	RenderingServer.frame_pre_draw.connect(_menu_trace_pre_hook, CONNECT_ONE_SHOT)
	RenderingServer.frame_post_draw.connect(_menu_trace_post_hook, CONNECT_ONE_SHOT)


func _disconnect_menu_trace_hooks() -> void:
	var tree := get_tree()
	if _menu_trace_scene_hook.is_valid() and tree.scene_changed.is_connected(_menu_trace_scene_hook):
		tree.scene_changed.disconnect(_menu_trace_scene_hook)
	if _menu_trace_pre_hook.is_valid() and RenderingServer.frame_pre_draw.is_connected(_menu_trace_pre_hook):
		RenderingServer.frame_pre_draw.disconnect(_menu_trace_pre_hook)
	if _menu_trace_post_hook.is_valid() and RenderingServer.frame_post_draw.is_connected(_menu_trace_post_hook):
		RenderingServer.frame_post_draw.disconnect(_menu_trace_post_hook)
	_menu_trace_scene_hook = Callable()
	_menu_trace_pre_hook = Callable()
	_menu_trace_post_hook = Callable()


func _menu_phase(phase: String, started: int, detail := "") -> void:
	var elapsed := Time.get_ticks_msec() - started
	var line := "[Xmaschurch startup] %s at %d ms %s" % [phase, elapsed, detail]
	if phase in ["request", "resource_loaded", "scene_changed", "revealed", "failed"]:
		print(line)
	if _menu_trace == null:
		return
	var counts := PackedInt64Array()
	for monitor: int in STARTUP_PIPELINE_MONITORS:
		counts.append(int(Performance.get_monitor(monitor)))
	var display := " drawable=%s focused=%s" % [
		DisplayServer.window_can_draw(), DisplayServer.window_is_focused()]
	# Overwritten each attempt. A bounded number of writes, flushed before
	# potentially blocking engine calls so a hang still shows its exact phase.
	_menu_trace.store_line(line + display + " pso[canvas,mesh,surface,draw,specialization]=" + str(counts))
	_menu_trace.flush()


func _alpha(value: float, seconds: float) -> void:
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	tw.tween_property(_panel, "color:a", value, seconds)
	await tw.finished


func _on_draw() -> void:
	_draw_index += 1


func _gate_actor(player: Node = null) -> void:
	if not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(player) and "is_fading" in player and not _actors.has(player.get_instance_id()):
		_actors[player.get_instance_id()] = player.is_fading
		player.is_fading = true


func _resume_dawn() -> void:
	if _dawn_paused_by_cover:
		_dawn_paused_by_cover = false
		get_tree().paused = false


func _release(result: Error) -> void:
	var path := _destination
	var succeeded := result == OK
	_disconnect_menu_trace_hooks()
	_menu_trace = null
	for chunk: String in _world_arrival_paths:
		if _world_prefetch_expires.has(chunk):
			_world_prefetch_expires.erase(chunk)
			_abandon_load(chunk)
	_world_arrival_paths.clear()
	for unclaimed: Node3D in _world_arrival_chunks.values():
		if is_instance_valid(unclaimed):
			unclaimed.queue_free()
	_world_arrival_chunks.clear()
	_resume_dawn()
	if RenderingServer.frame_post_draw.is_connected(_on_draw):
		RenderingServer.frame_post_draw.disconnect(_on_draw)
	if is_instance_valid(_menu_loading):
		_menu_loading.stop()
	if not succeeded:
		Input.mouse_mode = _origin_mouse
	if is_instance_valid(_snow_sound):
		_snow_sound.release(succeeded)
		_snow_sound = null
	_snow_rising_actor = 0
	for id: int in _actors:
		var player := instance_from_id(id) if is_instance_id_valid(id) else null
		if player != null and "is_fading" in player:
			player.is_fading = _actors[id]
	_actors.clear()
	_panel.hide()
	_panel.material = null
	_panel.color = Color.BLACK
	_destination = ""
	_origin = ""
	_style = NORMAL
	busy = false
	transition_finished.emit(path, result)
	if succeeded:
		destination_revealed.emit(path)
