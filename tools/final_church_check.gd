extends Node
## Render representative player-height views with the real game's PSX filter, or run local church regressions headlessly.

const VIEWS := [
	["nave", Vector3(0.10, 1.70, 4.35), Vector3(0.0, 2.9, -10.1)],
	["altar", Vector3(0.25, 1.93, -6.10), Vector3(0.0, 1.85, -10.02)],
	["statue", Vector3(1.38, 2.06, -7.92), Vector3(0.0, 1.78, -10.05)],
	["vestibule", Vector3(-0.38, 1.68, 4.94), Vector3(-0.38, 2.37, 12.0)],
	["vestibule_up", Vector3(-2.40, 1.70, 8.92), Vector3(0, 5.6, 8.15)],
	["chapel", Vector3(-6.23, 1.69, 1.48), Vector3(-8.96, 1.27, -0.77)],
	["facade", Vector3(-2.2, 1.71, 21.82), Vector3(0, 4.1, 12.0)],
	["apse_joins", Vector3(3.70, 1.80, -6.4), Vector3(-3.5, 9.8, -12.0)],
	["wing_join", Vector3(1.7, 1.73, 3.40), Vector3(6.0, 3.2, -1.0)],
]
var world: Node3D
var failures := PackedStringArray()
var _wire: WebSocketPeer


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var render := not args.is_empty() and args[0] != "check" and args[0] != "probe"
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.NIGHT if args.has("night") else GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	world = preload("res://main.tscn").instantiate()
	add_child(world)
	var player := world.get_node("Игрок") as CharacterBody3D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	if args.has("mcp"):
		_wire = await _connect_mcp()
		if _wire == null:
			push_error("Godot runtime MCP unavailable; not falling back for an MCP check")
			get_tree().quit(3)
			return
		await _mcp_church_measurements()
	if render:
		await _render(player, args)
	elif args.has("probe"):
		await _probe()
	else:
		await _check(player)


func _render(player: Node3D, args: PackedStringArray) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	player.get_node("CanvasLayer").hide()
	var camera := player.get_node("Camera3D") as Camera3D
	camera.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await get_tree().process_frame
	var psx := world.get_node("Системы/Эффекты экрана/PSXRect") as ColorRect
	assert(psx.visible and psx.material != null)
	for i in 22:
		await RenderingServer.frame_post_draw
	for view in VIEWS:
		if args.size() > 1 and args[1] != "all" and args[1] != "night" and args[1] != view[0]:
			continue
		camera.global_position = view[1]
		camera.look_at(view[2], Vector3.UP)
		camera.reset_physics_interpolation()
		camera.make_current()
		for i in 13:
			await RenderingServer.frame_post_draw
		var img: Image
		if _wire:
			var reply := await _mcp_request("runtime.screenshot", {"image_detail": "mid"})
			img = Image.new()
			if not reply.has("image_base64") or img.load_png_from_buffer(Marshalls.base64_to_raw(reply.image_base64)) != OK:
				push_error("Empty MCP screenshot at " + str(view[0]))
				get_tree().quit(3)
				return
		else:
			img = get_viewport().get_texture().get_image()
		var err := img.save_png("%s-%s.png" % [args[0], view[0]])
		if err != OK:
			push_error("Screenshot could not be written: " + str(err))
			get_tree().quit(2)
			return
		print("CHURCH_VIEW ", view[0], " ", img.get_size(), " phase=", GameState.phase, " MCP=", _wire != null)
	get_tree().quit()


func _probe() -> void:
	await get_tree().create_timer(0.25).timeout
	var tower := world.get_node("%Здание/Structure/EntranceTower")
	for n in tower.get_children():
		if n is MeshInstance3D:
			print("MESH_BOUNDS ", n.name, " ", n.transform * n.get_aabb())
	var nave := world.get_node("%Здание/Structure/NaveAndApse")
	for n in nave.get_children():
		if n is MeshInstance3D and ("Roof_" in n.name or "Vault_" in n.name or "Apse" in n.name or "DoorWing" in n.name):
			print("MESH_BOUNDS ", n.name, " ", n.transform * n.get_aabb())
	var count := 0
	for x: float in [-5.72,-4.5,-3.08,-3.0,-2.93,0.0,2.93,3.0,3.08,4.5,5.72]:
		for z: float in [6.18,6.5,7.25,9.0,10.67,11.73]:
			var h := ray(Vector3(x,4.3,z),Vector3(x,6.35,z))
			if h.is_empty():
				print("CEILING_MISS ", Vector2(x,z))
				count += 1
	print("CEILING_MISSES ", count)
	get_tree().quit()


func _check(player: CharacterBody3D) -> void:
	await get_tree().create_timer(0.25).timeout
	var building := world.get_node("%Здание")
	var tower := building.get_node("Structure/EntranceTower")
	for n in tower.find_children("*", "", true, false):
		check(not (str(n.name).contains("Choir") or str(n.name).contains("StairGuard") or str(n.name).contains("Handrail")), "Obsolete gallery component: " + str(n.name))
	check(not world.get_node("Художественный проход").has_node("Choir furniture"), "Gallery furniture surviving")
	# Sample the clear span (not through pier/door/window stone).
	for x: float in [-5.15, -4.5, -3.08, -3.0, -2.93, 0.0, 2.93, 3.0, 3.08, 4.5, 5.15]:
		for z: float in [6.76, 7.25, 8.1, 9.0, 10.03, 10.67, 11.23]:
			var floor_at := ray(Vector3(x, 4.35, z), Vector3(x, -0.11, z))
			check(not floor_at.is_empty() and floor_at["position"].y < 0.04, "Raised floor or opening at " + str(Vector2(x,z)))
			var ceiling := ray(Vector3(x, 4.35, z), Vector3(x, 6.35, z))
			check(not ceiling.is_empty() and absf(5.90 - ceiling["position"].y) < .03, "Hole at narthex ceiling " + str(Vector2(x,z)))
	for side: float in [-1.0, 1.0]:
		for y: float in [6.75, 10.55, 12.71, 16.47]:
			for z: float in [8.66, 8.92, 8.997, 9.003, 9.12, 11.68]:
				check(not ray(Vector3(side * 2.1, y, z), Vector3(side * 3.55, y, z)).is_empty(), "Tower module seam " + str(Vector3(side, y, z)))
	for x: float in [-2.8, -1.45, 0.0, 1.46, 2.8]:
		for y: float in [6.24, 7.25, 8.50, 9.85, 11.82]:
			var back_wall := ray(Vector3(x, y, 5.2), Vector3(x, y, 6.7))
			check(not back_wall.is_empty(), "Unsealed upper nave at " + str(Vector2(x,y)))
	for x: float in [-9.62, -8.0, -6.38]:
		for z: float in [-2.57, 0.10, 2.57]:
			var cap := ray(Vector3(x, 4.6, z), Vector3(x, 6.5, z))
			check(not cap.is_empty() and absf(cap["position"].y - 5.91) < .04, "Chapel wall/ceiling joint at " + str(Vector2(x,z)))
	for y: float in [0.065, 2.15, 4.63, 5.86]:
		var west_chapel := ray(Vector3(-9.4, y, .1), Vector3(-10.3, y, .1))
		check(not west_chapel.is_empty(), "Chapel west window junction at Y=" + str(y))
	for x: float in [-3.35, -1.36, 0.0, 1.37, 3.36]:
		for y: float in [.26, 5.93, 6.06, 11.93, 12.08]:
			check(not ray(Vector3(x, y, -11.32), Vector3(x, y, -12.38)).is_empty(), "Apse shell joint at " + str(Vector2(x,y)))
	var penitent := load("res://data/confessions/day1_06_silent.tres") as ConfessionData
	var end := world.get_node("Исповедь/Мокрый след/End") as Node3D
	var lectern := world.get_node("Храм/Мебель/Аналой")
	var route_start: Vector3 = lectern._point(penitent.stop_point)
	check(lectern._point(penitent.exit_point).is_equal_approx(end.global_position), "Wet-trail anchor does not match confession endpoint")
	check(route_start.y < .04 and end.global_position.y < .04 and end.global_position.z > 10.0, "Penitent does not disappear on first floor by front door")
	check(ray(route_start + Vector3.UP * .35, end.global_position + Vector3.UP * .35).is_empty(), "Penitent crosses geometry in the aisle")
	var art := world.get_node("Художественный проход")
	var angel := art.get_node_or_null("Sanctuary/Sanctuary angel with cross") as Node3D
	check(angel != null, "No licensed sanctuary sculpture")
	if angel:
		var p := angel.global_position
		var hit := ray(p + Vector3.UP * .05, p - Vector3.UP * .20)
		check(not hit.is_empty() and absf(hit["position"].y - p.y) < .032, "Statue base floats or penetrates the altar")
	var roof := world.get_node_or_null("Двор/Леса")
	check(roof != null and building.find_child("CrossRepairInteract") != null, "Roof route or repair receiver missing")
	player.global_position = Vector3(-4.48, .045, 10.72)
	player.rotation.y = 0.0
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_press("move_forward")
	for i in 120:
		await get_tree().physics_frame
		if player.global_position.z < 7.25:
			break
	Input.action_release("move_forward")
	print("CHURCH_WALK position=", player.global_position)
	check(player.global_position.z < 7.5 and absf(player.global_position.y) < .04, "Former stair lane is not walkable at grade")
	print("FINAL_CHURCH_RESULT fails=", failures.size(), " | floor / sealed ceiling / tower module seams / upper nave / chapel / apse / confession / altar / former stair lane / roof receiver")
	for fail_text in failures:
		push_error(fail_text)
	get_tree().quit(0 if failures.is_empty() else 1)


func ray(from: Vector3, to: Vector3) -> Dictionary:
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func check(ok: bool, context: String) -> void:
	if not ok:
		failures.append(context)



func _mcp_church_measurements() -> void:
	for node: Node3D in [
			world.get_node("Исповедь/Точки движения/Vestibule"),
			world.get_node("%Здание/Structure/EntranceTower/NarthexCeiling"),
			world.get_node("Художественный проход/Sanctuary/Sanctuary angel with cross")]:
		var state := await _mcp_request("runtime.get_node_state", {"node_path": str(node.get_path())})
		print("MCP_CHURCH ", node.name, " class=", state.get("class", "missing"),
				" position=", state.get("properties", {}).get("position", {}),
				" size=", state.get("properties", {}).get("size", {}),
				" collision=", state.get("properties", {}).get("use_collision", ""))


func _connect_mcp() -> WebSocketPeer:
	# Read the in-process identity only. Keep authentication local to this
	# test run, and never print nor persist its token.
	var server := get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		return null
	var wire := WebSocketPeer.new()
	wire.inbound_buffer_size = 4 * 1024 * 1024
	if wire.connect_to_url("ws://127.0.0.1:%d" % server._transport.get_bound_port()) != OK:
		return null
	for i in 90:
		wire.poll()
		if wire.get_ready_state() == WebSocketPeer.STATE_OPEN:
			wire.send_text(JSON.stringify({"auth": server._transport.get_token()}))
			var response := await _mcp_receive(wire)
			return wire if response.get("authed", false) else null
		if wire.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	return null


func _mcp_request(method: String, params: Dictionary) -> Dictionary:
	_wire.send_text(JSON.stringify({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}))
	return (await _mcp_receive(_wire)).get("result", {})


func _mcp_receive(wire: WebSocketPeer) -> Dictionary:
	for i in 180:
		wire.poll()
		if wire.get_available_packet_count() > 0:
			var reply: Variant = JSON.parse_string(wire.get_packet().get_string_from_utf8())
			if reply is Dictionary:
				return reply
		if wire.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	return {}
