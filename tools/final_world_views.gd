extends Node
const VIEWS := [
	["facade", 2, 0, Vector3(-2.2, 1.71, 21.82), Vector3(0, 4.1, 12.0)],
	["plinth", 2, 0, Vector3(7.2, 1.44, 12.7), Vector3(4.2, .25, 6.1)],
	["nave", 2, 0, Vector3(.10, 1.70, 4.35), Vector3(0, 2.90, -10.10)],
	["altar", 2, 0, Vector3(.25, 1.93, -6.10), Vector3(0, 1.85, -10.02)],
	["vestibule", 2, 0, Vector3(-2.40, 1.70, 8.92), Vector3(0, 5.6, 8.15)],
	["chapel", 2, 0, Vector3(-6.23, 1.69, 1.48), Vector3(-8.96, 1.27, -.77)],
	["organ", 2, 0, Vector3(-1.63, 1.84, -8.57), Vector3(-2.61, 1.07, -10.80)],
	["lectern", 2, 0, Vector3(2.25, 1.78, -5.99), Vector3(1.44, .89, -8.12)],
	["organ_pipes", 2, 0, Vector3(.42, 1.85, -8.45), Vector3(2.05, 3.65, -11.45)],
	["lectern_book", 2, 0, Vector3(1.95, 1.85, -7.03), Vector3(1.42, 1.29, -8.1)],
	["porch_close", 2, 0, Vector3(12.71, 1.50, -18.2), Vector3(12.68, 1.33, -20.05)],
	["kitchen", 2, 0, Vector3(10.32, 1.70, .45), Vector3(13.19, 1.10, -.08)],
	["bedroom", 2, 0, Vector3(10.61, 1.65, -5.67), Vector3(13.62, 1.17, -5.23)],
	["office", 2, 0, Vector3(8.24, 1.66, -6.13), Vector3(6.95, 1.16, -7.87)],
	["washroom", 2, 0, Vector3(7.62, 1.62, -3.24), Vector3(8.65, 1.15, -3.99)],
	["steam", 2, 0, Vector3(.52, -58.29, -48.18), Vector3(-.65, -58.95, -51.74)],
	["shower", 2, 0, Vector3(2.07, -58.32, -48.55), Vector3(2.64, -58.62, -51.81)],
	["porch", 2, 0, Vector3(12.07, 1.55, -17.6), Vector3(12.0, 1.35, -20.2)],
	["repair", 2, 0, Vector3(17.2, 1.56, 12.1), Vector3(23.7, .75, 13.05)],
	["eastyard", 2, 0, Vector3(17.9, 1.56, 4.1), Vector3(21.3, -.05, -.3)],
	["well", 2, 0, Vector3(-4.9, 1.56, 20.7), Vector3(-12.0, .45, 17.25)],
	["forest", 2, 0, Vector3(4.45, 1.56, -23.5), Vector3(-3.1, .29, -33.2)],
	["fence", 2, 0, Vector3(-13.1, 1.56, -3.5), Vector3(-17.9, .63, -10.3)],
	["bath_night", 2, 2, Vector3(8.8, 1.56, -15.55), Vector3(13.15, 1.0, -20.0)],
	["nave_night", 2, 2, Vector3(.10, 1.70, 4.35), Vector3(0, 2.90, -10.10)],
	["shower_night", 2, 2, Vector3(2.07, -58.32, -48.55), Vector3(2.64, -58.62, -51.81)],
	["window", 1, 2, Vector3(12.0, 1.60, -8.45), Vector3(12.0, 1.65, -19.44)],
	["ladder", 3, 0, Vector3(2.05, 4.1, -13.86), Vector3(11.9, 1.5, -19.5)],
	["roof", 3, 0, Vector3(2.05, 20.06, -6.1), Vector3(13, 1, -24.3)],
	["roof_beams", 3, 0, Vector3(2.07, 19.48, -10.65), Vector3(.1, 18.2, 2.0)],
	["cleanup_branch", 1, 0, Vector3(1.56, 1.56, 23.80), Vector3(.59, .08, 22.45)],
	["cleanup_drift", 1, 0, Vector3(14.15, 1.56, -16.25), Vector3(14., .17, -18.4)],
	["mitten", 2, 0, Vector3.ZERO, Vector3.ZERO],
	["gate", 0, 1, Vector3(.1, 1.56, 33.5), Vector3(0, 4.8, 12.1)],

]
var world: Node3D
var player: CharacterBody3D
var cam: Camera3D
var wire: WebSocketPeer

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	assert(not args.is_empty())
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_tree().create_timer(360).timeout.connect(func(): get_tree().quit(7))
	if DisplayServer.get_name() == "headless":
		push_error("Final world captures require a graphical renderer")
		get_tree().quit(2)
		return
	print("FINAL_WORLD_RENDERER ", RenderingServer.get_current_rendering_method(), "/", RenderingServer.get_current_rendering_driver_name(), " ", RenderingServer.get_video_adapter_name())
	wire = await _connect_mcp()
	if not wire:
		push_error("FINAL_WORLD MCP failed")
		get_tree().quit(5)
		return
	var last := Vector2i(-1, -1)
	var vr := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vr, true)
	for view: Array in VIEWS:
		if args.size() > 1 and view[0] not in args.slice(1):
			continue
		var key := Vector2i(view[1], view[2])
		if key != last:
			await _load(key)
			last = key
		var position: Vector3 = view[3]
		var target: Vector3 = view[4]
		if view[0] == "mitten":
			target = (world.get_node("События двора/Mitten") as Node3D).global_position
			position = target + Vector3(.12, 1.02, -1.10)
		cam.global_position = position
		cam.look_at(target)
		cam.reset_physics_interpolation()
		cam.make_current()
		assert(cam.global_position.is_equal_approx(position))
		for i in 32:
			RenderingServer.force_draw(false)
			await get_tree().process_frame
		var gpu: Array[float] = []
		var cpu: Array[float] = []
		var draws: Array[int] = []
		var shadow: Array[int] = []
		var prim: Array[int] = []
		for i in 64:
			RenderingServer.force_draw(false)
			await get_tree().process_frame
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vr))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vr))
			draws.append(get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
			shadow.append(get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
			prim.append(get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
		gpu.sort()
		cpu.sort()
		draws.sort()
		shadow.sort()
		prim.sort()
		var state := await _request(wire, "runtime.get_node_state", {"node_path": str(cam.get_path())})
		assert(state.get("class") == "Camera3D")
		print("FINAL_WORLD_CAMERA ", view[0], " ", JSON.stringify(state.get("properties", {})))
		var shot := await _request(wire, "runtime.screenshot", {"image_detail": "mid"})
		var img := Image.new()
		if not shot.has("image_base64") or img.load_png_from_buffer(Marshalls.base64_to_raw(shot.image_base64)) != OK:
			push_error("FINAL_WORLD MCP screenshot failed " + str(shot.keys()))
			get_tree().quit(6)
			return
		assert(img.save_png("%s-%s.png" % [args[0], view[0]]) == OK)
		print("FINAL_WORLD_VIEW %s day=%d phase=%d viewport=%s gpu=%.2f cpu=%.2f draw=%d shadow=%d prim=%d" % [
			view[0], key.x, key.y, img.get_size(), gpu[32], cpu[32], draws[32], shadow[32], prim[32]])
	wire.close()
	get_tree().quit()

func _load(key: Vector2i) -> void:
	if is_instance_valid(world):
		world.queue_free()
		await get_tree().process_frame
	GameState.reset_game()
	GameState.day = key.x
	GameState.phase = key.y
	GameState.has_entered_church = key.x != 0
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(key.x)
	if key == Vector2i(3, 0):
		GameState.current_tasks.cook = true
		GameState.current_tasks.clean_yard = true
	world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	player = world.get_node("Игрок") as CharacterBody3D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("CanvasLayer").hide()
	cam = player.get_node("Camera3D") as Camera3D
	cam.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	await get_tree().process_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	cam.make_current()
	var psx := world.get_node("Системы/Эффекты экрана/PSXRect") as ColorRect
	assert(psx.is_visible_in_tree() and psx.material != null)
	for path: String in ["Жилое крыло/Спальня/NorthWindowGuard", "Двор/Баня/WashInteract", "Двор/Сруб/Крыльцо/Труба/Оголовок"]:
		var node := world.get_node_or_null(path)
		if node:
			var state := await _request(wire, "runtime.get_node_state", {"node_path": str(node.get_path())})
			print("FINAL_WORLD_MCP_NODE ", key, " ", path, " ", state.get("class"), " ", JSON.stringify(state.get("properties", {})))
	if key == Vector2i(0, 1):
		var intro := world.get_node("Дни/День 0/Начальная сцена")
		intro._ui_layer.hide()
		intro._camera.current = false
		cam.make_current()
	if key == Vector2i(1, 2):
		player.global_position = Vector3(12.0, -.19, -8.43)
	if key == Vector2i(3, 0):
		var beats := world.find_child("События двора", true, false)
		if beats:
			beats.begin_ladder_reveal()
			beats.update_ladder_reveal(2.2)
	if key == Vector2i(3, 2):
		world.get_node("Дни/День 3/Ночь/Финал/ApproachLights").show()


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
		RenderingServer.force_draw(false)
		wire.poll()
		if wire.get_available_packet_count() > 0:
			var res: Variant = JSON.parse_string(wire.get_packet().get_string_from_utf8())
			if res is Dictionary:
				return res
		if wire.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	return {}
