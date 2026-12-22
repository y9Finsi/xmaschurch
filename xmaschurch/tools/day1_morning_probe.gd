extends Node
const Route := preload("res://tools/day1_morning_route.gd")
const MCP := preload("res://tools/tape_mcp_probe.gd")
var _mcp := MCP.new()
var _out := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run.call_deferred()


func _run() -> void:
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(1)
	var world := (load("res://main.tscn") as PackedScene).instantiate()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	var from_bed := "walk-from-bed" in OS.get_cmdline_user_args()
	if from_bed:
		var player := world.get_node("Игрок") as CharacterBody3D
		player.global_position = world.get_node("Точки/Пробуждение").global_position
		player.reset_physics_interpolation()
	var args := OS.get_cmdline_user_args()
	var shots := args.find("shots")
	if shots >= 0 and shots + 1 < args.size() and DisplayServer.get_name() != "headless":
		_out = args[shots + 1]
		assert(await _mcp.open(self), "Could not connect to this game's Runtime MCP")
	var route := Route.new()
	var ok := await route.run(self, world, _shot if not _out.is_empty() else Callable(), from_bed)
	world.queue_free()
	await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree(),true)
	get_tree().quit(0 if ok else 1)


func _shot(tag: String) -> void:
	var result := await _mcp._send("runtime.screenshot", {
		"image_response_mode": "disk",
		"save_path": "user://screenshots/" + tag + ".png",
	})
	var source := str(result.get("path", ""))
	if source.is_empty():
		push_warning("Stage 1 evidence missing: " + tag)
		return
	var file := FileAccess.open(_out.path_join("stage1-" + tag + ".png"), FileAccess.WRITE)
	if file:
		file.store_buffer(FileAccess.get_file_as_bytes(source))
