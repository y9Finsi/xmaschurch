extends "res://tools/room_pass_probe.gd"
## Game-camera pairs: -- <filename prefix>. With no argument, walks the added routes.

func _ready() -> void:
	var tree := get_tree()
	tree.create_timer(70.0).timeout.connect(func(): tree.quit(2))
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		await _make_world(GameState.Phase.DAY)
		await _audit_play()
	else:
		for phase in [GameState.Phase.DAY, GameState.Phase.NIGHT]:
			var night: bool = phase == GameState.Phase.NIGHT
			if (args.has("day") and night) or (args.has("night") and not night):
				continue
			await _make_world(phase)
			await _capture_audit(args[0], night, args.slice(1))
			remove_child(world)
			world.queue_free()
			await tree.process_frame
			if fail:
				break
	print("LAYOUT_AUDIT_RESULT fails=", fail)
	tree.quit(mini(fail, 1))


func _audit_play() -> void:
	await _check_interactions()  # Actual kitchen E, bedroom/wardrobe walk and use.
	var kitchen := world.get_node("Жилое крыло/Кухня")
	var runner := kitchen.get_node("Обстановка/DiningTable/Runner") as Node3D
	var table := kitchen.get_node("Обеденный стол") as Node3D
	check(runner.is_visible_in_tree() and runner.global_position.distance_to(table.global_position+Vector3(0,.811,-.305)) < .005,
		"runner follows the dining station")
	check(await _walk([Vector2(7.50, 0), Vector2(10.46, 0), Vector2(13.40, -.53),
		Vector2(13.40, 1.94), Vector2(13.40, 2.36), Vector2(13.40, 0.32), Vector2(10.47, 0)]),
		"player walks to fridge front and turns back without moving the dining chair")
	var outside := world.get_node("Двор/Сруб/Выход из бани") as Node3D
	var door := world.get_node("Двор/Сруб/Крыльцо/Вход в баню") as Node3D
	check(await aim(outside.global_position + Vector3.UP * .07, door, door.global_position + Vector3(.22, .25, 0)), "porch door is in E ray")
	await use(2)
	await get_tree().create_timer(1.35).timeout
	check(player.global_position.y < -59, "E enters the dry area")
	check(await _sauna_walk([Vector2(-.83,1.44), Vector2(-1.13,1.17)]), "dry change area is approachable from spawn")
	var changes := sauna.get_node("UndressInteract") as Node3D
	var towels := sauna.get_node("Interior/FoldedTowels") as Node3D
	check(await aim(player.global_position, changes, towels.global_position + Vector3.UP*.07), "point at visible towels for undress E")
	await use(2)
	check(changes._used, "E at the towels undresses")
	check(await _sauna_walk([Vector2(-1.27,.1), Vector2(-1.81,-.55)]), "separate hot bench approach")
	var relax := sauna.get_node("RelaxInteract") as Node3D
	check(await aim(player.global_position, relax, relax.global_position), "hot-bench hold in real eye ray")
	await use(108)
	check(await _sauna_walk([Vector2(-1.81,.56), Vector2(.31,.66), Vector2(2.35,.66), Vector2(2.35,.12)]),
		"walk around the heater and turn through the shower opening")
	var wash := sauna.get_node("WashInteract") as Node3D
	check(await aim(player.global_position, wash, wash.global_position), "shower hold in real eye ray")
	await use(108)
	check(not wash._at_glass and not sauna.get_node("SaunaScareSprite").visible, "day wash doesn't reveal the night scare")
	check(await _sauna_walk([Vector2(2.35,.66), Vector2(.5,.65), Vector2(.07,1.27)]), "walk back to bath exit")
	var exit := sauna.get_node("SaunaExitPortal") as Node3D
	check(await aim(player.global_position, exit, exit.global_position), "exit E from the dry area")
	await use(2)
	await get_tree().create_timer(1.35).timeout
	check(player.global_position.distance_to(outside.global_position) < .25, "bath E returns to original porch")


func _sauna_walk(points: Array) -> bool:
	var world_points := []
	for point: Vector2 in points:
		var at := sauna.to_global(Vector3(point.x, 0, point.y))
		world_points.append(Vector2(at.x, at.z))
	return await _walk(world_points)


func _capture_audit(prefix: String, night: bool, args: PackedStringArray) -> void:
	var tree := get_tree()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("CanvasLayer").hide()
	var camera := player.get_node("Camera3D") as Camera3D
	camera.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	player.global_position = Vector3(11.87,.07,-5.10)
	var figure := world.get_node("События двора/PorchFigure") as Node3D
	var a := sauna.global_position
	var scene_views := [
		["01-bedroom", Vector3(9.68,1.73,-5.62), Vector3(13.2,1.44,-6.73)],
		["02-temple", Vector3(.15,1.74,5.78), Vector3(0,2.76,-9.85)],
		["03-kitchen", Vector3(10.01,1.73,-.10), Vector3(13.03,1.12,.10)],
		["04-sauna", a+Vector3(.22,1.86,1.41), a+Vector3(-.12,1.16,-1.76)],
		["05-courtyard", Vector3(.7,1.50,24.9), Vector3(-.95,3.17,12.5)],
		["06-dining", Vector3(11.47,1.73,-.58), Vector3(13.05,1.18,1.77)],
		["07-changing", a+Vector3(.44,1.86,1.19), a+Vector3(-1.84,1.35,1.96)],
		["08-window", Vector3(12.0,1.74,-8.05), figure.global_position],
		["09-shower", a+Vector3(2.19,1.84,.51), a+Vector3(2.42,1.40,-2.03)],
	]
	for view in scene_views:
		var wanted := true
		for arg in args:
			if arg.begins_with("only="):
				wanted = arg.trim_prefix("only=").split(",").has(view[0])
				break
		if not wanted:
			continue
		camera.global_position = view[1]
		camera.look_at(view[2], Vector3.UP)
		camera.make_current()
		for i in 12:
			RenderingServer.force_draw(false)
			await tree.process_frame
		RenderingServer.force_sync()
		var img := tree.root.get_texture().get_image()
		check(img != null and img.save_png("%s-%s-%s.png" % [prefix, "night" if night else "day", view[0]]) == OK, "capture " + view[0])

