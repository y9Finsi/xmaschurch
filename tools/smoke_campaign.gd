extends "res://tools/smoke_sleep.gd"

# All phase changes and dreams run through the game. Positioning is scripted
# except on the roof route, where the real movement input is used.
const QueueDriver = preload("res://tools/smoke_day1.gd")
const RoofDriver = preload("res://tools/smoke_roof.gd")
const MorningDriver = preload("res://tools/day1_morning_route.gd")
const ChoreDriver = preload("res://tools/day1_routine_probe.gd")

var world: Node
var player: CharacterBody3D
var _skip_optional := OS.get_cmdline_user_args().has("demon")
var _final_only_accept := OS.get_cmdline_user_args().has("accept-final")
var _threshold_accept := OS.get_cmdline_user_args().has("accept-threshold")


func _ready() -> void:
	get_tree().create_timer(750.0).timeout.connect(func():
		push_error("Таймаут прохождения, день %d, фаза %s" % [GameState.day, GameState.get_phase_name()])
		get_tree().quit(1)
	)
	call_deferred("_campaign")


func _campaign() -> void:
	var tree := get_tree()
	tree.current_scene = null
	GameState.reset_game()
	tree.change_scene_to_file("res://main.tscn")
	await tree.scene_changed
	await _intro(tree.current_scene)
	await _sleep_and_play_dream(0)

	var wash = world.get_node("Двор/Баня/WashInteract")
	wash.hold_interact()
	assert(not wash._at_glass and not GameState.washed_night_two)
	var morning := MorningDriver.new()
	assert(await morning.run(self, world), "Day 1 morning route failed")
	var chores := ChoreDriver.new()
	chores.standalone = false
	add_child(chores)
	assert(await chores.exercise_campaign(world), "Day 1 chores route failed")
	chores.queue_free()
	await _wait_phase(GameState.Phase.EVENING)

	var driver := QueueDriver.new()
	driver.standalone = false
	add_child(driver)
	driver.church = world
	driver.queue = world.get_node("%Аналой")
	await driver._run()
	assert(driver.fails.is_empty())
	driver.queue_free()
	assert(GameState.phase == GameState.Phase.NIGHT)
	var desk = world.get_node("%Аналой")
	var bed = world.get_node("Жилое крыло/Спальня/Кровать")
	var entrance = world.get_node("%Здание/Structure/Doors/MainDoor")
	assert(not bed.can_sleep() and desk.work_light_pending)
	desk.interact()
	assert(not desk.work_light_pending)
	# The queue finishes before the last visible visitor reaches the exit.
	# Wait for their door choreography before checking the player's closure.
	var departure_deadline := tree.create_timer(16.0, false)
	while desk.has_departing_visitors() and departure_deadline.time_left > 0.0:
		await tree.physics_frame
	assert(not desk.has_departing_visitors(), "Parishioners did not finish departing")
	if not entrance.is_open:
		entrance.set_open_immediate(true)
	assert(not bed.can_sleep())
	entrance.interact()
	await tree.create_timer(0.7).timeout
	assert(bed.can_sleep())
	var beats = world.get_node("События двора")
	if not _skip_optional:
		player.global_position = world.get_node("Точки/У окна").global_position
		var wake: Marker3D = world.get_node("Точки/Пробуждение")
		var figure: Sprite3D = beats.get_node("PorchFigure")
		var look: Node3D = player.get_node("Head")
		look.look_at(figure.global_position, Vector3.UP)
		await tree.create_timer(0.35).timeout
		assert(figure.visible and beats._window_seen)
		assert(_clear_view(wake.global_position + Vector3.UP * 1.64, figure.global_position))
		await tree.create_timer(2.5).timeout
		assert(not figure.visible and not beats.get_node("PassingLight").visible,
			"Seen window silhouette and its light must vanish")
		assert(bed.can_sleep(), bed.get_prompt())
		print("CAMPAIGN WINDOW sighting and disappearance verified")
	await _sleep_and_play_dream(1)

	beats = world.get_node("События двора")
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
	# The dedicated day2_story_probe drives the real path, gaze and retry.
	# Campaign smoke checks handoff from the now-completed story to the bath.
	GameState.set_day2_stage(GameState.Day2Stage.COMPLETE)
	await _wait_phase(GameState.Phase.NIGHT)
	assert(not beats.mitten.visible and not world.get_node("Жилое крыло/Спальня/Кровать").can_sleep())
	player.global_position = Vector3(11.8, -0.14, -15.2)
	await tree.create_timer(0.3).timeout
	assert(beats._approach_played and not beats.get_node("PorchFigure").visible)
	world.find_child("Вход в баню", true, false).interact(player)
	await tree.create_timer(1.35).timeout
	assert(player.global_position.y < -59.0)
	wash = world.get_node("Двор/Баня/WashInteract")
	wash.begin_hold()
	wash.end_hold()
	assert(not wash._at_glass)
	wash.hold_interact()
	assert(wash._at_glass)
	wash.interact(player)
	assert(wash._choice_ui)
	var verdict := _skip_optional
	var wash_accept := verdict or _threshold_accept
	wash._choose(wash_accept)
	var wash_score := Vector2i(GameState.faith, GameState.temptation)
	wash._choose(not wash_accept)
	wash.hold_interact()
	assert(GameState.washed_night_two and not wash._at_glass and not wash._choice_ui)
	assert(Vector2i(GameState.faith, GameState.temptation) == wash_score)
	world.find_child("SaunaExitPortal", true, false).interact(player)
	await tree.create_timer(1.35).timeout
	assert(player.global_position.y > -1.0 and beats.get_node("BareTracks").visible)
	assert(beats.get_node("BareTracks").get_child_count() > 30)
	await _sleep_and_play_dream(2)

	beats = world.get_node("События двора")
	await _cook()
	await _clean()
	assert(GameState.roof_work_open())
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
	var cross = world.find_child("CrossRepairInteract", true, false)
	cross.interact(player)
	for i in 3:
		while cross._progress < 0.4 or cross._progress > 0.6 or cross._attempt_sweep == cross._sweep:
			await tree.process_frame
		cross.interact(player)
	assert(cross._staging_choice and not cross._choice_ui)
	await tree.create_timer(2.1).timeout
	assert(cross._choice_ui)
	print("CAMPAIGN ROOF CHOICE")
	var cross_accept := verdict or _threshold_accept
	cross._choose(cross_accept)
	var cross_score := Vector2i(GameState.faith, GameState.temptation)
	cross._choose(not cross_accept)
	cross.interact(player)
	assert(Vector2i(GameState.faith, GameState.temptation) == cross_score)
	assert(not cross._playing and not cross._choice_ui)
	await tree.create_timer(1.7).timeout
	assert(GameState.phase == GameState.Phase.DAY and beats.get_node("DoorDark").visible)
	assert(is_zero_approx(world.get_node("Двор/Сруб/Фонарь").light_energy))
	path.reverse()
	assert(await roof.walk(path))
	assert(await roof.use_ladder(scaffold, true))
	assert(not beats.get_node("PorchFigure").visible)
	roof.queue_free()
	await _finale(verdict or _final_only_accept or _threshold_accept)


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
			dream.get_node("AngelInteract").interact()
			assert(await _read_manual_caption(dream._player, "Время здесь"))
			assert(await _read_manual_caption(dream._player, "Но завтра"))
			await tree.scene_changed
		2:
			var controller = dream.get_node("CutsceneController")
			assert(await _read_manual_caption(dream._player, "Последний день"))
			assert(await _read_manual_caption(dream._player, "Она врёт"))
			while not controller._choice_ui:
				await tree.process_frame
			controller._choose(dream, _skip_optional)
			assert(await _read_manual_caption(dream._player, "холод будто" if _skip_optional else "Нет. Я дойду"))
			await tree.scene_changed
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
		await tree.create_timer(2.2).timeout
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


func _finale(verdict: bool) -> void:
	var tree := get_tree()
	player.global_position = Vector3(7.5, 0.05, 1.7)
	await tree.create_timer(0.6).timeout
	print("CAMPAIGN RETURN ", player.global_position, " inside=", world.get_node("Точки/Возвращение в храм").overlaps_body(player), " tasks=", GameState.current_tasks)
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
	finale.demon_final.interact(player)
	assert(await _read_manual_caption(player, "Ты правда думаешь", 4.5))
	assert(await _read_manual_caption(player, "Она ждала"))
	assert(await _read_manual_caption(player, "Здесь тебя"))
	while not finale.demon_final._choice_ui:
		await tree.process_frame
	var probe := QALifecycle.new()
	probe.watch(world)
	var before := Vector2i(GameState.temptation, GameState.faith)
	if _final_only_accept:
		assert(before.x == 0 and before.y >= 2, str(before))
	elif _threshold_accept:
		assert(before.x == 2 and before.y >= 3, str(before))
	var expected := "demon" if _skip_optional or _threshold_accept else "angel"
	finale.demon_final._finish(verdict, player)
	finale.demon_final._finish(not verdict, player)
	var farewell := "Добро пожаловать" if expected == "demon" else ("Мне домой" if verdict else "Дальше ты сам")
	assert(await _read_manual_caption(player, farewell))
	await tree.scene_changed
	var after := Vector2i(GameState.temptation, GameState.faith)
	assert(after == before + (Vector2i(1, 0) if verdict else Vector2i(0, 1)))
	assert(GameState.last_ending == expected)
	print("CAMPAIGN ENDING (temptation, faith) ", before, " -> ", after, " accepted=", verdict, " ending=", expected)
	probe.watch(tree.current_scene)
	if SceneHandoff.busy:
		await SceneHandoff.destination_revealed
	tree.current_scene._on_retry()
	await SceneHandoff.destination_revealed
	await QALifecycle.settle(tree)
	assert(probe.expect_freed("campaign ending " + expected))
	assert(GameState.day == 0 and not GameState.washed_night_two and GameState.completed_repairs.is_empty() and GameState.last_ending.is_empty())
	print("CAMPAIGN_RESULT fails=0 ending=", expected)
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
