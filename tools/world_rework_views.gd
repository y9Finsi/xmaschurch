extends Node
## Visual comparison and render telemetry from the same three camera poses.
## Usage: world_rework_views.tscn -- <output prefix> [world-before]

const VIEWS := [
	["square", Vector3(0.7, 1.48, 24.9), Vector3(-1.45, 3.52, 12.5)],
	["nave", Vector3(0.15, 1.76, 5.78), Vector3(0.0, 3.52, -10.85)],
	["roof", Vector3(2.05, 20.06, -6.1), Vector3(13.0, 1.8, -20.3)],
]


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		get_tree().quit(2)
		return
	get_tree().create_timer(45.0).timeout.connect(func():
		push_error("WORLD_VIEW timeout (game window may be obscured)")
		get_tree().quit(4)
	)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var night := args.has("night-pose")
	var only := ""
	for arg in args:
		if arg.begins_with("only="):
			only = arg.trim_prefix("only=")
	GameState.day = 3 if night else 2
	GameState.phase = GameState.Phase.NIGHT if night else GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	var world := preload("res://main.tscn").instantiate()
	add_child(world)
	var player := world.get_node("Игрок")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("CanvasLayer").hide()
	var camera := player.get_node("Camera3D") as Camera3D
	camera.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	await get_tree().process_frame
	camera.make_current()
	var stat := world.get_node("Системы/Эффекты экрана/PSXRect") as ColorRect
	assert(stat.visible and stat.material != null)
	var mcp := await _connect_mcp()
	if mcp:
		var arena := world.get_node("Дни/День 3/Ночь/Финал/FrontYard") as Area3D
		var state := await _request(mcp, "runtime.get_node_state", {"node_path": str(arena.get_path())})
		var bounds := arena.get_node("Bounds") as CollisionShape3D
		print("MCP_ARENA ", state.get("class", ""), " center=", state.get("properties", {}).get("position", ""), " size=", bounds.shape.size)
	if night:
		world.get_node("Дни/День 3/Ночь/Финал/ApproachLights").show()
	for view in VIEWS:
		if (night and view[0] != "square") or (args.has("narrow") and view[0] != "nave") or (not only.is_empty() and view[0] != only):
			continue
		camera.global_position = view[1]
		camera.look_at(view[2], Vector3.UP)
		camera.reset_physics_interpolation()
		camera.make_current()
		await get_tree().process_frame
		assert(get_viewport().get_camera_3d() == camera and camera.global_position.is_equal_approx(view[1]))
		for i in 9:
			await RenderingServer.frame_post_draw
		var durations: Array[float] = []
		var last := Time.get_ticks_usec()
		for i in 22:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			durations.append((now - last) / 1000.0)
			last = now
		durations.sort()
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var primitives := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("WORLD_VIEW %s %s p50_ms=%.2f p90_ms=%.2f calls=%d prim=%d" % [
			args[0], view[0], durations[11], durations[19], calls, primitives])
		await get_tree().process_frame
		var img: Image
		if mcp and view[0] == "square" and not args.has("world-before"):
			var shot := await _request(mcp, "runtime.screenshot", {"image_detail": "mid"})
			img = Image.new()
			if not shot.has("image_base64") or img.load_png_from_buffer(Marshalls.base64_to_raw(shot.image_base64)) != OK:
				img = null
			else:
				print("MCP_VIEW square ", img.get_size())
		if img == null:
			img = get_viewport().get_texture().get_image()
		if img.save_png("%s-%s.png" % [args[0], view[0]]) != OK:
			get_tree().quit(3)
			return
	if mcp:
		mcp.close()
	get_tree().quit()


func _connect_mcp() -> WebSocketPeer:
	# Authenticate only to this test run's own local runtime; no token is logged.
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
			var response := await _receive(wire)
			return wire if response.get("authed", false) else null
		if wire.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	return null


func _request(wire: WebSocketPeer, method: String, params: Dictionary) -> Dictionary:
	wire.send_text(JSON.stringify({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}))
	return (await _receive(wire)).get("result", {})


func _receive(wire: WebSocketPeer) -> Dictionary:
	for i in 150:
		wire.poll()
		if wire.get_available_packet_count() > 0:
			var res: Variant = JSON.parse_string(wire.get_packet().get_string_from_utf8())
			if res is Dictionary:
				return res
		if wire.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	return {}
