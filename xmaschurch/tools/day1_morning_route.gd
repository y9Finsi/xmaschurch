extends RefCounted
## Input-based morning QA. Run after Dawn (or the debug spawn); callers may
## capture a few ordinary rendered frames by supplying a shot(name) callback.

var _host: Node
var _world: Node
var _player
var _routine
var _art: Node3D
var _capture: Callable
var failures: Array[String] = []
var checks := 0


func run(host: Node, world: Node, capture := Callable(), walk_from_bed := false) -> bool:
	_host = host
	_world = world
	_capture = capture
	_player = world.get_node("Игрок")
	_routine = world.get_node_or_null("Дни/День 1/День/MorningRoutine")
	if not _check(is_instance_valid(_routine), "day scene has morning controller"):
		return false
	_art = _routine.get_node_or_null(_routine.art_path)
	if not _check(is_instance_valid(_art), "day scene has integrated kitchen art"):
		return false
	var menu := world.get_node("Системы/Пауза")
	var diary := world.get_node("Системы/Дневник")
	var kitchen_door := world.get_node("Храм/Здание/Structure/Doors/KitchenDoor")
	var chair := _art.get_node("Chair") as Node3D
	var sheet := _art.get_node("Schedule") as Node3D
	var cook := _art.get_node("Cook") as Node3D
	if not _check(await _wait_until(func(): return _routine.morning_step() == "find_kitchen", 18.0), "find-kitchen after wake"):
		return false
	_check(_player.status_label.text == "Найти кухню", "real HUD objective")
	_check(not _routine.schedule_read() and not GameState.all_tasks_done(), "no early evening")
	GameState.complete_task("clean_yard")
	_check(not GameState.current_tasks["clean_yard"], "pre-schedule task blocked")
	_check(world.get_node("Жилое крыло/Кухня/Стол с тостером/Toaster").get_prompt().is_empty(), "legacy toaster excluded")
	_check(world.get_node("Жилое крыло/Кухня/Стол с тостером/DrinkCan").get_prompt().is_empty(), "legacy can excluded")
	_check(world.get_node("Жилое крыло/Кухня/Стол с тостером/BreadPoint/ToastItem").get_prompt().is_empty(), "legacy bread excluded")

	if walk_from_bed:
		if not await _approach_kitchen_from_bed():
			return false
	else:
		# Local test variant deliberately starts at the corridor.
		_place(Vector3(8.08, .04, 0.03), -PI / 2.0)
	if not _check(await _open_door(kitchen_door), "kitchen door opens from corridor via E"):
		return false
	await _seconds(.36)
	await _shot("02-cook-from-threshold")
	var direction := Vector3(10.1, .04, .02)
	await _walk_toward(direction, .70)
	if not _check(await _wait_until(func(): return _routine.morning_step() == "conversation", 3.0), "crossing the door starts one kitchen conversation"):
		return false
	var expected: Array[String] = [
		"Запах невероятный…", "Мила Господня, батюшка, это вы?", "Вроде как батюшка…",
		"Да вы проголодались, отче?", "Есть немного.", "А вот есть-то как раз сейчас и будем!",
	]
	await _read_dialogue(expected)
	if not _check(await _wait_until(func(): return _routine.morning_step() == "sit", 1.0), "dialogue returns control and seat goal"):
		return false
	_check(_player.can_move and _player._look_enabled, "walk and look restored after greeting")
	if walk_from_bed:
		_check(await _walk_to(Vector3(8.26, .04, 0)), "walk back through the kitchen doorway")
		_check(await _walk_to(Vector3(10.1, .04, 0)), "walk into the kitchen again")
	else:
		_place(Vector3(8.3, .04, 0), -PI / 2.0)
		await _walk_toward(direction, .60)
	_check(_routine.morning_step() == "sit" and _balloon() == null, "leaving and reentering does not replay dialogue")
	if walk_from_bed:
		_check(await _walk_to(Vector3(10.83, .04, 2.31)) and await _walk_to(Vector3(11.61, .04, 2.47)), "walk around the table to the chair")
	else:
		_place(Vector3(11.62, .04, 2.38), -PI / 2.0)
	_aim(chair.global_position + Vector3(0, .22, 0))
	await _frames(4)
	_check(_player.raycast.get_collider() == _routine.get_node("SeatAction"), "chair is really targeted by player ray")
	_input("interact", true)
	await _seconds(.24)
	_check(_routine.morning_step() == "sitting", "E starts seat transition")
	await _tap("pause")
	_check(_host.get_tree().paused and menu.visible, "Escape pauses the seat transition")
	var frozen_camera: Vector3 = _player.get_node("Camera3D").global_position
	await _seconds(.37, true)
	_check(frozen_camera.distance_to(_player.get_node("Camera3D").global_position) < .025, "seating camera stands still while paused")
	await _tap("pause")
	if not _check(await _wait_until(func(): return _routine.morning_step() == "at_table", 3.5), "seat transition resumes"):
		return false
	_check(not _player.can_move and not _player._look_enabled, "movement disabled during table dialogue")
	_check(_player.get_node("Camera3D").global_position.distance_to(_art.get_node("SeatEye").global_position) < .13, "camera arrives at real table-eye marker")
	_input("interact", false)
	await _frames(3)
	await _shot("03-breakfast-seated")
	await _read_dialogue(["Батюшка, ну как спалось вам? Волки сильно мешали?"])
	var story := "breakfast-dream" in OS.get_cmdline_user_args()
	if not await _choose_reply(
			"Сегодня ночью уж больно близко подошли. Обычно остерегаются…",
			["Спал как убитый.", "Ворочался всю ночь. Сон снился длинный и правдоподобный больно."],
			1 if story else 0):
		return false
	_check(cook.global_position.distance_to(_art.get_node("CookTableSeat").global_position) < .02 and
		not _player.can_move and not _player._look_enabled, "cook is seated across from the locked player")
	_check(_art._oats.is_visible_in_tree(), "the meal is not cleared during conversation")
	var replies: Array = [
		"Бывает. Днём сердце не успокоилось, вот ночью и додумало своё.",
		"Вы уж не ищите в нём тайного знака.",
	] if story else ["Это вы просто накануне хорошо потрудились. Уставший человек и на камне уснёт."]
	replies.append_array([
		"Скажите, а вы давно здесь?", "Ой, батюшка… Да уж и не вспомню.",
		"А до меня кто здесь служил?", "Отец Павел.", "А где он сейчас?",
		"Уехал.", "Давно?", "Чай-то остынет, батюшка. Пейте.",
	])
	await _read_dialogue(replies)
	await _shot("04-breakfast-at-table")
	if not _check(await _wait_until(func(): return _routine.morning_step() == "tea", 2.3), "tea action gates the farewell"):
		return false
	_check(GameState.day1_routine.get("sleep_answer") == ("dream" if story else "sound"), "chosen reply persists")
	await _tap("interact")
	await _read_dialogue([
		"Ну и заболтала я вас. Вернусь я к своим обязанностям, а список с делами я вам на столе оставила.",
		"Приятного аппетита, батюшка!",
	])
	if not _check(await _wait_until(func(): return _routine.morning_step() == "eat", 13.0), "cook leaves via side exit before the meal"):
		return false
	await _seconds(.50)
	await _press_for("interact", .52)
	_check(_routine.morning_step() == "eat" and not _player.hold_bar.visible and _player._hold_time < .01, "early E release cancels without eating")
	await _press_for("interact", 1.80)
	if not _check(await _wait_until(func(): return _routine.morning_step() == "dishes", 2.1), "full hold changes objective to dishes"):
		return false
	_check(_player.can_move and _player._look_enabled and not _player._interaction_hidden, "standing restores controls")
	_check(not cook.is_visible_in_tree(), "cook is gone from breakfast")
	_check(_routine.action_prompt(&"schedule").is_empty(), "note locked before dishes")
	for id: StringName in [&"plate", &"cup", &"saucer"]:
		var pickup := _routine.get_node("Dish_" + String(id)) as Node3D
		_place(Vector3(12.11,.04,.79), 0)
		_aim(pickup.global_position)
		await _frames(5)
		_check(_player.raycast.get_collider() == pickup, "ray reaches dish " + String(id))
		await _tap("interact")
		_check(is_instance_valid(_player.held_item) and _player.held_item.source == id, "dish carried: " + String(id))
		if id == &"plate":
			_player.drop_held_item()
			await _frames(4)
			_check(not is_instance_valid(_player.held_item) and not _routine.action_prompt(id).is_empty(), "dropped dish returns to source")
			await _tap("interact")
		var sink := _routine.get_node("SinkAction") as Node3D
		_place(Vector3(10.70,.04,-1.39), 0)
		_aim(sink.global_position)
		await _frames(5)
		_check(_player.raycast.get_collider() == sink, "sink reachable with dish " + String(id))
		await _tap("interact")
		_check(id in _routine._stored_dishes() and not is_instance_valid(_player.held_item), "dish stored and hands released")
	_check(_routine.morning_step() == "kitchen_lamp", "the last dish arms the lamp before enabling the note")
	_place(Vector3(11.34,.04,.96), 0)
	_aim(sheet.global_position)
	await _frames(5)
	await _tap("interact")
	_check(not _routine.get_node("ScheduleSheet").is_open, "rapid E cannot open the note during the lamp swing")
	if OS.get_environment("XMAS_QA_CAPTURE") == "1":
		_place(Vector3(12.30,.04,.075), 0)
		_aim(Vector3(12.17, 2.72, 1.81))
		await _wait_until(func(): return GameState.day1_routine.get("kitchen_lamp_fallen", false), 7.0)
		_place(Vector3(13.38,.04,-.53), 0)
		_aim(Vector3(22.42, 1.00, -.78))
	_check(await _wait_until(func(): return _routine.morning_step() == "find_schedule", 10.0), "lamp landing opens the note even without a turn")
	_place(Vector3(11.34,.04,.96), 0)
	_aim(sheet.global_position)
	await _frames(5)
	_check(_player.raycast.get_collider() == _routine.get_node("ScheduleAction"), "real ray reaches schedule")
	await _shot("04b-note-on-kitchen-table")
	await _tap("interact")
	_check(_routine.get_node("ScheduleSheet").is_open, "E opens the standalone sheet")
	await _seconds(.32)
	await _shot("05-schedule")
	await _tap("diary")
	_check(not diary.is_open and _routine.get_node("ScheduleSheet").is_open, "TAB cannot leak through open sheet")
	await _tap("pause")
	await _seconds(.24)
	_check(_routine.schedule_read() and not _routine.get_node("ScheduleSheet").is_open and not menu.visible, "Escape closes sheet without also pausing game")
	_check(GameState.day1_routine.get("schedule_read") and GameState.phase == GameState.Phase.DAY, "schedule unlocks without completing any chore")
	await _shot("06-journal-updated")
	await _tap("diary")
	await _seconds(.30)
	await _shot("07-journal-open")
	_check(diary.is_open and not _player.can_move, "TAB opens diary and masks movement")
	var diary_body := diary.get_node("DiaryRoot/Sheet/Margin/Content/DiaryScroll/Body")
	var task_rows: Array[String] = []
	for child in diary_body.get_children():
		var row: String = child.text
		if row.begins_with("▫") or row.begins_with("▪"):
			task_rows.append(row)
	_check(task_rows.size() == 4 and "Провести общую исповедь" in task_rows.back(),
		"diary shows three chores and undecided confession")
	await _tap("diary")
	await _seconds(.22)
	await _tap("interact")
	var reader = _routine.get_node("ScheduleSheet")
	_check(await _wait_until(func(): return reader.is_open, 1.10), "E reopens schedule")
	_check(await _wait_until(func(): return reader._open_time >= .30 and reader._all_shown and not reader._closing, 1.15), "schedule ready for a distinct second E")
	await _tap("interact")
	_check(await _wait_until(func(): return _routine.schedule_read() and not reader.is_open, 1.6), "second reading keeps progress and closes safely")
	_check(await _wait_until(func(): return GameState.day1_routine.get("kitchen_lamp_fallen", false), 6.5),
		"lamp falls once even if not watched")
	# Let first-read feedback finish before freeing this fixture or moving to a
	# different gameplay stage; a second read should never replace the thought.
	_check(await _wait_until(func(): return not GameState.day1_routine.get("reading_feedback", false), 18.0),
		"first-read thoughts finish with the longer readable hold")
	print("DAY1_MORNING_ROUTE_RESULT checks=", checks, " failures=", failures.size())
	return failures.is_empty()


func _approach_kitchen_from_bed() -> bool:
	var door := _world.get_node("Жилое крыло/Вход в спальню/Дверь") as Node3D
	var axis := door.global_position.z
	# Pull clear of the bed before lining up with the frame.
	if not _check(await _walk_to(Vector3(10.43, .04, axis)), "walk from wake position to bedroom door"):
		return false
	if not _check(await _open_door(door), "bedroom door opens via E"):
		return false
	if not _check(await _walk_to(Vector3(7.91, .04, axis)), "cross physical bedroom doorway"):
		return false
	# The bedroom leaf opens away from the hero into part of the hall.
	# Go around its free end and then return to the centre of the corridor.
	var walked := await _walk_to(Vector3(7.14, .04, axis))
	walked = (await _walk_to(Vector3(7.14, .04, -4.52))) and walked
	walked = (await _walk_to(Vector3(7.94, .04, .03), 4.0)) and walked
	return _check(walked, "walk corridor to kitchen")


func _open_door(door: Node3D) -> bool:
	if door.get("is_open"):
		return true
	for shift: float in [.00, .19, -.19, .32, -.32]:
		_aim(door.global_position + Vector3(0, 1.16, shift))
		await _frames(3)
		_player.raycast.force_raycast_update()
		var leaf := _player.raycast.get_collider() as Node
		if not is_instance_valid(leaf) or not door.is_ancestor_of(leaf):
			continue
		await _tap("interact")
		if await _wait_until(func(): return bool(door.get("is_open")), .28):
			await _seconds(.35)
			return true
	return false


func _walk_to(target: Vector3, timeout := 2.35) -> bool:
	var deadline := _host.get_tree().create_timer(timeout, true)
	var flat := Vector3(target.x, 0.0, target.z)
	var pos: Vector3 = _player.global_position
	var delta := flat - Vector3(pos.x, 0.0, pos.z)
	_player.head.rotation.x = 0.0
	var last_hit := ""
	var farthest := pos
	while delta.length() > .14 and deadline.time_left > 0.0:
		_player.rotation.y = atan2(-delta.x, -delta.z)
		# Maintain the synthetic held action across competing local QA windows.
		Input.action_press("move_forward")
		await _host.get_tree().physics_frame
		pos = _player.global_position
		delta = flat - Vector3(pos.x, 0.0, pos.z)
		if _player.get_slide_collision_count() > 0:
			var hit = _player.get_last_slide_collision()
			last_hit = str(hit.get_collider()) + " normal=" + str(hit.get_normal())
		farthest = pos
	Input.action_release("move_forward")
	await _frames(2)
	if delta.length() > .14:
		var collision = _player.get_last_slide_collision()
		print("DAY1_MORNING_WALK_BLOCKED target=",target," at=",_player.global_position,
			" collider=",collision.get_collider() if collision != null else null, " seen=",last_hit,
			" can_move=",_player.can_move," phase=",GameState.phase," step=", _routine.morning_step(),
			" vel=",_player.velocity," yaw=",_player.rotation.y, " position_end=", farthest)
	return delta.length() <= .14


func _check(ok: bool, label: String) -> bool:
	checks += 1
	print("DAY1_MORNING_ROUTE ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures.append(label)
	return ok


func _balloon() -> ConfessionBalloon:
	return _routine.get_node_or_null("BreakfastDialogue") as ConfessionBalloon


func _read_dialogue(expected: Array) -> void:
	for line in expected:
		var present := await _wait_until(func():
			var balloon := _balloon()
			return is_instance_valid(balloon) and is_instance_valid(balloon.dialogue_line) and balloon.is_waiting_for_input,
			6.0)
		if not present:
			_check(false, "dialogue readiness: " + line)
			return
		_check(_balloon().dialogue_line.text == line, "verbatim: " + line)
		if line == "Мила Господня, батюшка, это вы?":
			await _seconds(.21)
			await _shot("02b-cook-turn")
		await _tap("interact")
		await _seconds(.12)


func _choose_reply(prompt: String, options: Array[String], index: int) -> bool:
	if not _check(await _wait_until(func():
		var balloon := _balloon()
		return is_instance_valid(balloon) and balloon.responses_menu.is_visible_in_tree(), 11.0),
		"choice appears: " + prompt):
		return false
	var balloon := _balloon()
	var responses: Array[String] = []
	for response in balloon.dialogue_line.responses:
		responses.append(response.text)
	if not _check(balloon.dialogue_line.text == prompt and responses == options, "critical text and both authored replies"):
		return false
	var buttons := balloon.responses_menu.get_children()
	_check(buttons[0].has_focus(), "first reply initially has focus")
	if index == 1:
		await _tap(&"ui_down")
	_check(buttons[index].has_focus(), "keyboard focused the intended breakfast reply")
	await _tap(&"ui_accept")
	return _check(await _wait_until(func():
		var live_balloon := _balloon()
		return not is_instance_valid(live_balloon) or not live_balloon.responses_menu.is_visible_in_tree(), 1.0),
		"Enter selects " + options[index])


func _place(pos: Vector3, yaw: float) -> void:
	_player.velocity = Vector3.ZERO
	_player.global_position = pos
	_player.rotation.y = yaw
	_player.head.rotation.x = 0
	_player.reset_physics_interpolation()


func _aim(target: Vector3) -> void:
	var d: Vector3 = target - _player.head.global_position
	_player.rotation.y = atan2(-d.x, -d.z)
	_player.head.rotation.x = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.39, 1.39)
	_player.raycast.force_raycast_update()


func _walk_toward(target: Vector3, duration: float) -> void:
	var offset: Vector3 = target - _player.global_position
	_player.rotation.y = atan2(-offset.x, -offset.z)
	_player.head.rotation.x = 0.0
	await _press_for("move_forward", duration)


func _press_for(action: StringName, duration: float) -> void:
	_input(action, true)
	await _seconds(duration, true)
	_input(action, false)
	await _frames(2)


func _tap(action: StringName) -> void:
	_input(action, true)
	await _frames(2)
	_input(action, false)
	await _frames(2)


func _input(action: StringName, pressed: bool) -> void:
	if action == &"diary" and not InputMap.has_action(action):
		var tab := InputEventKey.new()
		tab.keycode = KEY_TAB
		tab.physical_keycode = KEY_TAB
		tab.pressed = pressed
		Input.parse_input_event(tab)
		Input.flush_buffered_events()
		return
	var events := InputMap.action_get_events(action)
	var event := events[0].duplicate() as InputEvent if events.size() > 0 else InputEventAction.new()
	if event is InputEventAction:
		event.action = action
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _wait_until(predicate: Callable, timeout: float) -> bool:
	var remaining := _host.get_tree().create_timer(timeout, true)
	while not predicate.call() and remaining.time_left > 0.0:
		await _host.get_tree().physics_frame
	return bool(predicate.call())


func _seconds(duration: float, even_paused := false) -> void:
	await _host.get_tree().create_timer(duration, even_paused).timeout


func _frames(count: int) -> void:
	for index in count:
		await _host.get_tree().physics_frame


func _shot(name: String) -> void:
	if _capture.is_valid():
		await _capture.call(name)
