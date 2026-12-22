extends "res://tools/smoke_sleep.gd"

# All phase changes and dreams run through the game. Positioning is scripted
# except on the roof route, where the real movement input is used.
const QueueDriver = preload("res://tools/smoke_day1.gd")
const RoofDriver = preload("res://tools/smoke_roof.gd")
const MorningDriver = preload("res://tools/day1_morning_route.gd")
const ChoreDriver = preload("res://tools/day1_routine_probe.gd")

var qa_stage := "boot"
var qa_summary: Dictionary = {}
var _qa_acknowledged := false
var _day1_only := OS.get_cmdline_user_args().has("day1-only")
var _red_branch := "ignore"
var world: Node
var player: CharacterBody3D
var _skip_optional := OS.get_cmdline_user_args().has("demon")
var _final_only_accept := OS.get_cmdline_user_args().has("accept-final")
var _threshold_accept := OS.get_cmdline_user_args().has("accept-threshold")


func _ready() -> void:
	get_tree().create_timer(1120.0).timeout.connect(func():
		push_error("Таймаут прохождения, день %d, фаза %s" % [GameState.day, GameState.get_phase_name()])
		get_tree().quit(1)
	)
	call_deferred("_campaign")


func _campaign() -> void:
	var tree := get_tree()
	for protocol in ["ignore", "answer-turn", "answer-ignore-look"]:
		if OS.get_cmdline_user_args().has(protocol):
			_red_branch = protocol
	tree.current_scene = null
	GameState.reset_game()
	if _day1_only:
		# This suite begins at the actual end-of-dream → wake handoff. Do
		# not replay the unrelated Day 0 intro in each choice combination.
		GameState.has_entered_church = true
		GameState.day0_stage = GameState.Day0Stage.BEDROOM
		GameState.set_phase(GameState.Phase.NIGHT)
		tree.change_scene_to_file("res://scenes/dreams/dream_1.tscn")
		await tree.scene_changed
		tree.current_scene.finish_dream()
		await tree.scene_changed
		await _bind_arrived_world(0)
	else:
		tree.change_scene_to_file("res://main.tscn")
		await tree.scene_changed
		await _intro(tree.current_scene)
		await _sleep_and_play_dream(0)

	qa_stage = "day1-morning"
	var wash = world.get_node("Двор/Баня/WashInteract")
	wash.hold_interact()
	assert(not wash._at_glass and not GameState.washed_night_two)
	var morning := MorningDriver.new()
	assert(await morning.run(self, world), "Day 1 morning route failed")
	qa_stage = "day1-yard"
	var chores := ChoreDriver.new()
	chores.standalone = false
	add_child(chores)
	assert(await chores.exercise_campaign(world), "Day 1 chores route failed")
	chores.queue_free()
	await _wait_phase(GameState.Phase.EVENING)

	qa_stage = "day1-queue"
	var driver := QueueDriver.new()
	driver.standalone = false
	add_child(driver)
	driver.church = world
	driver.queue = world.get_node("%Аналой")
	await driver._run()
	assert(driver.fails.is_empty())
	driver.queue_free()
	assert(GameState.phase == GameState.Phase.NIGHT)
	qa_stage = "day1-night"
	assert(await _day1_night(), "Day 1 night route failed")
	qa_stage = "red-room"
	var faith_before := GameState.faith
	var temptation_before := GameState.temptation
	await _sleep_and_play_dream(1)
	assert(GameState.faith == faith_before + int(_red_branch == "ignore"))
	assert(GameState.temptation == temptation_before + int(_red_branch != "ignore"))
	assert(bool(GameState.day1_routine.get("dream1_phone_answered", false)) == (_red_branch != "ignore"))
	var beats = world.get_node("События двора")
	qa_stage = "day2-wake"
	qa_summary = {"branch": _red_branch, "day": GameState.day, "faith_delta": GameState.faith-faith_before, "temptation_delta": GameState.temptation-temptation_before, "controlled": player.can_move, "floor": player.is_on_floor(), "candle": GameState.day1_routine.get("day1_widow_candle", -1), "fedor": GameState.day1_routine.get("fedor_gave_wood", false)}
	if _day1_only:
		print("DAY1_DREAM1_FLOW PASS ", qa_summary)
		qa_stage = "passed"
		if OS.get_environment("XMAS_DAY1_MCP_QA") == "1":
			var wall_deadline := Time.get_ticks_msec() + 12000
			while not _qa_acknowledged and Time.get_ticks_msec() < wall_deadline:
				await tree.process_frame
		tree.quit(0)
		return

	assert(beats.mitten.visible)
	var cemetery_story := get_tree().get_first_node_in_group("day2_cemetery_story")
	assert(cemetery_story and GameState.day2_stage==GameState.Day2Stage.MORNING)
	cemetery_story._woman.interact()
	await _day2_caption_until(GameState.Day2Stage.RING,cemetery_story)
	cemetery_story._woman.interact()
	await _day2_caption_until(GameState.Day2Stage.BREAKFAST,cemetery_story)
	await _cook()
	await _clean()
	var organ = world.get_node("Храм/Мебель/Орган")
	organ.interact(player)
	for sequence in organ._minigame.ROUND_SEQUENCES:
		while not organ._minigame._accepting_input:
			await tree.process_frame
		for key in sequence:
			organ._minigame._on_key_pressed(key)
	await _wait_phase(GameState.Phase.EVENING)
	assert(GameState.day2_stage==GameState.Day2Stage.MOLEBEN)
	world.get_node("%Аналой").interact()
	await _day2_caption_until(GameState.Day2Stage.PILGRIMAGE,cemetery_story)
	# Reuse the real pilgrimage/bath flow rather than force COMPLETE and use the
	# legacy wash minigame. It walks back to the actual bed in the same world.
	var verdict := _skip_optional
	var night_two := preload("res://tools/day2_story_probe.gd").new()
	night_two.standalone = false
	add_child(night_two)
	qa_stage = "day2-pilgrimage-bath"
	assert(await night_two.run_from_pilgrimage(world, player, verdict or _threshold_accept))
	night_two.queue_free()
	await _sleep_and_play_dream(2)

	beats = world.get_node("События двора")
	var day3=preload("res://tools/day3_jobs_probe.gd").new()
	day3.standalone=false;add_child(day3);day3.grab_world(world,player)
	await day3.jobs("cwd",verdict or _threshold_accept)
	assert(not day3.bad and GameState.roof_work_open())
	print("CAMPAIGN ROOF OPEN")
	var scaffold = world.get_node("Двор/Леса")
	player.global_position = scaffold.get_node("ScaffoldFoot").global_position
	var roof := RoofDriver.new()
	roof.standalone = false
	add_child(roof)
	roof.player = player
	var path := roof.PATH.duplicate()
	assert(await roof.use_ladder(scaffold, false, _skip_optional, func():
		assert(beats._roof_seen and beats.get_node("PorchFigure").visible)
		assert(_clear_view(player.head.global_position, beats.get_node("PorchFigure").global_position, true))
	))
	assert(not beats.get_node("PorchFigure").visible)
	assert(await roof.walk(path))
	print("CAMPAIGN ROOF TOP ", player.global_position)
	var cross_accept := verdict or _threshold_accept
	await day3.repair(cross_accept)
	assert(not day3.bad and GameState.phase==GameState.Phase.DAY)
	path.reverse()
	assert(await roof.walk(path))
	assert(await roof.use_ladder(scaffold, true))
	assert(not beats.get_node("PorchFigure").visible)
	roof.queue_free()
	if cross_accept:
		player.global_position = Vector3(7.5, .05, 1.7)
		await _wait_phase(GameState.Phase.EVENING)
		await day3.night_setup(true);await day3.clock_out()
		player.global_position=Vector3(.2,-.1,19.)
		await day3.open_gates(false);await day3.arrival_alt()
		assert(not day3.bad and tree.current_scene.scene_file_path=="res://scenes/dreams/dream_4.tscn")
		print("CAMPAIGN COMPLETE · alternate bed -> snow road");tree.quit(0)
		return
	day3.queue_free()
	await _finale(verdict or _final_only_accept or _threshold_accept)


func qa_runtime_ack() -> bool:
	_qa_acknowledged = qa_stage == "passed"
	return _qa_acknowledged


# Live readout for the headless Godot MCP client, independent of console text.
func qa_snapshot() -> Dictionary:
	var current := get_tree().current_scene
	var live_player := get_tree().get_first_node_in_group("player")
	var camera := get_viewport().get_camera_3d()
	var lighting := {}
	if is_instance_valid(current):
		for light in current.find_children("*", "Light3D", true, false):
			if light.is_visible_in_tree() and light.light_energy > 0.001:
				var kind: String = light.get_class()
				lighting[kind] = int(lighting.get(kind, 0)) + 1
	return {
		"stage": qa_stage, "path": current.scene_file_path if current else "",
		"day": GameState.day, "phase": GameState.get_phase_name(),
		"camera": str(camera.global_position) if camera else "",
		"fov": camera.fov if camera else 0.0, "live_lights": lighting,
		"floor": live_player.is_on_floor() if live_player else false,
		"objective": str(live_player.status_label.text) if live_player else "",
		"result": qa_summary,
	}


func _day1_night() -> bool:
	var tree := get_tree()
	var desk = world.get_node("%Аналой")
	var bed = world.get_node("Жилое крыло/Спальня/Кровать")
	var entrance = world.get_node("%Здание/Structure/Doors/MainDoor")
	assert(not bed.can_sleep() and not desk.work_light_pending)
	var departure_deadline := tree.create_timer(16.0, false)
	while desk.has_departing_visitors() and departure_deadline.time_left > 0.0:
		await tree.physics_frame
	assert(not desk.has_departing_visitors())
	assert(entrance.is_open, "Main door should be open as the silent scene ends")
	# The night handler deliberately ignores remote door changes by NPCs.
	player.global_position = entrance.global_position + Vector3(0.0, 0.05, -1.40)
	player.velocity = Vector3.ZERO
	await tree.physics_frame
	entrance.interact()
	var close_limit := tree.create_timer(4.0, false)
	while not bool(GameState.day1_routine.get("night_door_checked", false)) and close_limit.time_left > 0.0:
		await tree.physics_frame
	assert(not entrance.is_open and GameState.day1_routine.get("night_door_checked", false))
	assert(not bed.can_sleep() and bed.get_prompt().contains("окно"), bed.get_prompt())
	var window := world.get_node("Точки/У окна") as Marker3D
	player.global_position = window.global_position
	player.velocity = Vector3.ZERO
	# Look toward the curtains, not at a particular pixel of the woman.
	player.head.look_at(Vector3(12.0, 1.69, -8.64), Vector3.UP)
	var window_limit := tree.create_timer(14.0, false)
	while not bool(GameState.day1_routine.get("night_window_seen", false)) and window_limit.time_left > 0.0:
		await tree.physics_frame
	assert(GameState.day1_routine.get("night_window_seen", false))
	assert(not bed.can_sleep() and bed.get_prompt().contains("штор"), bed.get_prompt())
	player.global_position = window.global_position + Vector3(0.0, 0.0, 0.70)
	await tree.physics_frame
	player.head.look_at(Vector3(12.0, 1.69, -8.64), Vector3.UP)
	await tree.physics_frame
	for down: bool in [true, false]:
		var event := InputEventAction.new()
		event.action = "interact"
		event.pressed = down
		Input.parse_input_event(event)
		await tree.physics_frame
	var curtain_limit := tree.create_timer(4.0, false)
	while not bool(GameState.day1_routine.get("night_curtains_closed", false)) and curtain_limit.time_left > 0.0:
		await tree.physics_frame
	assert(GameState.day1_routine.get("night_curtains_closed", false))
	assert(bed.can_sleep(), bed.get_prompt())
	print("CAMPAIGN NIGHT door/open, window, curtains, bed verified")
	return true


func _day2_caption_until(stage: int, mission: Node) -> void:
	for _frame in 1200:
		if int(GameState.day2_stage)==stage and not mission._locked:
			return
		if player._hint_manual:
			for pressed in [true,false]:
				var e := InputEventKey.new()
				e.keycode = KEY_ENTER
				e.pressed = pressed
				Input.parse_input_event(e)
				await get_tree().process_frame
		else:
			await get_tree().process_frame
	assert(false,"Day 2 scripted dialogue did not complete")


func _wait_phase(phase: GameState.Phase) -> void:
	while GameState.phase != phase:
		await get_tree().process_frame


func _clean() -> void:
	for spot in world.get_node("Двор/Уборка")._spots:
		if spot.required_for_cleanup and spot.available_today():
			spot.hold_interact()
	assert(GameState.current_tasks.clean_yard)


func _cook() -> void:
	var bread := world.find_child("ToastItem", true, false)
	var toaster = world.find_child("Toaster", true, false)
	bread.interact(player)
	toaster.interact(player)
	while toaster.progress < 0.64:
		await get_tree().process_frame
	toaster.interact(player)
	toaster.interact(player)
	world.find_child("DrinkCan", true, false).interact(player)
	assert(GameState.current_tasks.cook)


func _sleep_and_play_dream(night: int) -> void:
	var tree := get_tree()
	var bed = tree.current_scene.get_node("Жилое крыло/Спальня/Кровать")
	assert(bed.can_sleep(), bed.get_prompt())
	bed.interact()
	await tree.scene_changed
	var dream := tree.current_scene
	assert(dream.scene_file_path.ends_with("dream_%d.tscn" % (night + 1)))
	match night:
		0:
			# Dream 1 has a separate actual first-person run from the bed over all
			# five memory pages and chair dialogue. This campaign harness uses the
			# public dream finish instead of the old automatic tree/dialogue path.
			if SceneHandoff.busy:
				await SceneHandoff.destination_revealed
			dream.finish_dream()
			await tree.scene_changed
		1:
			assert(await _drive_red_room(dream, _red_branch, OS.get_cmdline_user_args().has("all-topics")),
				"New red room path did not reach Day 2")
		2:
			var controller = dream.get_node("CutsceneController")
			assert(await _read_manual_caption(dream._player, "Последний день"))
			assert(await _read_manual_caption(dream._player, "Она врёт"))
			while not controller._choice_ui:
				await tree.process_frame
			controller._choose(dream, _skip_optional)
			assert(await _read_manual_caption(dream._player, "холод будто" if _skip_optional else "Нет. Я дойду"))
			await tree.scene_changed
	await _bind_arrived_world(night)


func _bind_arrived_world(night: int) -> void:
	var tree := get_tree()
	world = tree.current_scene
	player = world.get_node("Игрок")
	if night == 0:
		# The real title and two reveal-paced thoughts run after the cover.
		var deadline := tree.create_timer(32.0, false)
		var morning := world.get_node("Дни/День 1/День/MorningRoutine")
		while morning.morning_step() != "find_kitchen" and deadline.time_left > 0.0:
			await tree.process_frame
		assert(morning.morning_step() == "find_kitchen",
			"Day 1 genuine wake/title did not finish: %s" % morning.morning_step())
	else:
		var restored := tree.create_timer(24.0, false)
		while (not player.can_move or player.is_fading or not player.is_on_floor()) and restored.time_left > 0.0:
			await tree.physics_frame
	assert(GameState.day == night + 1 and GameState.phase == GameState.Phase.DAY and player.can_move)
	print("CAMPAIGN MORNING ", GameState.day)


func _clear_view(from: Vector3, to: Vector3, ignore_safety: bool = false) -> bool:
	var exclusions: Array[RID] = [player.get_rid()]
	var space := player.get_world_3d().direct_space_state
	var query := PhysicsRayQueryParameters3D.create(from, to, 1, exclusions)
	var hit := space.intersect_ray(query)
	while ignore_safety and not hit.is_empty() and "Barrier" in str(hit.collider.name):
		exclusions.append(hit.rid)
		query.exclude = exclusions
		hit = space.intersect_ray(query)
	if not hit.is_empty():
		print("VIEW BLOCK ", hit.collider.name, " at ", hit.position)
	return hit.is_empty()


func _finale(_legacy_verdict: bool) -> void:
	var tree := get_tree()
	player.global_position = Vector3(7.5, 0.05, 1.7)
	await tree.create_timer(0.6).timeout
	print("CAMPAIGN RETURN ", player.global_position, " inside=", world.get_node("Точки/Возвращение в храм").overlaps_body(player), " tasks=", GameState.current_tasks)
	await _wait_phase(GameState.Phase.EVENING)
	var pastor=world.get_node("Третьи сутки")
	pastor._end_target.interact(player)
	await _wait_phase(GameState.Phase.NIGHT)
	var finale = world.get_node("Дни/День 3/Ночь/Финал")
	assert(finale._stage == finale.Stage.LIGHT_CANDLES)
	print("CAMPAIGN FINALE START")
	for candle in finale.get_node("Candles").get_children():
		candle.hold_interact()
	finale.cross_pickup.interact(player)
	assert(finale._hand_cross.visible and finale._hand_cross.get_parent().name == "HandSlot")
	for point in [Vector3(16.5, -0.14, 5.5), Vector3(15.8, -0.14, 16), Vector3(11.6, -0.14, -17), Vector3(-12.0, -0.14, 17)]:
		player.global_position = point
		await tree.create_timer(0.2).timeout
		assert(finale._stage == finale.Stage.WAIT_YARD)
	player.global_position = Vector3(8, -0.12, 15.4)
	await tree.create_timer(0.3).timeout
	assert(finale._in_arena and finale._stage == finale.Stage.EXORCISM)
	player.global_position = Vector3(14.6, -0.12, -14.4)
	await tree.create_timer(0.35).timeout
	var hp: int = finale._hp
	var shadow_pos: Vector3 = finale._shadows[0].global_position
	await tree.create_timer(1.8).timeout
	assert(not finale._in_arena and finale._hp == hp and finale._shadows[0].global_position == shadow_pos)
	player.global_position = Vector3(-8, -0.12, 15.4)
	await tree.create_timer(0.2).timeout
	assert(finale._in_arena and finale._wave_index == 0)

	for shadow in finale._shadows:
		while not shadow.active:
			await tree.process_frame
		assert(await _pray_at_shadow(shadow, finale), "Could not banish %s with real E hold" % shadow.name)
	while finale._stage != finale.Stage.FINAL_CONFESSION:
		await tree.process_frame
	assert(finale._hp > 0 and not world.get_node("%Ветер").playing)
	var lifecycle:=QALifecycle.new()
	lifecycle.watch(world)
	var score_before:=Vector2i(GameState.temptation,GameState.faith)
	var answers_before:=Vector2i(GameState.bath_answer,GameState.red_room_answer)
	finale.demon_final.interact(player)
	assert(await _read_manual_caption(player, "Ты правда думаешь", 4.5))
	assert(await _read_manual_caption(player, "Она ждала"))
	assert(await _read_manual_caption(player, "Здесь тебя"))
	# Since the Snow Road was authored, the altar is an entry, not the ending
	# selector or restart menu. Both final decisions remain playable in its own
	# existing QA matrix (smoke_dream3), never inferred from Day 3's scores.
	for i in 1000:
		if tree.current_scene and tree.current_scene.scene_file_path=="res://scenes/dreams/dream_4.tscn":break
		await tree.physics_frame
	assert(tree.current_scene and tree.current_scene.scene_file_path=="res://scenes/dreams/dream_4.tscn")
	assert(GameState.day==3 and GameState.phase==GameState.Phase.NIGHT)
	assert(GameState.last_ending.is_empty() and GameState.snow_road_choice==GameState.SnowRoadChoice.UNSET)
	assert(Vector2i(GameState.temptation,GameState.faith)==score_before and Vector2i(GameState.bath_answer,GameState.red_room_answer)==answers_before)
	var walk:=preload("res://tools/day3_walk.gd").new()
	walk.standalone=false;add_child(walk);await walk.first_snow_step();assert(walk.bad==0);walk.queue_free()
	assert(lifecycle.expect_freed("legacy Night 3 world released"))
	print("CAMPAIGN_RESULT fails=0 route=legacy altar -> first step on Snow Road")
	tree.quit()



## Keep the player's actual collider and E ray enabled. Dressing can occlude
## the old fixed southern pose, so find a legal stance around each shadow.
func _pray_at_shadow(shadow: Node3D, finale: Node) -> bool:
	var tree := get_tree()
	var head := player.get_node("Head") as Node3D
	var ray := head.get_node("RayCast3D") as RayCast3D
	var has_target := false
	for degrees in [0.0, 45.0, -45.0, 90.0, -90.0, 135.0, -135.0, 180.0]:
		var feet := shadow.global_position + Vector3(0, 0.035, -2.88).rotated(Vector3.UP, deg_to_rad(degrees))
		if not finale._arena_bounds.has_point(Vector2(feet.x, feet.z)):
			continue
		if not _clear_view(feet + Vector3.UP * 1.7, shadow.global_position + Vector3.UP * 1.35):
			continue
		player.velocity = Vector3.ZERO
		player.global_position = feet
		await tree.physics_frame
		await tree.physics_frame
		head.look_at(shadow.global_position + Vector3.UP * 1.35, Vector3.UP)
		ray.force_raycast_update()
		if finale._in_arena and ray.get_collider() == shadow:
			has_target = true
			break
	if not has_target:
		push_error("No in-arena stance can target " + str(shadow.name))
		return false
	var hold_ticks := ceili((shadow.get_hold_duration() + 0.32) * Engine.physics_ticks_per_second)
	Input.action_press("interact")
	for _frame in hold_ticks:
		head.look_at(shadow.global_position + Vector3.UP * 1.35, Vector3.UP)
		await tree.physics_frame
		if not shadow.active:
			break
	Input.action_release("interact")
	await tree.physics_frame
	if not shadow.active:
		print("CAMPAIGN PRAYER real hold banished ", shadow.name)
	return not shadow.active
