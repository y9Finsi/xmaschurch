extends "res://tools/smoke_sleep.gd"

# Fixtures may position the actor near a real interaction. Progression and
# story flags remain in one GameState; no F1 jumps or forced dream completion
# are used in the full route. `day1-only` is a separate seeded wake fixture.
const QueueDriver = preload("res://tools/smoke_day1.gd")
const RoofDriver = preload("res://tools/smoke_roof.gd")
const MorningDriver = preload("res://tools/day1_morning_route.gd")
const ChoreDriver = preload("res://tools/day1_routine_probe.gd")
const FirstDreamDriver = preload("res://tools/dream1_rework_probe.gd")
const SnowRoadDriver = preload("res://tools/smoke_dream3.gd")
const FamilyDriver = preload("res://tools/campaign_family_driver.gd")
const ENDING := "res://scenes/ui/ending_screen.tscn"

const EXPECTED_NIGHT_DESTINATIONS := [
	"res://scenes/dreams/dream_0.tscn",
	"res://scenes/dreams/dream_1.tscn",
	FestiveCampaign.FESTIVE,
]

var qa_stage := "boot"
var qa_summary: Dictionary = {}
var _qa_acknowledged := false
var _morning_only := OS.get_cmdline_user_args().has("day1-morning-only")
var _day1_only := OS.get_cmdline_user_args().has("day1-only") or _morning_only
var _red_branch := "ignore"
var world: Node
var player: CharacterBody3D
var _skip_optional := OS.get_cmdline_user_args().has("demon")
var _threshold_accept := OS.get_cmdline_user_args().has("accept-threshold")


func _ready() -> void:
	get_tree().create_timer(1900.0).timeout.connect(func():
		push_error("Таймаут прохождения, этап %s, день %d, фаза %s" % [qa_stage, GameState.day, GameState.get_phase_name()])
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
	if OS.get_cmdline_user_args().has("family-only"):
		await _family_fixture()
		return
	if _day1_only:
		# This suite begins at the actual end-of-dream → wake handoff. Do
		# not replay the unrelated Day 0 intro in each choice combination.
		GameState.has_entered_church = true
		GameState.day0_stage = GameState.Day0Stage.BEDROOM
		GameState.set_phase(GameState.Phase.NIGHT)
		tree.change_scene_to_file("res://scenes/dreams/dream_0.tscn")
		await tree.scene_changed
		tree.current_scene.finish_dream()
		await tree.scene_changed
		if not await _bind_arrived_world(0):
			tree.quit(1)
			return
	else:
		tree.change_scene_to_file("res://main.tscn")
		await tree.scene_changed
		if not await _intro(tree.current_scene) or not await _sleep_and_play_dream(0):
			tree.quit(1)
			return

	qa_stage = "day1-morning"
	assert(await _check_day1_sauna_gate(), "Day 1 sauna readiness or wash gate failed")
	var morning := MorningDriver.new()
	assert(await morning.run(self, world), "Day 1 morning route failed")
	if _morning_only:
		print("DAY1_SAUNA_MORNING_ROUTE PASS")
		tree.unload_current_scene()
		await QALifecycle.settle(tree, true)
		tree.quit(0)
		return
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
	if not await _sleep_and_play_dream(1):
		tree.quit(1)
		return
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
	if not await _sleep_and_play_dream(2):
		tree.quit(1)
		return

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
		assert(not day3.bad and tree.current_scene.scene_file_path=="res://scenes/dreams/dream_3.tscn")
		print("CAMPAIGN NIGHT3 alternate gates -> actual bed -> Snow Road")
	else:
		await _ordinary_day3_bed()
	day3.queue_free()
	await _snow_to_credits(cross_accept)


func _check_day1_sauna_gate() -> bool:
	# The bath is no longer mounted during Day 1's wake. The fixture looks
	# inside it without changing the player's position or resuming game flow;
	# use the same readiness contract as the exterior portal.
	var lifetime := get_tree().current_scene
	if not await world.ensure_sauna_ready() or get_tree().current_scene != lifetime:
		return false
	var wash := world.get_node_or_null("Двор/Баня/WashInteract")
	if not is_instance_valid(wash) or not world.sauna_is_ready():
		return false
	wash.hold_interact()
	print("CAMPAIGN DAY1 SAUNA loaded through readiness gate")
	return not wash._at_glass and not GameState.washed_night_two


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
	var deadline := get_tree().create_timer(28.0, false)
	while GameState.phase != phase and deadline.time_left > 0.0:
		await get_tree().process_frame
	assert(GameState.phase == phase, "Campaign phase stalled: day=%d current=%s wanted=%s tasks=%s" % [
		GameState.day, GameState.get_phase_name(), GameState.Phase.keys()[phase], GameState.current_tasks])
	print("CAMPAIGN PHASE day=", GameState.day, " phase=", GameState.get_phase_name())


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


func _sleep_and_play_dream(night: int) -> bool:
	var tree := get_tree()
	var bed = tree.current_scene.get_node("Жилое крыло/Спальня/Кровать")
	assert(bed.can_sleep(), bed.get_prompt())
	var expected_path: String = EXPECTED_NIGHT_DESTINATIONS[night]
	var dawn: Node
	if night == 0:
		qa_stage = "dream0-apartment-to-dawn"
		dawn = FirstDreamDriver.new()
		dawn.standalone = false
		add_child(dawn)
		dawn.arm_campaign(int(_skip_optional), int(_skip_optional))
	bed.interact()
	await tree.scene_changed
	var dream := tree.current_scene
	assert(dream.scene_file_path == expected_path, "Night %d opened %s, expected %s" % [night, dream.scene_file_path, expected_path])
	match night:
		0:
			var played: bool = await dawn.play_campaign()
			dawn.queue_free()
			if not played:
				push_error("Dream 0 apartment-to-dawn route failed")
				return false
		1:
			if not await _drive_red_room(dream, _red_branch, OS.get_cmdline_user_args().has("all-topics")):
				push_error("Red Room phone path did not reach Day 2")
				return false
		2:
			if not await FestiveCampaign.finish(tree, true):
				push_error("Festive platform/crossing/audience route did not lead to Day 3")
				return false
	return await _bind_arrived_world(night)


func _bind_arrived_world(night: int) -> bool:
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
	assert(GameState.day == night + 1 and GameState.phase == GameState.Phase.DAY and player.can_move and player.is_on_floor() and not player.is_fading)
	print("CAMPAIGN MORNING ", GameState.day)
	return true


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


func _ordinary_day3_bed() -> void:
	var tree := get_tree()
	player.global_position = Vector3(7.5, 0.05, 1.7)
	await _wait_phase(GameState.Phase.EVENING)
	var pastor := world.get_node("Третьи сутки")
	pastor._end_target.interact(player)
	await _wait_phase(GameState.Phase.NIGHT)
	assert(pastor.data.route == "sleep" and not world.has_node("Дни/День 3/Ночь/Финал"))
	var lifecycle := QALifecycle.new()
	lifecycle.watch(world)
	var score_before := Vector2i(GameState.temptation, GameState.faith)
	var answers_before := Vector2i(GameState.bath_answer, GameState.red_room_answer)
	var walk := preload("res://tools/day3_walk.gd").new()
	walk.standalone = false
	add_child(walk)
	walk.grab_world(world, player)
	player.global_position = world.get_node("Точки/Пробуждение").global_position
	player.velocity = Vector3.ZERO
	await walk.bed_to_snow()
	assert(walk.bad == 0)
	walk.queue_free()
	assert(GameState.day == 3 and GameState.phase == GameState.Phase.NIGHT)
	assert(GameState.last_ending.is_empty() and GameState.snow_road_choice == GameState.SnowRoadChoice.UNSET)
	assert(Vector2i(GameState.temptation, GameState.faith) == score_before and Vector2i(GameState.bath_answer, GameState.red_room_answer) == answers_before)
	assert(lifecycle.expect_freed("ordinary Night 3 world released"))
	print("CAMPAIGN NIGHT3 ordinary bed -> first input step on Snow Road")


func _snow_to_credits(alt_night: bool) -> void:
	qa_stage = "dream3-snow-road"
	var tree := get_tree()
	var ledger := Vector4i(GameState.faith, GameState.temptation, GameState.bath_answer, GameState.red_room_answer)
	var want_father := OS.get_cmdline_user_args().has("father-ending")
	var road := SnowRoadDriver.new()
	road.standalone = false
	add_child(road)
	var reached: bool = await road.play_campaign(want_father, alt_night, not alt_night)
	road.queue_free()
	if not reached:
		push_error("Snow Road did not reach the selected actual outcome")
		tree.quit(1)
		return
	assert(Vector4i(GameState.faith, GameState.temptation, GameState.bath_answer, GameState.red_room_answer) == ledger)
	if not want_father and not await _play_family(alt_night):
		push_error("Family day did not reach actual gift and credits")
		tree.quit(1)
		return
	await _finish_credits("father" if want_father else "family", "alt-gates" if alt_night else "ordinary", ledger)


# Focused Night/Morning 4 fixture for localizing failures. It does not claim
# the Snow Road choice or any preceding day. The full route does not use it.
func _family_fixture() -> void:
	var tree := get_tree()
	GameState.wake_after_snow_road()
	if _threshold_accept:
		GameState.day3_routine["route"] = "gates"
		GameState.day3_routine["praised"] = true
	assert(tree.change_scene_to_file("res://main.tscn") == OK)
	await tree.scene_changed
	var ledger := Vector4i(GameState.faith, GameState.temptation, GameState.bath_answer, GameState.red_room_answer)
	assert(await _play_family(_threshold_accept), "Family fixture failed")
	await _finish_credits("family", "family-only-spirits" if _threshold_accept else "family-only", ledger)


func _play_family(alt_night: bool) -> bool:
	qa_stage = "day4-family"
	var family := FamilyDriver.new()
	add_child(family)
	var ok: bool = await family.play(get_tree().current_scene, alt_night)
	family.queue_free()
	return ok


func _finish_credits(expected: String, route: String, ledger: Vector4i) -> void:
	var tree := get_tree()
	qa_stage = "credits"
	assert(await FestiveCampaign.wait_scene(tree, ENDING, 40.0))
	var credits := tree.current_scene
	assert(GameState.last_ending == expected and credits.title_label.text == credits.OUTCOMES[expected]["title"])
	var original_rate := Engine.time_scale
	Engine.time_scale = 3.0
	var rolling := tree.create_timer(125.0, false)
	while not credits.retry_btn.visible and rolling.time_left > 0.0:
		await tree.process_frame
	Engine.time_scale = original_rate
	assert(credits._credits_done and credits.retry_btn.visible, "The actual credits did not finish")
	assert(Vector4i(GameState.faith, GameState.temptation, GameState.bath_answer, GameState.red_room_answer) == ledger)
	print("CAMPAIGN_RESULT fails=0 route=", route, " ending=", expected, " credits_complete=true")
	tree.unload_current_scene()
	await QALifecycle.settle(tree, true)
	tree.quit(0)
