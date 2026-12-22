extends Node
## Re-enter the real map from saved Day 1 state without writing any save
## files; check blocked immediate inputs and the alternative kitchen angle.
var _fails := 0
var _checks := 0
var _world: Node
var _player

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	Engine.time_scale = 2.5
	for landed in [false, true]:
		await _spawn({"morning_step": "kitchen_lamp", "dishes_at_sink": [&"plate", &"cup", &"saucer"], "kitchen_lamp_fallen": landed})
		var morning = get_tree().get_first_node_in_group("day1_morning")
		_place(Vector3(11.34,.04,.96), Vector3(10.5,1.2,1.22))
		if not landed:
			_check(morning.action_prompt(&"schedule").is_empty(), "restoring pending lamp keeps note locked")
			morning.take_action(&"schedule", _player)
			_check(not morning._note.is_open, "direct early E cannot read the note")
		_check(await _until(func(): return morning.morning_step() == "find_schedule", 11.0), "restored note unlocks, lamp landed=" + str(landed))
		_check(GameState.day1_routine.get("kitchen_lamp_fallen", false), "saved lamp state applied")
		_check(not GameState.day1_routine.get("woman_kitchen_seen", false), "reloading or skipping does not mark the figure seen")
		await _free_map()

	await _spawn({"schedule_read": true, "morning_step": "ready", "yard": {
		"axe": true, "axe_taken": true, "bucket_full": true, "drift": 2,
		"split": [&"Log1", &"Log2", &"Log3", &"Log4"]}})
	var yard = _world.get_node("Дни/День 1/День/YardRoutine")
	_check(await _until(func(): return yard._active_yard_thought == "wood_reply", 2.0), "reload after final split restores unread reply")
	_check(not GameState.current_tasks.get("chop_wood", false) and _player.has_active_hint(), "wood and evening stay gated while reply types")
	_check(await _until(func(): return GameState.current_tasks.get("chop_wood", false), 11.0), "reply awards restored chop task")
	_check(not _player.has_active_hint(), "wood task completes after hint clears")
	var door = _world.get_node("%Здание/Structure/Doors/EastExitDoor")
	door.set_open_immediate(true)
	yard.fixture_tap(&"Well", _player)
	_check(yard._cargo_key() == &"Bucket", "cold restore allows collecting the already filled bucket")
	var bucket: Node3D = _player.held_item.get_child(0)
	var count := [0]
	yard.water_face_visible.connect(func(): count[0] += 1)
	_place(Vector3(10.96,.04,.45), Vector3(12.4,1.52,.7))
	await _hold(.65)
	_check(count[0] == 0 and _player.can_move, "cook from opposite kitchen side doesn't ambush an unseen player")
	_check(await _until(func(): return yard._cook_state == yard.CookBeat.COMPOSED, 2.4), "inside approach works even when the kitchen door is closed behind the player")
	_check(count[0] == 0 and not is_instance_valid(yard.get_node_or_null("WaterDialogue")), "unseen fallback waits for the player to turn before speaking")
	_place(Vector3(10.96,.04,.45), yard._cook_wait.global_position + Vector3.UP * 1.45)
	_check(await _until(func(): return is_instance_valid(yard.get_node_or_null("WaterDialogue")), 2.5), "cook becomes readable and speaks when you turn")
	for words in ["Ой, отче, это вы! Я вас не напугала?", "Да есть немного…", "Господи, ну и пугливые же нынче батюшки пошли."]:
		var ready := await _until(func():
			var balloon := yard.get_node_or_null("WaterDialogue") as ConfessionBalloon
			return is_instance_valid(balloon) and is_instance_valid(balloon.dialogue_line) and balloon.is_waiting_for_input and balloon.dialogue_line.text == words
		, 7.0)
		_check(ready, "authored cook line: " + words)
		if ready:
			yard.get_node("WaterDialogue")._advance_from_input()
	_check(await _until(func(): return yard._cook_state == 3, 2.7), "separate bucket delivery offered")
	yard.fixture_tap(&"Cook", _player)
	_check(is_instance_valid(bucket) and _player.held_item == null and bucket.get_parent() == yard._water_art, "same bucket visible during handoff")
	_check(await _until(func(): return GameState.current_tasks.get("deliver_water", false), 4.0), "cook takes bucket and water is done")
	_check(not is_instance_valid(yard.get_node_or_null("WaterDialogue")), "unseen stranger question remains optional")
	await _free_map()
	print("DAY1_RECOVERY_RESULT checks=", _checks, " failures=", _fails)
	get_tree().quit(int(_fails > 0))

func _spawn(saved: Dictionary) -> void:
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.DAY
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState._load_tasks_for_day(1)
	GameState.day1_routine.merge(saved, true)
	_world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Игрок")
	await _hold(.22)

func _free_map() -> void:
	_world.queue_free()
	await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree())

func _place(feet: Vector3, point: Vector3) -> void:
	_player.global_position = feet
	_player.velocity = Vector3.ZERO
	var d: Vector3 = point - _player.head.global_position
	_player.rotation.y = atan2(-d.x,-d.z)
	_player.head.rotation.x = atan2(d.y,Vector2(d.x,d.z).length())
	_player.reset_physics_interpolation()

func _until(pred: Callable, seconds: float) -> bool:
	var deadline := get_tree().create_timer(seconds, false)
	while deadline.time_left > 0 and not pred.call():
		await get_tree().physics_frame
	return pred.call()

func _hold(seconds: float) -> void:
	await get_tree().create_timer(seconds,false).timeout

func _check(valid: bool, label: String) -> void:
	_checks += 1
	_fails += int(not valid)
	print("DAY1_RECOVERY ", "PASS " if valid else "FAIL ", label)
