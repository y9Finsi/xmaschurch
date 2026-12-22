extends Node
## Offline staging/capture only: no story changes or personal save access.
const MCP := preload("res://tools/tape_mcp_probe.gd")
const VIEWS := [
	["01-portal", 2, 0, Vector3(0.45, 1.66, 18.2), Vector3(0, 4.1, 12.0)],
	["02-nave", 2, 0, Vector3(0, 1.74, 8.8), Vector3(0, 1.67, -8.0)],
	["03-nave-night", 1, 2, Vector3(0, 1.74, 8.8), Vector3(0, 1.67, -8.0)],
	["04-kitchen", 1, 0, Vector3(10.4, 1.72, .32), Vector3(12.9, 1.18, -2.0)],
	["05-bedroom-night", 1, 2, Vector3(11.45, 1.72, -6.31), Vector3(13.48, .53, -4.84)],
	["06-yard-dusk", 1, 1, Vector3(-7.15, 1.55, 20.92), Vector3(0, 4.0, 12.7)],
	["07-bath-night", 2, 2, Vector3(9.8, 1.49, -15.93), Vector3(11.9, 1.28, -19.91)],
	["08-roof", 3, 0, Vector3(2.05, 20.06, -6.1), Vector3(13, 1, -24.3)],
]
var _mcp := MCP.new()
var _out: String
var _world: Node3D
var _cam: Camera3D
var _hero: CharacterBody3D
var _finish: ShaderMaterial
var _frames := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(100.0).timeout.connect(func(): get_tree().quit(5))
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		get_tree().quit(2)
		return
	_out = args[0]
	if not await _mcp.open(self):
		get_tree().quit(3)
		return
	var data := FileAccess.open(_out.path_join("render.jsonl"), FileAccess.WRITE)
	if not data:
		get_tree().quit(4)
		return
	var timer_rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(timer_rid, true)
	for shot: Array in VIEWS:
		if args.size() > 1 and shot[0] not in args.slice(1):
			continue
		await _load(shot[1], shot[2], shot[3], shot[4])
		await _wait_frames(9)
		var finish_enabled := bool(_finish.get_shader_parameter("church_palette")) if _finish else false
		var file := "%s.png" % shot[0]
		var result := await _mcp._send("runtime.screenshot", {
			"image_response_mode": "disk", "save_path": "user://screenshots/" + file
		})
		var source := str(result.get("path", ""))
		var bytes := FileAccess.get_file_as_bytes(source) if not source.is_empty() else PackedByteArray()
		if bytes.is_empty():
			push_error("Material evidence path was empty: " + file)
			get_tree().quit(6)
			return
		var target := FileAccess.open(_out.path_join(file), FileAccess.WRITE)
		target.store_buffer(bytes)
		var info := {
			"frame": shot[0], "day": shot[1], "phase": shot[2], "combined_palette": finish_enabled,
			"render_calls": RenderingServer.viewport_get_render_info(timer_rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE,
				RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
			"render_gpu_ms": RenderingServer.viewport_get_measured_render_time_gpu(timer_rid),
			"image_bytes": bytes.size(),
		}
		data.store_line(JSON.stringify(info))
		_frames += 1
		data.flush()
	if is_instance_valid(_world):
		_world.queue_free()
	print("MATERIAL_VIEWS frames=", _frames)
	get_tree().quit(0 if _frames > 0 else 7)


func _load(day: int, phase: int, from: Vector3, to: Vector3) -> void:
	if is_instance_valid(_world):
		_world.queue_free()
		await get_tree().process_frame
	GameState.reset_game()
	GameState.day = day
	GameState.phase = phase as GameState.Phase
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState._load_tasks_for_day(day)
	_world = load("res://main.tscn").instantiate()
	get_tree().root.add_child(_world)
	get_tree().current_scene = _world
	_hero = _world.get_node("Игрок") as CharacterBody3D
	_hero.global_position = from - Vector3.UP * 1.7
	_hero.process_mode = Node.PROCESS_MODE_DISABLED
	_cam = _hero.get_node("Camera3D") as Camera3D
	_cam.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	_cam.global_position = from
	_cam.look_at(to)
	_cam.make_current()
	_cam.reset_physics_interpolation()
	var shade := _world.get_node("Системы/Эффекты экрана/PSXRect") as ColorRect
	_finish = shade.material as ShaderMaterial
	_hero.set_hud_suppressed(true)


func _wait_frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw
