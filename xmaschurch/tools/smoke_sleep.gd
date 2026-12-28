extends Node

const FestiveCampaign := preload("res://tools/festive_campaign_driver.gd")

const QALifecycle := preload("res://tools/qa_scene_lifecycle.gd")

# Lifecycle fixture, not campaign E2E: keep the runner across real scene changes.
# `intro-only` verifies Day 0 -> the actual first dream without seeding a wake.
var _qa_wall_deadline_msec := 0
var _qa_watchdog_name := ""

func _ready() -> void:
	_arm_wall_watchdog(220 * QALifecycle.requested_cycles(), "Sleep lifecycle")
	call_deferred("_run")


func _arm_wall_watchdog(seconds: int, label: String) -> void:
	# Background Godot resource reads cannot complete on simulated frames.
	# A wall timer avoids quitting in the middle of those reads during QA.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_qa_wall_deadline_msec = Time.get_ticks_msec() + seconds * 1000
	_qa_watchdog_name = label


func _process(_delta: float) -> void:
	if _qa_wall_deadline_msec > 0 and Time.get_ticks_msec() >= _qa_wall_deadline_msec:
		_qa_wall_deadline_msec = 0
		push_error(_qa_watchdog_name + " timed out")
		get_tree().quit(1)


func _run() -> void:
	var tree := get_tree()
	tree.current_scene = null
	var cycles := QALifecycle.requested_cycles()
	var first := Vector4i.ZERO
	var probe := QALifecycle.new()
	for i in cycles:
		if not await _cycle(probe):
			print("SLEEP_RESULT fails=1 cycles=", i + 1)
			tree.quit(1)
			return
		probe.watch(tree.current_scene)
		tree.unload_current_scene()
		await QALifecycle.settle(tree, true)
		var label := "sleep cycle %d" % (i + 1)
		assert(probe.expect_freed(label))
		var counts := QALifecycle.snapshot(label)
		if i == 0:
			first = counts
		else:
			assert(counts.z <= first.z and counts.w <= first.w, str([first, counts]))
	print("SLEEP_RESULT fails=0 cycles=", cycles)
	tree.quit()


func _cycle(probe: QALifecycle) -> bool:
	var tree := get_tree()
	GameState.reset_game()
	tree.change_scene_to_file("res://main.tscn")
	await tree.scene_changed
	if not await _intro(tree.current_scene):
		return false
	for night in 3:
		var world := tree.current_scene
		var player = world.get_node("Игрок")
		var bed = world.get_node("Жилое крыло/Спальня/Кровать")
		if night > 0:
			GameState.set_phase(GameState.Phase.NIGHT)
		if night == 1:
			assert(not bed.can_sleep())
			# This fixture tests lifecycle only. smoke_campaign drives the real
			# door → bedroom encounter → curtains route before the handoff.
			for key in ["night_door_checked", "night_window_seen", "night_curtains_closed"]:
				GameState.day1_routine[key] = true
		if night == 2:
			assert(not bed.can_sleep())
			# Lifecycle fixture only: model an already dressed/returning player.
			# The campaign uses day2_story_probe and opens these stages in the world.
			if GameState.day2_story_active:
				GameState.set_churchyard_latched(true)
				GameState.set_day2_stage(GameState.Day2Stage.COMPLETE)
				GameState.set_day2_bath(GameState.Day2Bath.CHOICE)
				assert(GameState.record_bath_answer(false))
				GameState.set_day2_bath(GameState.Day2Bath.DRESSED)
				assert(GameState.leave_day2_bath())
			else:
				assert(GameState.finish_wash(false))
		if not bed.can_sleep():
			push_error("Кровать заблокирована перед сном %d: %s" % [night + 1, bed.get_prompt()])
			return false
		var expected = bed.DREAM_SCENES[night]
		probe.watch(world)
		bed.interact()
		await tree.scene_changed
		if tree.current_scene.scene_file_path != expected:
			push_error("Перешёл не в тот сон")
			return false
		print("DREAM ",expected)
		if night == 0 and OS.get_cmdline_user_args().has("intro-only"):
			if not await FestiveCampaign.wait_scene(tree, expected):
				return false
			assert(GameState.day == 0 and GameState.current_tasks.get("bedroom", false))
			print("DAY0_INTRO_ROUTE PASS real bed -> ", expected)
			return true
		# Do not request the seeded wake while the first covered handoff is
		# still creating and revealing the dream to the player.
		if not await FestiveCampaign.wait_scene(tree, expected):
			return false
		await tree.create_timer(1.2).timeout
		probe.watch(tree.current_scene)
		var dream := tree.current_scene
		if night == 1:
			assert(await _drive_red_room(dream, "ignore"))
		elif night == 2:
			if not await FestiveCampaign.finish(tree):
				return false
		else:
			dream.finish_dream()
			if not await FestiveCampaign.wait_scene(tree, "res://main.tscn", 32.0):
				return false
		world = tree.current_scene
		player = world.get_node("Игрок")
		if night == 0:
			var morning := world.get_node("Дни/День 1/День/MorningRoutine")
			var timeout := tree.create_timer(26.0, false)
			while morning.morning_step() != "find_kitchen" and timeout.time_left > 0.0:
				await tree.process_frame
			if morning.morning_step() != "find_kitchen":
				push_error("Глава Дня 1 и мысли не завершились")
				return false
		else:
			var restored := tree.create_timer(24.0, false)
			while (not player.can_move or player.is_fading or not player.is_on_floor()) and restored.time_left > 0.0:
				await tree.physics_frame
		var wake = world.get_node("Точки/Пробуждение")
		print("MORNING ",GameState.day," ",player.global_position)
		var expected_yaw: float = PI * .5 if night == 0 else wake.rotation.y
		if GameState.day != night + 1 or GameState.phase != GameState.Phase.DAY or not player.can_move or not player.is_on_floor() or player.is_fading:
			push_error("После сна не вернулись управление/стойка: %d" % (night + 1))
			return false
		if player.global_position.distance_to(wake.global_position) >= .1 or absf(angle_difference(player.rotation.y, expected_yaw)) >= .01:
			push_error("Камера не завершила маршрут пробуждения: %d" % (night + 1))
			return false
		if world.get_node("Жилое крыло/Спальня/Кровать").can_sleep():
			push_error("Утром можно повторно уснуть")
			return false
	return true


# Kept dynamic so the lifecycle runner is also useful on early integration snapshots.
func _drive_red_room(dream: Node, branch: String, all_topics := false) -> bool:
	var test := load("res://tools/dream2_phone_probe.gd") as GDScript
	if test == null:
		return false
	var driver := test.new() as Node
	# This runner goes through actual Day 1; the character is not necessarily
	# in the no-sighting fixture used when the phone probe runs by itself.
	var flags:=GameState.day1_routine
	var day_seen:bool=flags.get("woman_kitchen_seen",false) or flags.get("woman_forest_seen",false) or flags.get("woman_yard_seen",false)
	var night_seen:bool=flags.get("woman_bedroom_seen",false) or flags.get("woman_bedroom_distant_seen",false)
	driver.story_case=("both" if night_seen else "day") if day_seen else ("night" if night_seen else "none")
	add_child(driver)
	var passed: bool = await driver.play(dream, branch, all_topics)
	driver.queue_free()
	return passed


# Compare the actual label while ignoring only typographic pair spacing.
func _caption_copy(actor: Node) -> String:
	return actor.hint_label.text.replace("\u00a0", " ").replace("\u2003", " ").replace("\u2011", "-")


func _read_manual_caption(actor: Node, expected: String, keep_open_seconds := 0.0) -> bool:
	var tree := get_tree()
	var deadline := tree.create_timer(8.0, false)
	while is_instance_valid(actor) and (not actor._hint_manual or not _caption_copy(actor).contains(expected)) and deadline.time_left > 0.0:
		await tree.physics_frame
	if not is_instance_valid(actor) or not actor._hint_manual or not _caption_copy(actor).contains(expected):
		push_error("Expected manual caption: " + expected)
		return false
	# The old choice layer is queued for deletion when callers inject choices.
	# Real inputs arrive on the next frame after the choice callback.
	await tree.process_frame
	if actor._hint_reveal.is_active():
		await _caption_tap()
		assert(actor._hint_manual and _caption_copy(actor).contains(expected) and not actor._hint_reveal.is_active())
	if keep_open_seconds > 0.0:
		await tree.create_timer(keep_open_seconds, false).timeout
		assert(actor._hint_manual and _caption_copy(actor).contains(expected) and actor.hint_label.visible)
	await _caption_tap()
	print("MANUAL_CAPTION ", expected)
	return true


func _caption_tap() -> void:
	for down: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		event.position = Vector2(50, 50)
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func _intro(world: Node) -> bool:
	var tree := get_tree()
	var intro = world.get_node("Дни/День 0/Вступление")
	var cold = world.get_node("Дни/День 0/Начальная сцена")
	var actor = world.get_node("Игрок")
	var bed = world.get_node("Жилое крыло/Спальня/Кровать")
	while cold._stage != cold.Stage.DONE:
		await tree.process_frame
		if cold._stage == cold.Stage.PLAYING:
			assert(not actor.can_move)
	while not actor.can_move:
		await tree.process_frame
	assert(not GameState.is_gate_open() and not bed.can_sleep())
	# The disabled introduction note was removed, not hidden. Preserve the
	# authored altar approach, candle markers and the active confession trail.
	assert(not world.has_node("Храм/Мебель/Аналой/Записка вступления"))
	assert(not intro.has_node("LightSteps") and not intro.has_node("WetTrail"))
	assert(intro.has_node("Flames/Side") and intro.has_node("Flames/Columns"))
	assert(world.has_node("Исповедь/Мокрый след") and intro._wind_audio.volume_db <= -79)
	print("THRESHOLD ", actor.global_position)
	if "bless" in OS.get_cmdline_user_args():
		await tree.create_timer(6.0).timeout
	assert(not actor.status_label.visible and GameState.day0_stage == GameState.Day0Stage.ARRIVED)
	Input.action_press("move_forward")
	for frame in 25:
		await tree.physics_frame
	assert(not actor.status_label.visible)
	for frame in 55:
		await tree.physics_frame
	assert(actor.status_label.visible and actor.status_label.text == Day0Data.ALTAR_GOAL)
	print("NAVE ", actor.global_position, " ", actor.status_label.text)
	for frame in 600:
		await tree.physics_frame
		if actor.global_position.z < -5.9:
			break
	Input.action_release("move_forward")
	print("ALTAR ", actor.global_position)
	assert(actor.global_position.z < -5.2)
	while GameState.day0_stage < GameState.Day0Stage.PARISHIONER_WAITING:
		await tree.process_frame
	assert(GameState.current_tasks.altar and not intro._door.is_open)
	var choice := 1 if "bless" in OS.get_cmdline_user_args() else 0
	var blessed := false
	var replied := false
	while GameState.day0_stage != GameState.Day0Stage.OUTSIDE:
		await tree.process_frame
		blessed = blessed or intro._parishioner.has_node("Blessing")
		var balloon = intro.get_node_or_null("ExampleBalloon")
		if not balloon or not balloon.dialogue_line:
			continue
		var line = balloon.dialogue_line
		if balloon.responses_menu.is_visible_in_tree():
			assert(line.responses.size() == 2)
			assert(line.responses[0].text.contains("путаете") and line.responses[1].text == "Благословить")
			balloon._on_responses_menu_response_selected(line.responses[choice])
		elif balloon.is_waiting_for_input:
			print("LINE ", line.text)
			replied = replied or line.text.contains("десять")
			balloon.next(line.next_id)
	assert(blessed == (choice == 1) and replied)
	assert(not bed.can_sleep() and intro._wing.is_locked and not intro._door.is_locked)
	actor.global_position = Vector3(0,0,15)
	await tree.create_timer(.2).timeout
	assert(GameState.day0_stage == GameState.Day0Stage.BACK_GATE)
	actor.global_position = Vector3(-14,0,-27.5)
	var gate_wait := tree.create_timer(18.,false)
	while GameState.day0_stage != GameState.Day0Stage.WATCHMAN and gate_wait.time_left>0.:
		await tree.process_frame
	assert(GameState.day0_stage == GameState.Day0Stage.WATCHMAN and not bed.can_sleep())
	assert(not GameState.front_gate_closed())
	actor.global_position = Vector3(0,0,23)
	while GameState.day0_stage != GameState.Day0Stage.BEDROOM:
		await tree.process_frame
		var guard_line = intro.get_node_or_null("ExampleBalloon")
		if guard_line and guard_line.dialogue_line and guard_line.is_waiting_for_input:
			print("GUARD ",guard_line.dialogue_line.text)
			guard_line.next(guard_line.dialogue_line.next_id)
	await tree.create_timer(1.5).timeout
	assert(GameState.front_gate_closed())
	assert(actor._hint_full_text.contains("найти кровать"))
	actor.global_position = Vector3(0,0,10)
	await tree.create_timer(2.1).timeout
	assert(not intro._overlay.visible)
	assert(bed.can_sleep() and actor.can_move and not intro._wing.is_locked)
	assert(actor.status_label.visible and actor.status_label.text == Day0Data.BEDROOM_GOAL)
	actor.global_position = intro._wing.global_position + Vector3(-2, .1, 0)
	await tree.create_timer(.2).timeout
	assert(actor._hint_full_text == Day0Data.WING)
	print("INTRO_RESULT fails=0 choice=", choice)
	return true
