extends Node

const WorldStream := preload("res://scripts/world_scene_stream.gd")
var failures := 0


func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)


func _ready() -> void:
	get_tree().create_timer(60.0, true, false, true).timeout.connect(func():
		push_error("WORLD_RESULT timeout")
		get_tree().quit(1))
	var world := preload("res://main.tscn").instantiate()
	var flow = world.get_node("Системы/Смена дня")
	var intro = world.get_node("Дни/День 0/Вступление")
	check(flow.morning_spawn == world.get_node("Точки/Пробуждение"), "MorningSpawn")
	check(flow.night_beat_point == world.get_node("Точки/Ночной стук"), "NightKnock")
	check(flow.get_node(flow.bedroom_lamp_path) == intro.get_node(intro.bedroom_lamp_path), "BedroomLamp")
	check(flow.get_node_or_null(flow.knock_audio_path) == world.get_node("Системы/Общий свет и звук/KnockAudio"), "KnockAudio")
	check(intro.get_node(intro.door_cold_light_path) == world.get_node("Системы/Общий свет и звук/DoorColdLight"), "DoorColdLight")
	var cold = world.get_node("Дни/День 0/Начальная сцена")
	check(cold.get_node(cold.player_path) == world.get_node("Игрок"), "ColdStart Player")
	check(cold.get_node(cold.camera_path) == world.get_node("Дни/День 0/Камера вступления"), "ColdStart Camera")
	check(cold.get_node(cold.door_path) == intro.get_node(intro.DOOR_PATH), "MainDoor")
	check(intro.get_node(intro.ALTAR_PATH) == world.get_node("Храм/Мебель/Аналой"), "AltarInteract")
	var desk := world.get_node("%Аналой") as Node3D
	check(desk.has_node("Стол с книгой/Столешница"), "Модель аналоя")
	check(not desk.has_node("Записка вступления"), "Удалена недоступная записка вступления")
	check(not intro.has_node("LightSteps") and not intro.has_node("WetTrail") and world.has_node("Исповедь/Мокрый след"), "Нет дубликатов шагов света и следов; следы исповеди на месте")
	check(intro.has_node("Flames/Side") and intro.has_node("Flames/Columns"), "Сохранены общие маркеры свечей")
	check(world.get_node("%Скамьи").get_child_count() == 8, "Скамьи")
	var stages := world.get_node("Дни").get_children()
	var sample := stages[2] as CharacterStage
	sample.phase = GameState.Phase.NIGHT
	sample.visible = false
	sample.apply_preview(StageKit.make_snapshot(2, -1))
	check(sample.visible, "Любая фаза")
	sample.apply_preview(StageKit.make_snapshot(2, GameState.Phase.DAY))
	check(not sample.visible, "Ночное событие днём")
	sample.clear_preview()
	check(not sample.visible, "Восстановление видимости")
	sample.phase = -1
	var bed := world.get_node("Жилое крыло/Спальня/Кровать") as Node3D
	bed.position.x += 0.15
	var edited := bed.position
	GameState.day = 1
	GameState._load_tasks_for_day(1)
	GameState.skip_day_spawn = true
	GameState.phase = GameState.Phase.DAY
	var tree := get_tree()
	await tree.process_frame
	tree.current_scene = null
	tree.root.add_child(world)
	tree.current_scene = world
	var door = intro.get_node(intro.DOOR_PATH)
	check(door._leaves.size() == 2, "Две створки входной двери")
	check(door.has_node("Door_I_A/Ручка") and door.has_node("Door_I_B/Ручка"), "Ручки двери")
	check(desk._collect_seats().size() == 16, "Места на скамьях")
	for i in 3:
		await get_tree().physics_frame
	var space := desk.get_world_3d().direct_space_state
	for point in [desk.global_position, Vector3(0, -0.2, 17), Vector3(-7, -0.2, 12), Vector3(18, -0.2, 16), Vector3(-4.5, 0, 6.90), Vector3(0, 0, 8), Vector3(4.5, 0, 9.5), Vector3(2.05, -0.2, -14.72), Vector3(2.05, 18.35, -9.2), Vector3(1.05, 18.35, -0.83), Vector3(0, 18.35, 3.76), flow.morning_spawn.global_position - Vector3.UP * 0.05, world.get_node("Двор/Сруб/Выход из бани").global_position - Vector3.UP * 0.06]:
		var ray := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.05, point + Vector3.DOWN * 0.1, 1, [world.get_node("Игрок").get_rid()])
		var hit := space.intersect_ray(ray)
		check(not hit.is_empty() and absf(hit.position.y - point.y) < 0.01, "Высота пола " + str(point))
	check(bed.position == edited, "Позиция кровати перезаписана")
	bed.position.x -= 0.15
	var doors := [door, world.get_node("%Здание/Structure/Doors/EastExitDoor"), world.get_node("%Здание/Structure/Doors/WingDoor"), world.get_node("Жилое крыло/Вход в спальню/Дверь")]
	for item in doors:
		item.set_open_immediate(true)
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(doors[1].is_locked, "Боковой выход завален в начале Дня 1")
	check(preload("res://tools/check_routes.gd").run(world, false) == 0, "Обход завала через главный вход")
	for item in doors:
		item.set_open_immediate(false)
	var closet = world.get_node("Жилое крыло/Спальня/Шкаф")
	closet.interact()
	check(closet._inside and not world.get_node("Игрок").can_move, "Шкаф")
	closet._set_inside(false)
	check(world.get_node("Игрок").can_move, "Выход из шкафа")
	var cleanup = world.get_node("Двор/Уборка")
	check(cleanup._spots.all(func(spot: Node): return not (spot.required_for_cleanup and spot.available_today())),
		"Старые точки выключены в День 1")
	GameState.day = 2
	GameState._load_tasks_for_day(2)
	GameState.state_changed.emit()
	for spot in cleanup._spots:
		if spot.required_for_cleanup and spot.available_today():
			spot.hold_interact()
	check(GameState.current_tasks.clean_yard, "Прежняя уборка работает в День 2")
	await check_sauna(world)
	# Check the catalog's interior targets only after the actual portal made
	# the streamed room present, not on the untouched placeholder tree.
	var locations: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/debug_locations.json"))
	for entry in locations.locations:
		if entry.scene == "res://main.tscn" and entry.has("spawn_node"):
			check(world.find_child(entry.spawn_node, true, false) != null, "Точка перехода " + entry.spawn_node)
	for d in range(4):
		GameState.day = d
		GameState.state_changed.emit()
		await tree.process_frame
		# The streamed Day 1 stage can replace a placeholder during reset.
		stages = world.get_node(^"Дни").get_children()
		for stage: Node in stages:
			if not stage is CharacterStage:
				check(false, "Неактивный узел дня: " + stage.name)
				continue
			check(stage.visible == (stage.day == d), "Видимость " + stage.name)
			check(stage.can_process() == (stage.day == d), "Обработка " + stage.name)
		for period in range(3):
			GameState.phase = period
			GameState.state_changed.emit()
			for stage: Node in world.get_node(^"Дни").get_children():
				if not stage is CharacterStage:
					continue
				for layer in stage.get_children():
					if layer is CharacterStage:
						var active: bool = stage.day == d and layer.phase == period
						check(layer.is_visible_in_tree() == active, str(layer.get_path()))
						check(layer.can_process() == active, "Process " + str(layer.get_path()))
	check(world.get_node("Системы/Дневник").can_process(), "DiaryUI")
	await tree.process_frame
	var day3 := tree.get_first_node_in_group("day3_director")
	check(is_instance_valid(day3) and day3._boot and is_instance_valid(day3.candles), "Действующий контроллер Дня 3")
	if is_instance_valid(day3) and day3._boot:
		day3.commit_night_route()
		check(day3.data.get("route") == "sleep", "Обычная ночь Дня 3 ведёт к сну без старого финала")
	check(not world.has_node(^"Дни/День 3/Ночь/Финал"), "Архивная сцена не входит в действующую ночь Дня 3")
	print("WORLD_RESULT fails=", failures)
	get_tree().quit(int(failures > 0))


func check_sauna(world: Node) -> void:
	var bed = world.get_node("Жилое крыло/Спальня/Кровать")
	var enter := world.get_node(^"Двор/Сруб/Крыльцо/Вход в баню")
	var player := world.get_node(^"Игрок") as CharacterBody3D
	check(world.get_node_or_null(WorldStream.SAUNA_NODE) is InstancePlaceholder and not world.sauna_is_ready(), "Баня ещё не загружена в начале прохода")
	if not await _pass_sauna_portal(enter, player):
		return
	var inside := world.get_node_or_null(WorldStream.SAUNA_NODE) as Node3D
	check(is_instance_valid(inside), "Портал дождался бани и её коллизий")
	if not is_instance_valid(inside):
		return
	var leave := inside.get_node(^"SaunaExitPortal")
	var wash := inside.get_node(^"WashInteract")
	if not await _pass_sauna_portal(leave, player) or not await _pass_sauna_portal(enter, player):
		return
	wash.hold_interact()
	check(not wash._at_glass and not GameState.washed_night_two, "Спокойное мытьё днём")
	for accept in [false, true]:
		GameState.reset_game()
		check(not GameState.washed_night_two, "Сброс мытья")
		GameState.day = 2
		GameState.set_phase(GameState.Phase.NIGHT)
		check(not bed.can_sleep() and "бане" in bed.get_prompt(), "Сон до мытья")
		wash.begin_hold()
		wash.end_hold()
		check(not wash._at_glass and not wash._water, "Прерванное удержание")
		wash.hold_interact()
		check(inside.get_node("SaunaScareSprite").visible, "Тень за стеклом")
		wash.interact(player)
		wash.cancel_wash()
		check(GameState.needs_wash() and player.can_process(), "Отмена выбора")
		wash.hold_interact()
		wash.interact(player)
		wash._choose(accept)
		check(bed.can_sleep(), "Сон после мытья")
		wash.hold_interact()
		check(not GameState.finish_wash(not accept), "Повторный выбор")
		check(GameState.washed_night_two and GameState.faith == int(not accept) and GameState.temptation == int(accept), "Очки за выбор")
		check(player.can_process() and not wash._at_glass and not wash._choice_ui, "Возврат управления")


func _pass_sauna_portal(portal: Node, player: CharacterBody3D) -> bool:
	portal.interact(player)
	portal.interact(player) # Duplicate E must not start a second teleport.
	var timeout := get_tree().create_timer(12.0, false)
	var arrived := false
	while timeout.time_left > 0.0:
		await get_tree().physics_frame
		var dest := portal.get_node_or_null(portal.destination) as Marker3D
		arrived = is_instance_valid(dest) and not portal._busy and not player.is_fading \
				and player.global_position.distance_to(dest.global_position) < 0.15 and player.is_on_floor()
		if arrived:
			break
	check(arrived, "Переход " + portal.name)
	return arrived
