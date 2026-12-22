extends Node
## All six task orders through the same E/hold protocol as the player.
## The playable route itself (navigation, framing, surfaces) is checked apart.

const MAIN := "res://main.tscn"
const PERMUTATIONS := [
	["clean_yard","chop_wood","deliver_water"], ["clean_yard","deliver_water","chop_wood"],
	["chop_wood","clean_yard","deliver_water"], ["chop_wood","deliver_water","clean_yard"],
	["deliver_water","clean_yard","chop_wood"], ["deliver_water","chop_wood","clean_yard"],
]
var standalone := true
var _world
var _routine
var _player
var _east
var _kitchen
var _checks := 0
var _failures := 0
var _signals := 0
var _scares := 0
var _shot_dir := ""


func _ready() -> void:
	if not standalone:
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	if args.size() > 1 and args[0] == "shots":
		_shot_dir = args[1]
	Engine.time_scale = 2.2 if _shot_dir.is_empty() and OS.get_environment("XMAS_QA_CAPTURE") != "1" else 1.0
	_run.call_deferred()


func _run() -> void:
	get_tree().create_timer(165.0, true, false, true).timeout.connect(func():
		print("DAY1_ROUTINE_TIMEOUT")
		get_tree().quit(3))
	for i in (PERMUTATIONS.size() if _shot_dir.is_empty() and OS.get_environment("XMAS_QA_CAPTURE") != "1" else 1):
		await _spawn()
		if not _check(is_instance_valid(_routine) and _routine.has_method("fixture_prompt"), "integrated yard controller %d" % i):
			break
		_signals = 0
		_scares = 0
		if i % 2 == 1:
			GameState.day1_routine["woman_yard_seen"] = true
		if i == 4:
			GameState.day1_routine["woman_kitchen_seen"] = true
		var cues := {"snow_bell": 0, "task_bells": 0, "iron_sting": 0}
		var count_cue := func(node: Node):
			if node is AudioStreamPlayer and node.stream:
				var sample: String = node.stream.resource_path.get_file().get_basename()
				if cues.has(sample):
					cues[sample] += 1
		get_tree().node_added.connect(count_cue)
		var all := func(): _signals += 1
		var scare := func(): _scares += 1
		GameState.tasks_all_done.connect(all)
		_routine.water_face_visible.connect(scare)
		if i == 3:
			_tap(&"Shovel")
			_hold(&"Snow1")
			_check(GameState.daylight_progress() > 0.0 and GameState.daylight_progress() < .2, "partial snow nudges light but not a full chore")
			_check(_routine._snow_total() == 1 and not GameState.current_tasks["clean_yard"], "mixed route starts with only one snow fixture")
		if i == 0:
			await _early_gate()
			_check(_routine.journal_progress("clean_yard") == ["Сугробы: 0/4","Мелкие ветки: 0/2","Большие ветки: 0/2"], "independent journal counters")
		for index in 3:
			match PERMUTATIONS[i][index]:
				"clean_yard": await _yard(i == 0)
				"chop_wood": await _wood(i == 0)
				"deliver_water": await _water(i == 0, i == 5)
			_check(GameState.current_tasks.get(PERMUTATIONS[i][index], false), "order %d task %d awarded" % [i + 1, index + 1])
			_check(_signals == int(index == 2), "order %d no early evening signals at %d" % [i + 1, index + 1])
			if i != 3:
				_check(is_equal_approx(GameState.daylight_progress(), [.20,.50,1.0][index]), "weighted dusk milestone %d / %d" % [i+1,index+1])
			if i == 3 and index == 0:
				_check(_routine._snow_total() == 1 and GameState.daylight_progress() > .2 and GameState.daylight_progress() < .5, "partial snow survives another completed task")
		GameState.complete_task("clean_yard")
		GameState.complete_task("chop_wood")
		GameState.complete_task("deliver_water")
		_check(_signals == 1 and _scares == int(i != 5), "one evening signal and correct cook accent in order %d" % (i + 1))
		_check(_player.can_move and _player._look_enabled and not _player._interaction_hidden and _player.held_item == null, "controls and hands free before evening in order %d" % (i + 1))
		get_tree().node_added.disconnect(count_cue)
		_check(cues.snow_bell == 5 and cues.task_bells == 3 and cues.iron_sting == int(i != 5),
			"5 snow stages, 3 unique tasks, expected scare in order %d: %s" % [i+1,cues])
		GameState.tasks_all_done.disconnect(all)
		if i == 0:
			_check(await _until(func(): return GameState.phase == GameState.Phase.EVENING, 8.0), "DayFlow reaches evening")
			_check(not _east.is_locked, "cleared east exit remains openable in evening")
		await _despawn()
	Engine.time_scale = 1.0
	await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree(), true)
	print("DAY1_ROUTINE_RESULT checks=", _checks, " failures=", _failures)
	get_tree().quit(1 if _failures > 0 else 0)


func exercise_campaign(world: Node) -> bool:
	_world = world
	_routine = world.get_node_or_null("Дни/День 1/День/YardRoutine")
	_player = world.get_node("Игрок")
	_east = world.get_node("Храм/Здание/Structure/Doors/EastExitDoor")
	_kitchen = world.get_node("Храм/Здание/Structure/Doors/KitchenDoor")
	if not is_instance_valid(_routine) or not GameState.day1_routine.get("schedule_read", false):
		return false
	_routine.water_face_visible.connect(func(): _scares += 1)
	await _yard(false)
	await _wood(false)
	await _water(false)
	return _failures == 0 and GameState.all_tasks_done() and _scares == 1


func _spawn() -> void:
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(1)
	GameState.day1_routine["morning_step"] = "ready"
	GameState.day1_routine["schedule_read"] = true
	_world = (load(MAIN) as PackedScene).instantiate()
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	await _frames(3)
	_routine = _world.get_node_or_null("Дни/День 1/День/YardRoutine")
	_player = _world.get_node("Игрок")
	_east = _world.get_node("Храм/Здание/Structure/Doors/EastExitDoor")
	_kitchen = _world.get_node("Храм/Здание/Structure/Doors/KitchenDoor")


func _despawn() -> void:
	if is_instance_valid(_world):
		_world.queue_free()
		await _frames(3)


func _early_gate() -> void:
	GameState.day1_routine["schedule_read"] = false
	GameState.state_changed.emit()
	_check(_east.is_locked and _east.get_prompt() == "Дверь завалена снегом", "door locked before reading from both sides")
	_check(_routine.fixture_prompt(&"Axe").is_empty() and _routine.fixture_prompt(&"Well").is_empty(), "new tasks can't start before schedule")
	GameState.complete_task("clean_yard")
	_check(not GameState.current_tasks["clean_yard"] and not GameState.all_tasks_done(), "GameState cannot circumvent reading")
	GameState.day1_routine["schedule_read"] = true
	GameState.state_changed.emit()
	await _frames(2)
	_check(_routine.get_node("DriftOuter").collision_layer == 3 and _routine.get_node("DriftInner").collision_layer == 1, "outer drift hides inner interaction but both are physical")


func _yard(edges: bool) -> void:
	_tap(&"Shovel")
	if edges:
		_check(_east.is_locked, "side door stays locked with shovel in hand")
		if not _shot_dir.is_empty():
			_place(Vector3(7.57, -.17, 6.40), _routine.get_node("DriftOuter").global_position + Vector3.UP * .25)
			await _shot("stage2-east-drift-full")
	for id in [&"Branch3", &"Branch4"]:
		_tap(id)
		if edges and id == &"Branch3":
			var original: Node = _player.held_item
			_tap(&"Branch4")
			_check(original == _player.held_item, "occupied hands never replaced by a second branch")
			_player.drop_held_item()
			_check(_player.held_item == null and _routine.fixture_prompt(id).begins_with("[E]"), "dropped branch reappears at original marker")
			_tap(id)
		_tap(&"BranchPile")
		_tap(&"BranchPile")
	if edges:
		_check(_routine._count("large") == 2 and not GameState.current_tasks["clean_yard"], "big branches first don't skip small ones or snow")
	_hold(&"DriftOuter")
	await _frames(2)
	if edges:
		_check(_routine._drift() == 1 and _east.is_locked and _routine.get_node("DriftOuter").collision_layer == 0 and _routine.get_node("DriftInner").collision_layer == 3, "outer hold swaps physical shape without unlocking")
		await _shot("stage2-east-drift-inner")
		_routine.fixture_hold_begin(&"DriftInner")
		_routine.fixture_hold_update(&"DriftInner", .48)
		_routine.fixture_hold_end(&"DriftInner")
		_check(_routine._drift() == 1 and _east.is_locked, "interrupted inner hold retains first stage")
	_hold(&"DriftInner")
	await _frames(2)
	if edges:
		_check(_routine._drift() == 2 and not _east.is_locked and not _east.is_open, "second hold unlocks without opening")
	for id in [&"Snow1", &"Snow2", &"Snow3", &"Branch1", &"Branch2"]:
		_hold(id)
		_hold(id)
	if edges:
		_check(_routine._snow_total() == 4 and _routine._count("large") == 2 and _routine._count("small") == 2, "exact snow and branch counts")


func _wood(edges: bool) -> void:
	var axe := _routine.get_node("Axe") as Node3D
	_place(axe.global_position + Vector3(-1.12, -.36, 1.29), axe.global_position)
	_tap(&"Axe")
	_check(await _until(func(): return not _routine._axe_memory_running, 4.5), "first axe lifts cinematics and releases input")
	for id in [&"Log1", &"Log2", &"Log3", &"Log4"]:
		_tap(id)
		_tap(&"ChopBlock")
		if edges and id == &"Log1":
			_routine.fixture_hold_begin(&"ChopBlock")
			_routine.fixture_hold_update(&"ChopBlock", .40)
			_routine.fixture_hold_end(&"ChopBlock")
			_check(_routine._block_log() == id and _routine._count("split") == 0, "aborted strike leaves the same log staged")
			_tap(&"Log2")
			_tap(&"ChopBlock")
			_check(_routine._block_log() == id and is_instance_valid(_player.held_item), "occupied block rejects another carried log")
			_player.drop_held_item()
			_check(_routine._block_log() == id and _routine.fixture_prompt(&"Log2").begins_with("[E]"), "returning unstaged log doesn't disturb block")
		_tap(&"ChopBlock")
		_tap(&"ChopBlock")
		await _until(func(): return not _routine._split_pending(), 2.25)
	_check(not GameState.current_tasks["chop_wood"], "fourth physical split holds evening until the forest reply is readable")
	_check(await _until(func(): return _routine._active_yard_thought == "wood_reply", 18.0), "forest reply waits for earlier thought")
	_check(await _until(func(): return GameState.current_tasks["chop_wood"], 14.0), "wood awards after the forest reply clears")
	if edges:
		_check(_routine._count("split") == 4 and _routine._block_log().is_empty(), "four distinct chopped logs, no staged remainder")
		if not _shot_dir.is_empty():
			var block := _routine.get_node("ChopBlock") as Node3D
			_place(block.global_position + Vector3(-1.32,-.45,1.90), block.global_position)
			await _shot("stage2-split-stack")


func _water(edges: bool, inside_approach := false) -> void:
	var aim := _routine.get_node_or_null("Well") as Node3D
	if not _check(is_instance_valid(aim), "well is an actual shared player fixture"):
		return
	_place(aim.global_position + Vector3(0, -.78, 1.28), aim.global_position)
	_kitchen.set_open_immediate(true)
	await _frames(5)
	if edges:
		var ray_hits_well: bool = _player.raycast.get_collider() == aim
		_check(ray_hits_well and _player.prompt_label.text == "[Удерживать E] Набрать воды", "first-person ray reaches well over stone rim")
		if ray_hits_well:
			_key("interact", true)
			await _until(func(): return _routine._well_progress > .35, 1.45)
		else:
			_routine.fixture_hold_begin(&"Well")
			_routine.fixture_hold_update(&"Well", .53)
		_check(not _player.can_move and not _player._look_enabled and _routine._well_progress > .3, "hold owns camera and makes real progress")
		await _shot("stage2-well-lift")
		if ray_hits_well:
			_key("pause", true)
			await _frames(2)
			_key("pause", false)
			_check(get_tree().paused, "Escape pauses well while hands and look are owned")
			var progress: float = _routine._well_progress
			var camera: Vector3 = _player.get_node("Camera3D").global_position
			await _seconds(.38)
			_check(is_equal_approx(progress, _routine._well_progress) and camera.distance_to(_player.get_node("Camera3D").global_position) < .035, "pause freezes the bucket, rope and active first-person camera")
			_key("interact", false)
			_key("pause", true)
			await _frames(2)
			_key("pause", false)
		else:
			_routine.fixture_hold_end(&"Well")
		await _until(func(): return _routine._well_mode == 0, 1.8)
		_check(_player.can_move and _player._look_enabled and not _routine.flag("bucket_full") and _routine._well_progress == 0.0, "cancel returns bucket and controls")
		await _frames(4)
		if ray_hits_well:
			_key("interact", true)
			await _until(func(): return _routine.flag("bucket_full"), 4.1)
			_key("interact", false)
		else:
			_hold(&"Well")
	else:
		_hold(&"Well")
	await _until(func(): return _routine._cargo_key() == &"Bucket", 2.4)
	_check(_routine._cargo_key() == &"Bucket" and not GameState.current_tasks["deliver_water"], "raised full bucket is not yet delivered")
	if edges:
		_check(_kitchen.is_open, "cook preparation preserves an already-open kitchen door")
		_player.drop_held_item()
		_check(_routine.flag("bucket_full") and _routine._cargo_key().is_empty() and _routine.fixture_prompt(&"Well").begins_with("[E]"), "dropped full bucket returns to rim without relifting")
		_tap(&"Well")
		_check(_routine._cargo_key() == &"Bucket", "full bucket recovered cleanly")
	if inside_approach:
		_place(Vector3(9.88,.04,1.02), Vector3(14.1,1.44,1.8))
		_check(await _until(func(): return _routine._cook_state == _routine.CookBeat.COMPOSED, 3.4), "already inside / facing away: cook steps out without moving the player")
		_check(_scares == 0 and _player.can_move and _player._look_enabled, "the backward entrance gets no false close-up")
		_place(Vector3(9.88,.04,1.02), Vector3(10.54,1.51,-.41))
	else:
		_kitchen.set_open_immediate(false)
		_place(Vector3(8.33, .04, 0), _kitchen.global_position + Vector3.UP * 1.40)
		await _frames(4)
		_check(_scares == 0, "no scare behind closed door")
		_key("interact", true)
		await _frames(5)
		_key("interact", false)
		_place(Vector3(8.33,.04,0), Vector3(9.28,1.54,-.31))
		if not _check(await _until(func(): return _scares == 1, 8.5), "opening with full water reveals real cook"):
			return
		_check(_player.can_move and _player._look_enabled, "close peek never steers player or camera")
		await _shot("stage2-cook-reveal")

	_check(await _until(func():
		var balloon := _routine.get_node_or_null("WaterDialogue") as ConfessionBalloon
		return balloon != null and balloon.is_waiting_for_input, 6.0), "water reaction dialogue presented")
	var talk := _routine.get_node_or_null("WaterDialogue") as ConfessionBalloon
	if talk and talk.dialogue_line:
		_check(talk.dialogue_line.text == "Ой, отче, это вы! Я вас не напугала?", "verbatim water reaction")
		_check(_routine._cook.global_position.distance_to(_routine._cook_wait.global_position) < .045, "cook is already stepped back and composed before line one")
	await _advance_water_lines(["Ой, отче, это вы! Я вас не напугала?", "Да есть немного…", "Господи, ну и пугливые же нынче батюшки пошли."])
	_check(await _until(func(): return _routine._cook_state == 3, 4.3), "cook steps back before separate delivery")
	var carried_bucket: Node3D = _routine._cargo.get_child(0) as Node3D
	if edges:
		_place(Vector3(7.87, .04, -.55), _kitchen.global_position + Vector3.UP * 1.15)
		await _seconds(.32)
		_check(_routine._cook_state == 3 and _scares == 1 and GameState.current_tasks.get("deliver_water", false) == false, "leaving during wait neither repeats scare nor delivers")
		_place(Vector3(9.38, .04, 0), _routine.get_node("Cook").global_position)
		await _frames(5)
		_check(_player.raycast.get_collider() == _routine.get_node("Cook"), "visible StepBack fixture is targeted by real ray")
		_key("interact", true)
		await _frames(5)
		_key("interact", false)
	else:
		_tap(&"Cook")
	var had_seen: bool = GameState.day1_routine.get("woman_kitchen_seen", false) or GameState.day1_routine.get("woman_yard_seen", false)
	if had_seen:
		var clue := "Женщина какая-то. Я её во дворе видел." if GameState.day1_routine.get("woman_yard_seen", false) else "Женщина какая-то. Я её из окна видел."
		_check(await _until(func(): return _routine.get_node_or_null("WaterDialogue") != null, 2.5), "seen woman adds the authored dialogue")
		await _advance_water_lines(["А у нас ещё кто-нибудь живёт?", "В смысле?", clue, "Нет, отче. Из женщин здесь только я.", "Может, из деревни кто приходил."])
	_check(await _until(func(): return GameState.current_tasks.get("deliver_water", false), 3.25), "second action awards completed water job")
	_check(is_instance_valid(carried_bucket) and _routine._water_art._delivery_bucket == carried_bucket and carried_bucket.get_parent() == _routine._water_art,
		"the same physical bucket reaches the kitchen floor")
	if not had_seen:
		_check(_routine.get_node_or_null("WaterDialogue") == null, "never seeing the woman skips kitchen question")


func _advance_water_lines(lines: Array[String]) -> void:
	for expected in lines:
		var waiting := await _until(func() -> bool:
			var balloon := _routine.get_node_or_null("WaterDialogue") as ConfessionBalloon
			return is_instance_valid(balloon) and is_instance_valid(balloon.dialogue_line) and balloon.dialogue_line.text == expected and balloon.is_waiting_for_input, 6.0)
		_check(waiting, "water line: " + expected)
		_key("interact", true)
		await _frames(4)
		_key("interact", false)
		await _frames(4)


func _tap(id: StringName) -> void:
	_routine.fixture_tap(id, _player)


func _hold(id: StringName) -> void:
	_routine.fixture_hold_begin(id)
	_routine.fixture_hold_update(id, 1.0)
	_routine.fixture_hold_finish(id)


func _place(where: Vector3, aim: Vector3) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = where
	var d: Vector3 = aim - _player.head.global_position
	_player.rotation.y = atan2(-d.x, -d.z)
	_player.head.rotation.x = clampf(atan2(d.y, Vector2(d.x,d.z).length()), -1.39, 1.39)
	_player.reset_physics_interpolation()
	_player.raycast.force_raycast_update()


func _key(action: StringName, pressed: bool) -> void:
	var event := InputMap.action_get_events(action)[0].duplicate() as InputEvent
	event.pressed = pressed
	Input.parse_input_event(event)


func _until(pred: Callable, duration: float) -> bool:
	var remaining := get_tree().create_timer(duration, true)
	while not pred.call() and remaining.time_left > 0:
		await get_tree().physics_frame
	return bool(pred.call())


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _seconds(duration: float) -> void:
	await get_tree().create_timer(duration, true).timeout


func _shot(tag: String) -> void:
	if _shot_dir.is_empty():
		return
	await _seconds(.52)
	await RenderingServer.frame_post_draw
	var screenshot := get_viewport().get_texture().get_image()
	if screenshot:
		var p := _shot_dir.path_join(tag + ".jpg")
		print("DAY1_ROUTINE_SHOT ", p, " ", screenshot.save_jpg(p, .87))


func _check(ok: bool, label: String) -> bool:
	_checks += 1
	if not ok:
		_failures += 1
	print("DAY1_ROUTINE ", "PASS " if ok else "FAIL ", label)
	return ok
