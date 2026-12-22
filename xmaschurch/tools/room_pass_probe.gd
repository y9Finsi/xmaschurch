extends "res://tools/final_rooms_check.gd"
## Captures the native PSX viewport; QA uses the gameplay scene/input, not a duplicate room.
func _ready() -> void:
	var tree := get_tree()
	tree.create_timer(65.0).timeout.connect(func(): tree.quit(2))
	var args := OS.get_cmdline_user_args()
	var captures_only := not args.is_empty()
	if captures_only:
		for i in 2:
			await _make_world(GameState.Phase.DAY if i == 0 else GameState.Phase.NIGHT)
			await _capture_rooms(args[0], i == 1)
			remove_child(world)
			world.queue_free()
			await tree.process_frame
	else:
		await _make_world(GameState.Phase.DAY)
		await _runtime_room_nodes()
		await _check_interactions()
		await _figure_and_sleep()
	if is_instance_valid(world):
		world.queue_free()
		await tree.process_frame
	print("ROOM_PASS fails=", fail)
	tree.quit(mini(fail, 1))

func _make_world(phase: int) -> void:
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = phase
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState._load_tasks_for_day(1)
	world = preload("res://main.tscn").instantiate()
	add_child(world)
	player = world.get_node("Игрок")
	sauna = world.get_node("Двор/Баня")
	await get_tree().create_timer(.35).timeout

func _capture_rooms(prefix: String, night: bool) -> void:
	var tree := get_tree()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("CanvasLayer").hide()
	# Live porch figure needs the actual bedroom trigger, with player alongside the bed.
	player.global_position = Vector3(11.87, .07, -5.10)
	var camera := player.get_node("Camera3D") as Camera3D
	camera.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var suffix := "-night" if night else "-day"
	var figure := world.get_node("События двора/PorchFigure") as Sprite3D
	var views := [
		["bedroom",Vector3(9.52,1.64,-5.66),Vector3(13.0,1.47,-6.64)],
		["bedside",Vector3(11.63,1.62,-6.67),Vector3(13.85,1.11,-4.73)],
		["kitchen",Vector3(9.53,1.64,-.16),Vector3(12.50,1.28,-1.04)],
		["dining",Vector3(11.63,1.63,-.68),Vector3(13.07,1.28,1.61)],
		["window", Vector3(12.0,1.67,-7.98), figure.global_position]
	]
	for view in views:
		camera.global_position = view[1]
		camera.look_at(view[2], Vector3.UP)
		camera.make_current()
		for i in 12:
			await RenderingServer.frame_post_draw
		var img := tree.root.get_texture().get_image()
		check(img != null and img.save_png("%s-%s%s.png" % [prefix, view[0], suffix]) == OK, "render " + view[0] + suffix)
	check(night == figure.visible, "porch figure visible only at night")

func _check_interactions() -> void:
	check_window_masks()
	var tree := get_tree()
	var doors := world.get_node("%Здание/Structure/Doors")
	var bed_door = world.get_node("Жилое крыло/Вход в спальню/Дверь")
	doors.get_node("KitchenDoor").set_open_immediate(true)
	bed_door.set_open_immediate(true)
	player.global_position = Vector3(7.50, .03, 0.0)
	await tree.create_timer(.15).timeout
	check(await _walk([Vector2(10.4, .0), Vector2(12.35, -.89)]), "day kitchen human-width approach")
	var station := world.get_node("Жилое крыло/Кухня/Стол с тостером")
	var bread := station.get_node("BreadPoint/ToastItem") as Node3D
	var toaster = station.get_node("Toaster")
	var can = station.get_node("DrinkCan")
	var water := station.get_node("Стакан воды") as Node3D
	var approach := player.global_position
	check(await aim(approach, water, water.global_position), "water in real E ray")
	var water_home := water.global_position
	await use(2)
	check(player.held_item == water, "kitchen E picks up water independently of the lectern queue")
	player.drop_held_item()
	await tree.physics_frame
	check(water.get_parent() == station and water.global_position.is_equal_approx(water_home), "kitchen water returns to its original surface")
	var queued_water = preload("res://scenes/props/altar/water_glass.tscn").instantiate()
	world.get_node("%Аналой").add_child(queued_water)
	check(queued_water.requires_active_water_request and queued_water.get_prompt().is_empty(), "lectern water still requires an active request")
	queued_water.queue_free()
	check(await aim(approach, bread, bread.global_position), "day bread in real interaction ray")
	await use(2)
	check(player.held_item == bread, "day E picks up bread")
	var hot: Vector3 = toaster.global_position + Vector3.UP * .13
	check(await aim(approach, toaster, hot), "day toaster in real interaction ray")
	await use(2)
	check(toaster.state == toaster.State.TOASTING, "day E starts toaster")
	while toaster.progress < .64 and toaster.state == toaster.State.TOASTING:
		await tree.process_frame
	await use(2)
	check(toaster.state == toaster.State.READY, "day timed E stops at golden toast")
	await use(2)
	check(is_instance_valid(player.held_item) and player.held_item.item_id == "toasted_toast", "day E retrieves golden toast")
	check(await aim(approach, can, can.global_position + Vector3.UP * .11), "day can in real interaction ray")
	await use(2)
	check(GameState.current_tasks.get("cook", false), "day E eats and completes cooking")
	check(await _walk([Vector2(10.4,0),Vector2(7.5,0),Vector2(7.5,-5.58),Vector2(12.38,-5.58),Vector2(12.42,-4.72)]), "day kitchen return and bedroom approach")
	var bed := world.get_node("Жилое крыло/Спальня/Кровать") as Node3D
	check(await aim(player.global_position, bed, bed.global_position + Vector3.UP * .09), "day bed still in real ray")
	await use(2)
	check(not bed.can_sleep() and not player.is_fading, "day E never skips the phase")
	check(await _walk([Vector2(12.42,-5.8),Vector2(12.0,-8.24),Vector2(13.04,-7.93)]), "day bedroom window and wardrobe approach")
	var closet = world.get_node("Жилое крыло/Спальня/Шкаф")
	check(await aim(player.global_position, closet, closet.global_position), "wardrobe in real E ray")
	await use(2)
	check(closet._inside and not player.can_move, "E enters wardrobe and locks walking")
	await tree.create_timer(.38).timeout
	var e := InputEventAction.new()
	e.action = &"interact"
	e.pressed = true
	Input.parse_input_event(e)
	await tree.process_frame
	e = InputEventAction.new()
	e.action = &"interact"
	e.pressed = false
	Input.parse_input_event(e)
	await tree.physics_frame
	check(not closet._inside and player.can_move, "E exits wardrobe and restores walking")
	check(await _walk([Vector2(12.08,-8.25),Vector2(12.0,-7.28),Vector2(12.22,-5.6),Vector2(7.52,-5.6)]), "day clear route out of the bedroom")

func _figure_and_sleep() -> void:
	var tree := get_tree()
	GameState.set_phase(GameState.Phase.NIGHT)
	var door = world.get_node("%Здание/Structure/Doors/MainDoor")
	door.set_open_immediate(false)
	world.get_node("%Аналой").work_light_pending = false
	var beats := world.get_node("События двора")
	var figure := beats.get_node("PorchFigure") as Node3D
	var wake := world.get_node("Точки/Пробуждение") as Marker3D
	check(await _walk([Vector2(11.87,-5.58),Vector2(11.87,-5.11)]), "night starts at accessible bedside")
	var ray := PhysicsRayQueryParameters3D.create(wake.global_position + Vector3.UP * 1.64,figure.global_position,1,[player.get_rid()])
	check(world.get_world_3d().direct_space_state.intersect_ray(ray).is_empty(), "bedside wake-to-figure ray remains clear")
	check(await _walk([Vector2(12.1,-5.8),Vector2(12.0,-8.22)]), "night walking to the north window remains possible")
	var head := player.get_node("Head") as Node3D
	head.look_at(figure.global_position, Vector3.UP)
	await tree.create_timer(.21).timeout
	check(figure.visible and beats._window_seen, "night sightline triggers live bath silhouette")
	player.rotation.y = 0.0
	head.rotation = Vector3.ZERO
	Input.action_press("move_forward")
	Input.action_press("ui_accept")
	await tree.process_frame
	await tree.physics_frame
	Input.action_release("ui_accept")
	for i in 38:
		await tree.physics_frame
	Input.action_release("move_forward")
	check(player.global_position.z > -8.98, "real movement and jump cannot pass through the closed bedroom pane")
	check(await _walk([Vector2(12.12,-7.87),Vector2(12.11,-5.81),Vector2(12.41,-4.69)]), "night return from north pane to bed")
	var bed = world.get_node("Жилое крыло/Спальня/Кровать")
	check(await aim(player.global_position, bed, bed.global_position + Vector3.UP * .1), "night bed in real E ray")
	check(bed.can_sleep(), bed.get_prompt())
	if not bed.can_sleep() or fail > 0:
		return
	var expected: String = bed.DREAM_SCENES[1]
	tree.current_scene = null  # Keep the test runner, not the gameplay scene, alive across the dream change.
	await use(2)
	if tree.current_scene == null:
		await tree.scene_changed
	check(tree.current_scene.scene_file_path == expected, "night E enters the original dream")

func _walk(points: Array) -> bool:
	var tree := get_tree()
	Input.action_press("move_forward")
	for point: Vector2 in points:
		var frames := 240
		while frames > 0:
			var offset := point - Vector2(player.global_position.x, player.global_position.z)
			if offset.length() < .08:
				break
			player.rotation.y = atan2(-offset.x, -offset.y)
			await tree.physics_frame
			frames -= 1
		if frames <= 0:
			print("ROOM_PASS stuck ", player.global_position, " towards ", point)
			Input.action_release("move_forward")
			return false
	Input.action_release("move_forward")
	return true

func _runtime_room_nodes() -> void:
	var server := get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		print("ROOM_PASS_MCP runtime absent")
		return
	var wire := WebSocketPeer.new()
	if wire.connect_to_url("ws://127.0.0.1:%d" % server._transport.get_bound_port()) != OK:
		check(false, "Runtime MCP connects locally")
		return
	for i in 120:
		wire.poll()
		if wire.get_ready_state() == WebSocketPeer.STATE_OPEN:
			break
		await get_tree().process_frame
	if wire.get_ready_state() != WebSocketPeer.STATE_OPEN:
		check(false, "Runtime MCP transport opens")
		return
	wire.send_text(JSON.stringify({"auth": server._transport.get_token()}))
	var auth := await receive(wire)
	if not auth.get("authed", false):
		check(false, "Runtime MCP authenticates")
		return
	for n: String in ["Спальня/Кровать", "Спальня/NorthWindowGuard", "Спальня/Обстановка/DrawnDrapery", "Кухня/Стол с тостером/Toaster", "Кухня/Рабочая зона/EnamelDoor"]:
		var target := world.get_node("Жилое крыло/" + n)
		wire.send_text(JSON.stringify({"jsonrpc":"2.0","id":1,"method":"runtime.get_node_state","params":{"node_path":str(target.get_path())}}))
		var reply := await receive(wire)
		var result: Dictionary = reply.get("result", {})
		check(not result.get("class", "").is_empty(), "Runtime MCP read " + n)
	wire.close()
