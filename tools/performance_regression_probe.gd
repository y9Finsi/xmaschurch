extends Node
## Deterministic scene and frame-time probe (Godot native rendering, no fixed timestep).
const WARMUP := 45
const SAMPLES := 100
const MAIN := "res://main.tscn"
const SNOW := "res://scenes/dreams/dream_3.tscn"
var world: Node3D
var player: CharacterBody3D
var cam: Camera3D
var wire: WebSocketPeer
var baseline: Vector4
var rid: RID
var out: FileAccess

func _ready() -> void:
	var user := OS.get_cmdline_user_args()
	if DisplayServer.get_name() == "headless" or user.is_empty():
		get_tree().quit(2)
		return
	out = FileAccess.open(user[0], FileAccess.WRITE)
	if not out:
		get_tree().quit(3)
		return
	Engine.max_fps = 0
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	get_tree().create_timer(160.0).timeout.connect(func():get_tree().quit(4))
	for i in 10:
		await get_tree().process_frame
		RenderingServer.force_draw()
	wire = await _connect()
	print("PERF_MACHINE ", JSON.stringify({"model":OS.get_model_name(),"cpu":OS.get_processor_name(),"rendering":RenderingServer.get_current_rendering_method(),"api":RenderingServer.get_current_rendering_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"resolution":str(DisplayServer.window_get_size()),"viewport":str(get_viewport().get_visible_rect().size),"vsync":DisplayServer.window_get_vsync_mode(),"warmup":WARMUP,"samples":SAMPLES,"mcp":wire != null}))
	
	await _world(1, GameState.Phase.DAY)
	await _measure("yard_day", Vector3(0,.04,20.0), Vector3(0,2.3,6.0))
	await _measure("cemetery_day", Vector3(-15.07,-.24,-12.15), Vector3(-18,1.0,-8))
	await _measure("forest_day", Vector3(-19,.04,-13), Vector3(-40,3,-21))
	await _measure("bath_day", Vector3(14,.03,-15.6), Vector3(11.8,1.75,-20.0))
	if not await world.ensure_sauna_ready():
		push_error("PERF: could not mount the current world's streamed sauna")
		get_tree().quit(4)
		return
	var steam := world.get_node(^"Двор/Баня/SteamInteract") as Node3D
	await _measure("sauna_interior", steam.global_position + Vector3(.4,.3,1.45), steam.global_position + Vector3(0,.8,0))
	await _world(2, GameState.Phase.NIGHT)
	await _measure("yard_night", Vector3(0,.04,20.0), Vector3(0,2.3,6.0))
	await _measure("cemetery_night", Vector3(-15.07,-.24,-12.15), Vector3(-18,1.0,-8))
	await _measure("forest_night", Vector3(-19,.04,-13), Vector3(-40,3,-21))
	await _measure("bath_night", Vector3(14,.03,-15.6), Vector3(11.8,1.75,-20.0))
	await _world(1, GameState.Phase.EVENING)
	await _measure("nave", Vector3(.1,.05,7), Vector3(0,2.4,-8.1))
	var analyst: Node = world.get_node("%Аналой")
	analyst.interact()
	await _measure("confession", Vector3(.15,.05,-3.1), Vector3(.2,1.5,-7.2))
	await _world(2, GameState.Phase.DAY)
	var organ: Node3D = world.get_node("Храм/Мебель/Орган")
	organ.interact(player)
	await _measure("organ", organ.global_position+Vector3(0,.04,2.15), organ.global_position+Vector3(0,1.1,0))
	organ._minigame._close(false)
	await _world(3, GameState.Phase.DAY)
	var roof: Node3D = world.get_node("Двор/Леса")
	await _measure("ladder_view", Vector3(2.05,4.72,-13.86), Vector3(12,1.5,-20.0))
	await _measure("roof", Vector3(2.05,18.37,-13.51), Vector3(0,19.0,3.9))
	await _world(3, GameState.Phase.NIGHT)
	var director := get_tree().get_first_node_in_group("day3_director")
	if not is_instance_valid(director) or not director._boot:
		push_error("PERF: current Day 3 director was not mounted")
		get_tree().quit(4)
		return
	await _measure("day3_nave_night", Vector3(0,.02,6.1), Vector3(-3.42,1.55,8.49))
	await _world(3, GameState.Phase.NIGHT, SNOW)
	var story := world.get_node(^"Dream3Story")
	# Fixed-camera GPU samples on authored markers, not completion of the plot.
	# These names deliberately differ from the incomparable archived altar run.
	for key: String in ["Entry", "Cemetery", "Garages", "Glass"]:
		var marker := story.get_node(NodePath(key)) as Marker3D
		var feet := Vector3(0., .10, marker.global_position.z + 7.0)
		await _measure("snow_road_" + key.to_snake_case(), feet, marker.global_position + Vector3.UP)
	var drain_counts: Array = []
	for i in 3:
		await _teardown()
		drain_counts.append(_count())
		await _world(1, GameState.Phase.DAY)
	await _teardown()
	drain_counts.append(_count())
	print("PERF_CYCLES ",JSON.stringify(drain_counts))
	if wire:
		wire.close()
	out.close()
	get_tree().quit(0)

func _world(day: int, phase: int, path := MAIN) -> void:
	await _teardown()
	var t := Time.get_ticks_usec()
	GameState.reset_game()
	GameState.day = day
	GameState.phase = phase
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(day)
	world = (load(path) as PackedScene).instantiate()
	# Present the actual runtime scene to local streaming and transition guards.
	var tree := get_tree()
	tree.current_scene = null
	tree.root.add_child(world)
	tree.current_scene = world
	player = world.get_node(^"Игрок" if path == MAIN else ^"Player") as CharacterBody3D
	player.can_move = false
	cam = player.get_node("Camera3D") as Camera3D
	cam.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.make_current()
	print("PERF_WORLD ",day,"_",phase," instantiation_us=",Time.get_ticks_usec()-t)
	await get_tree().process_frame

func _teardown() -> void:
	if not is_instance_valid(world):
		return
	if get_tree().current_scene == world:
		get_tree().current_scene = null
	world.queue_free()
	for i in 9:
		await get_tree().process_frame

func _measure(key: String, at: Vector3, target: Vector3) -> void:
	player.global_position = at
	cam.global_position = at + Vector3.UP * 1.7
	cam.look_at(target)
	for i in WARMUP:
		await get_tree().process_frame
		RenderingServer.force_draw()
	var frame: Array[float] = []
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	var process_ms: Array[float] = []
	var draw: Array[float] = []
	var objects: Array[float] = []
	var prev := Time.get_ticks_usec()
	for i in SAMPLES:
		await get_tree().process_frame
		RenderingServer.force_draw()
		var now := Time.get_ticks_usec()
		frame.append((now-prev)/1000.0)
		prev = now
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		process_ms.append(Performance.get_monitor(Performance.TIME_PROCESS)*1e3)
		draw.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		objects.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	var state := _count()
	var row := {"scene":key, "frame_ms":_percent(frame), "render_cpu_ms":_percent(cpu), "process_monitor_ms":_percent(process_ms), "root_render_gpu_ms":_percent(gpu), "draw_calls":_percent(draw), "render_objects":_percent(objects),"state":state,"focus":DisplayServer.window_is_focused()}
	out.store_line(JSON.stringify(row))
	out.flush()
	print("PERF_RESULT ",JSON.stringify(row))
	if wire and key in ["yard_day", "organ", "day3_nave_night", "snow_road_glass"]:
		var n := world.get_node(^"Dream3Story") if key == "snow_road_glass" else world.get_node(^"Дни/День 0/Начальная сцена/ColdStartDrone")
		wire.send_text(JSON.stringify({"jsonrpc":"2.0","id":1,"method":"runtime.get_node_state","params":{"node_path":str(n.get_path())}}))
		var resp: Dictionary = await _receive(wire)
		var state_mcp: Dictionary = resp.get("result",{})
		print("PERF_MCP ",key," class=",state_mcp.get("class","")," playing=",state_mcp.get("properties",{}).get("playing",null))

func _count() -> Dictionary:
	var active_views := 0
	var owned_views := 0
	var audio := 0
	var cold_drone := false
	if is_instance_valid(world) and not world.is_queued_for_deletion():
		for view in world.find_children("*","SubViewport",true,false):
			owned_views += 1
			active_views += int(view.render_target_update_mode != SubViewport.UPDATE_DISABLED)
		for pattern in ["AudioStreamPlayer","AudioStreamPlayer2D","AudioStreamPlayer3D"]:
			for p in world.find_children("*",pattern,true,false):
				audio += int(p.playing)
				if p.name == "ColdStartDrone":
					cold_drone = p.playing
	return {"static_mib": snappedf(OS.get_static_memory_usage()/1048576.0,.01),
		"graphics_mib":snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0,.01),
		"textures_mib":snappedf(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)/1048576.0,.01),
		"nodes":Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		"resources":Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		"orphan_nodes":Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT),
		"audio_playing":audio,"active_subviewport":active_views,"owned_subviewport":owned_views,"silent_intro_drone_playing":cold_drone}

func _percent(a: Array[float]) -> Array:
	a.sort()
	return [snappedf(a[roundi((a.size()-1)*.5)],.001),snappedf(a[roundi((a.size()-1)*.95)],.001)]

func _connect() -> WebSocketPeer:
	var server = get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		return null
	var socket := WebSocketPeer.new()
	if socket.connect_to_url("ws://127.0.0.1:%d" % server._transport.get_bound_port()) != OK:
		return null
	for i in 100:
		socket.poll()
		if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
			socket.send_text(JSON.stringify({"auth":server._transport.get_token()}))
			return socket if (await _receive(socket)).get("authed",false) else null
		await get_tree().process_frame
	return null

func _receive(socket: WebSocketPeer) -> Dictionary:
	for i in 100:
		socket.poll()
		if socket.get_available_packet_count():
			var response = JSON.parse_string(socket.get_packet().get_string_from_utf8())
			if response is Dictionary: return response
		await get_tree().process_frame
	return {}
