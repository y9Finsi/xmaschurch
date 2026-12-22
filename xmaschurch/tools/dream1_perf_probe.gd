extends Node
## Optional profile: match the old and new clearing cameras, never mutate game source.
const MCP := preload("res://tools/tape_mcp_probe.gd")
const DREAM := "res://scenes/dreams/dream_1.tscn"
var _mcp := MCP.new()
var _rid: RID

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene_tree := get_tree()
	scene_tree.create_timer(40).timeout.connect(func(): scene_tree.quit(2))
	scene_tree.current_scene = null
	GameState.reset_game()
	GameState.phase = GameState.Phase.NIGHT
	assert(await _mcp.open(self))
	_rid = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_rid, true)
	var dream: Node3D = load(DREAM).instantiate()
	var modern := dream.has_signal("stage_changed")
	var tree := dream.get_node("TreeInteract")
	var yard_only := "yard" in OS.get_cmdline_user_args()
	if modern:
		dream.set("debug_start", 1 if yard_only else 3)
	scene_tree.root.add_child(dream)
	scene_tree.current_scene = dream
	await scene_tree.create_timer(1.0).timeout
	var old_player := dream.get_node("Player")
	if yard_only:
		assert(modern and old_player.get("can_move"))
		assert(await _measure(get_viewport().get_camera_3d(), "yard"))
		scene_tree.quit()
		return
	var standard := Camera3D.new()
	dream.add_child(standard)
	standard.fov = old_player.get_node("Camera3D").fov
	standard.global_position = Vector3(0, 1.62, -10.2)
	standard.make_current()
	assert(await _measure(standard, "clearing"))
	standard.queue_free()
	tree.auto_play_cutscene = true
	tree._check_start()
	for i in 750:
		if dream.get_node("AngelSprite").visible and dream.get_node("CutsceneCam").current:
			break
		if is_instance_valid(tree.get_node_or_null("FinaleMemory")):
			await _turn_memory_page()
		else:
			await scene_tree.physics_frame
	assert(dream.get_node("AngelSprite").visible)
	await scene_tree.create_timer(0.85).timeout
	assert(await _measure(dream.get_node("CutsceneCam"), "angel"))
	scene_tree.quit()

func _turn_memory_page() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	await get_tree().process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	Input.parse_input_event(release)
	await get_tree().process_frame


func _measure(camera: Camera3D, scene_name: String) -> bool:
	var data := await _mcp.read_node(camera)
	assert(not data.is_empty())
	var gpu: Array[float] = []
	var cpu: Array[float] = []
	for i in 151:
		await get_tree().process_frame
		if i > 30:
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(_rid))
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(_rid))
	gpu.sort()
	cpu.sort()
	print("DREAM1_PERF ", scene_name, " camera_at=", camera.global_position, " current=", camera.current,
		" viewport=", get_viewport().get_visible_rect().size, " gpu_med_ms=", gpu[gpu.size() / 2],
		" gpu_p95_ms=", gpu[int(gpu.size() * .95)], " cpu_med_ms=", cpu[cpu.size() / 2])
	return camera.current and gpu[gpu.size() / 2] > 0.0
