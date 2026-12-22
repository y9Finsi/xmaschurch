extends Node
## Run headlessly to test real E and phase transitions, or pass -- /tmp/rooms-run to capture the PSX viewport.

var world: Node3D
var player: Node3D
var sauna: Node3D
var fail := 0

func _ready() -> void:
	var tree := get_tree()
	tree.create_timer(75).timeout.connect(func(): tree.quit(2))
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState._load_tasks_for_day(2)
	world = preload("res://main.tscn").instantiate()
	add_child(world)
	player = world.get_node("Игрок")
	sauna = world.get_node("Двор/Баня")
	await tree.create_timer(.35).timeout
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		await captures(args[0])
	await runtime_snapshot()
	check_window_masks()
	await test_ordinary_visit()
	for accept in [false, true]:
		await test_night_visit(accept)
	print("ROOMS_RESULT fails=", fail)
	tree.quit(mini(fail, 1))

func check(ok: bool, what: String) -> void:
	print("ROOMS ", "ok " if ok else "FAIL ", what)
	if not ok:
		fail += 1

func aim(feet: Vector3, target: Node3D, point: Vector3) -> bool:
	player.global_position = feet
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	var h := player.get_node("Head") as Node3D
	var d := point - h.global_position
	player.rotation.y = atan2(-d.x, -d.z)
	h.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	player.raycast.force_raycast_update()
	return player.raycast.get_collider() == target

func use(frames: int) -> void:
	await get_tree().process_frame
	Input.action_press("interact")
	for i in frames:
		await get_tree().physics_frame
	Input.action_release("interact")
	await get_tree().physics_frame
	await get_tree().physics_frame

func check_window_masks() -> void:
	var p := Vector3(12.0, 1.60, -8.73)
	var out := Vector3(12.0, 1.60, -9.21)
	var space := world.get_world_3d().direct_space_state
	var bod := PhysicsRayQueryParameters3D.create(p, out, 4)
	var view := PhysicsRayQueryParameters3D.create(p, out, 1)
	var result := space.intersect_ray(bod)
	check(not result.is_empty() and str(result.collider.name) == "NorthWindowGuard", "bedroom window blocks physical travel")
	check(space.intersect_ray(view).is_empty(), "bedroom window doesn't interrupt the night silhouette sightline")


func test_ordinary_visit() -> void:
	var entry := world.get_node("Двор/Сруб/Крыльцо/Вход в баню") as Node3D
	var porch := world.get_node("Двор/Сруб/Выход из бани") as Node3D
	check(await aim(porch.global_position + Vector3(0, .07, 0), entry, entry.global_position + Vector3(.22,.25,0)), "day exterior E ray")
	await use(2)
	await get_tree().create_timer(1.35).timeout
	check(player.global_position.y < -59, "day E travels from exterior to the original anteroom")
	var undress := sauna.get_node("UndressInteract") as Node3D
	check(await aim(sauna.to_global(Vector3(-.78,.175,1.31)), undress, undress.global_position), "day undress E ray")
	await use(2)
	check(undress._used, "day E undresses")
	await use(2)
	check(not undress._used, "day second E dresses")
	var steam := sauna.get_node("SteamInteract") as Node3D
	# Aim at the upper stone face from the aisle; the lower ray meets the stool.
	check(await aim(sauna.to_global(Vector3(.1,.175,.51)), steam, steam.global_position + Vector3.UP * .15), "day stove E ray")
	await use(2)
	var relax := sauna.get_node("RelaxInteract") as Node3D
	check(await aim(sauna.to_global(Vector3(-1.28,.175,.01)), relax, relax.global_position), "day bench hold E ray")
	await use(108)
	var wash := sauna.get_node("WashInteract") as Node3D
	check(await aim(sauna.to_global(Vector3(2.34,.175,.24)), wash, wash.global_position), "day shower hold E ray")
	await use(108)
	check(not wash._at_glass and not sauna.get_node("SaunaScareSprite").visible, "ordinary bath doesn't spawn the night scare")
	var exit := sauna.get_node("SaunaExitPortal") as Node3D
	check(await aim(sauna.to_global(Vector3(.05,.175,1.22)), exit, exit.global_position), "day exit E ray")
	await use(2)
	await get_tree().create_timer(1.35).timeout
	check(player.global_position.distance_to(porch.global_position) < .25, "day E returns to exterior")

func test_night_visit(accept: bool) -> void:
	GameState.day = 2
	GameState.phase = GameState.Phase.NIGHT
	GameState.washed_night_two = false
	GameState._load_tasks_for_day(2)
	GameState.state_changed.emit()
	var wash := sauna.get_node("WashInteract") as Node3D
	check(await aim(sauna.to_global(Vector3(2.34,.175,.24)), wash, wash.global_position), "night shower hold E ray")
	await use(22)
	check(not wash._at_glass and not wash._water, "early release cancels shower")
	await use(108)
	check(wash._at_glass and sauna.get_node("SaunaScareSprite").visible, "night hold E reveals the scare")
	await use(2)
	check(is_instance_valid(wash._choice_ui), "night E opens shower choice")
	wash._choose(accept)
	check(GameState.washed_night_two and player.can_process(), "night choice applies and returns player control: " + str(accept))

func captures(prefix: String) -> void:
	var tree := get_tree()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("CanvasLayer").hide()
	var camera := player.get_node("Camera3D") as Camera3D
	camera.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	await tree.process_frame
	camera.make_current()
	var stat := world.get_node("Системы/Эффекты экрана/PSXRect") as ColorRect
	check(stat.is_visible_in_tree() and stat.material != null, "PSX post is live")
	var origin := sauna.global_position
	var v := [
		["steam-day",origin + Vector3(.52,1.71,1.82),origin + Vector3(-.65,1.05,-1.74)],
		["shower-day",origin + Vector3(2.07,1.68,1.45),origin + Vector3(2.64,1.38,-1.81)],
		["bedroom-day",Vector3(10.61,1.65,-5.67),Vector3(13.62,1.17,-5.23)],
		["kitchen-day",Vector3(10.32,1.7,.45),Vector3(13.19,1.10,-.08)],
		["office-day",Vector3(8.24,1.66,-6.13),Vector3(6.95,1.16,-7.87)],
		["washroom-day",Vector3(7.62,1.62,-3.24),Vector3(8.65,1.15,-3.99)],
		["shower-night",origin + Vector3(2.19,1.68,.51),origin + Vector3(2.42,1.40,-2.03)],
		["porch-night",Vector3(12.07,1.55,-17.6),Vector3(12.0,1.35,-20.2)]
	]
	for view in v:
		if String(view[0]).ends_with("night"):
			GameState.phase = GameState.Phase.NIGHT
			GameState.state_changed.emit()
			sauna.get_node("SaunaScareSprite").visible = true
		camera.global_position = view[1]
		camera.look_at(view[2], Vector3.UP)
		camera.make_current()
		for i in 12:
			await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		check(image != null and image.save_png("%s-%s.png" % [prefix, view[0]]) == OK, "render " + view[0])
	sauna.get_node("SaunaScareSprite").visible = false
	GameState.phase = GameState.Phase.DAY
	GameState.state_changed.emit()
	player.get_node("CanvasLayer").show()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	camera.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_INHERIT

func runtime_snapshot() -> void:
	# Same authenticated read-only runtime MCP used by world_rework_views, no secrets printed.
	var server := get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		print("ROOMS_MCP runtime absent")
		return
	var wire := WebSocketPeer.new()
	if wire.connect_to_url("ws://127.0.0.1:%d" % server._transport.get_bound_port()) != OK:
		print("ROOMS_MCP runtime connect failed")
		return
	for i in 120:
		wire.poll()
		if wire.get_ready_state() == WebSocketPeer.STATE_OPEN:
			break
		await get_tree().process_frame
	if wire.get_ready_state() != WebSocketPeer.STATE_OPEN:
		print("ROOMS_MCP runtime transport not open")
		return
	wire.send_text(JSON.stringify({"auth": server._transport.get_token()}))
	var auth := await receive(wire)
	if not auth.get("authed", false):
		print("ROOMS_MCP runtime auth unavailable")
		return
	for n in ["WashInteract", "Interior/ShowerRiser", "Interior/SteamBench", "SaunaExitPortal"]:
		wire.send_text(JSON.stringify({"jsonrpc":"2.0","id":1,"method":"runtime.get_node_state","params":{"node_path":str(sauna.get_node(n).get_path())}}))
		var reply := await receive(wire)
		var result: Dictionary = reply.get("result", {})
		print("ROOMS_MCP ", n, " class=", result.get("class", "missing"), " position=", result.get("properties", {}).get("position", "missing"))
	wire.close()

func receive(wire: WebSocketPeer) -> Dictionary:
	for i in 150:
		wire.poll()
		if wire.get_available_packet_count() > 0:
			var out: Variant = JSON.parse_string(wire.get_packet().get_string_from_utf8())
			return out if out is Dictionary else {}
		await get_tree().process_frame
	return {}
