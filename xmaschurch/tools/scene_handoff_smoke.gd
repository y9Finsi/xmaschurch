extends Node
## Run in an isolated home: godot --path . res://tools/scene_handoff_smoke.tscn
const ENDING := "res://scenes/ui/ending_screen.tscn"
const MAIN := "res://main.tscn"
const DREAM_ZERO := preload("res://scenes/dreams/dream_0.tscn")
var _draws: Array[String] = []


class RetryDream:
	extends "res://scenes/dreams/dream_0_flow.gd"
	var attempts := 0

	func _handoff_to_morning(style: StringName) -> Error:
		attempts += 1
		if attempts == 1:
			return await SceneHandoff.go("res://tools/missing-dream-destination.tscn", style, _wake_commit, true)
		return await super._handoff_to_morning(style)


func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func(): get_tree().quit(1))
	call_deferred("_run")


func _run() -> void:
	# Keep the harness, not the outgoing scene, alive across both changes.
	get_tree().current_scene = null
	SceneHandoff.destination_drawn.connect(func(path: String):
		assert(SceneHandoff.covering(path))
		var panel := SceneHandoff.get_node("PersistentSceneCover/OpaqueCover") as ColorRect
		assert(panel.color == Color.BLACK and panel.visible)
		_draws.append(path))
	var invoked := [false]
	var invalid := await SceneHandoff.go("res://tools/missing-test-destination.tscn",
		SceneHandoff.NORMAL, func(): invoked[0] = true)
	assert(invalid == ERR_CANT_OPEN and not SceneHandoff.busy and not invoked[0])
	# Preparation is invisible and only starts a worker; no state is changed
	# until the actual covered handoff consumes the completed ticket.
	var prepare_started := Time.get_ticks_msec()
	SceneHandoff.prepare(ENDING)
	var deadline := prepare_started + 5000
	var load_status := ResourceLoader.load_threaded_get_status(ENDING)
	while load_status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		load_status = ResourceLoader.load_threaded_get_status(ENDING)
	assert(load_status == ResourceLoader.THREAD_LOAD_LOADED)
	assert(not SceneHandoff.busy and GameState.last_ending.is_empty())
	assert(not SceneHandoff.get_node("PersistentSceneCover/OpaqueCover").visible)
	print("SCENE_HANDOFF destination warmed in %d ms" % (Time.get_ticks_msec() - prepare_started))
	GameState.trigger_ending("angel")
	assert(SceneHandoff.busy)
	assert(await SceneHandoff.go(MAIN) == ERR_BUSY)
	var finished: String = await SceneHandoff.destination_revealed
	assert(finished == ENDING and GameState.last_ending == "angel")
	assert(ResourceLoader.load_threaded_get_status(ENDING) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE)
	assert(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not SceneHandoff.busy)
	var ending := get_tree().current_scene
	ending._show_credits()
	_key(KEY_ESCAPE, true)
	_key(KEY_ESCAPE, false)
	assert(ending._credits_done and not get_tree().paused, "Escape should skip the credits, not pause the game")
	print("ENDING_CREDITS Escape skips without pause PASS")
	ending.get_node("Center/VBox/RetryButton").pressed.emit()
	finished = await SceneHandoff.destination_revealed
	assert(finished == MAIN and GameState.last_ending.is_empty() and GameState.day == 0)
	assert(_draws == [ENDING, MAIN])
	assert(not SceneHandoff.get_node("PersistentSceneCover/OpaqueCover").visible)
	print("SCENE_HANDOFF smoke PASS: invalid/duplicate, ending and retry")
	await _retry_dream_wake()
	get_tree().quit()


func _retry_dream_wake() -> void:
	var tree := get_tree()
	tree.unload_current_scene()
	await tree.process_frame
	GameState.phase = GameState.Phase.NIGHT
	var dream := DREAM_ZERO.instantiate() as Node3D
	dream.set_script(RetryDream)
	tree.root.add_child(dream)
	tree.current_scene = dream
	await dream.finish_dream()
	assert(dream._wake_retry_ready and dream.attempts == 1 and GameState.day == 0)
	assert(dream._player.can_move and not SceneHandoff.busy)
	await tree.physics_frame
	await tree.physics_frame
	_key(KEY_E, true)
	await tree.physics_frame
	_key(KEY_E, false)
	var destination: String = await SceneHandoff.destination_revealed
	assert(destination == MAIN and GameState.day == 1 and GameState.phase == GameState.Phase.DAY)
	print("DREAM_ZERO_WAKE real load rejection -> E retry -> Day 1 once PASS")


func _key(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	get_viewport().push_input(event, true)
