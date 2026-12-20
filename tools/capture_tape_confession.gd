extends "res://tools/smoke_day1.gd"
## Read-only MCP view of a real first-day visitor. Reuse the actual queue test
## driver and stop on its first real choice instead of mocking the world.
const Probe := preload("res://tools/tape_mcp_probe.gd")
var _rendering_choice := false
var _out := "/tmp/xmaschurch-visitor"
var _wanted_size := Vector2i(960,540)


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("shots="):
			_out = arg.trim_prefix("shots=")
		elif arg.begins_with("window="):
			var xy := arg.trim_prefix("window=").split("x")
			_wanted_size = Vector2i(int(xy[0]),int(xy[1]))
	var window := get_window()
	window.mode = Window.MODE_WINDOWED
	window.unresizable = true
	window.size = _wanted_size
	await super._ready()


func _tick(st: int) -> void:
	if _rendering_choice:
		return
	var balloon = queue.get("_balloon")
	if is_instance_valid(balloon) and balloon.dialogue_line and balloon.responses_menu.is_visible_in_tree() and balloon.dialogue_line.responses.size() > 0:
		_rendering_choice = true
		_capture.call_deferred(balloon)
		return
	super._tick(st)


func _capture(balloon: ConfessionBalloon) -> void:
	Engine.time_scale = 1.0
	var probe := Probe.new()
	var ok := await probe.open(self)
	if not ok:
		print("TAPE_VISITOR MCP auth unavailable")
		get_tree().quit(2)
		return
	for i in 4:
		await get_tree().process_frame
		RenderingServer.force_draw(true,0.0)
	RenderingServer.force_sync()
	var local := get_viewport().get_texture().get_image()
	if local != null and local.get_size() == _wanted_size:
		local.save_png(_out + "-visitor.png")
	var snapshot := await probe.read_node(balloon.dialogue_label)
	var frame := await probe.screenshot()
	var via_mcp := frame != null and frame.get_size() == _wanted_size
	if via_mcp:
		frame.save_png(_out + "-mcp-visitor.png")
	var result := not snapshot.is_empty() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and (
		via_mcp or (local != null and local.get_size() == _wanted_size))
	print("TAPE_VISITOR_RESULT visible=", snapshot.get("properties",{}).get("visible",false),
		" mouse=",Input.mouse_mode," captured=",result," mcp=",via_mcp,
		" size=",local.get_size() if local else Vector2i.ZERO)
	get_tree().quit(0 if result else 1)
