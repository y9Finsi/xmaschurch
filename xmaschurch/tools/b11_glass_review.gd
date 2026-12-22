extends Node
## Reproducible Godot Runtime MCP captures. The control uses the same shader with
## only its transmission output removed, and the same camera, lighting and mesh.
const MCP := preload("res://tools/tape_mcp_probe.gd")
const GLASS := preload("res://assets/materials/chapel_glass.tres")
const MAIN := "res://main.tscn"
var mcp := MCP.new()
var cam: Camera3D
var world: Node
var output: String

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	output = args[0]
	if not await mcp.open(self):
		printerr("B11_GLASS Runtime MCP unavailable")
		get_tree().quit(2)
		return
	if "opaque" in args:
		var control := Shader.new()
		var code: String = GLASS.shader.code
		control.code = RegEx.create_from_string("(?m)^.*ALPHA = .*\n").sub(code, "").replace("depth_prepass_alpha, ", "")
		var atlas = GLASS.get_shader_parameter("window_actor_atlas")
		var material: ShaderMaterial = GLASS
		material.shader = control
		GLASS.set_shader_parameter("window_actor_atlas", atlas)
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	world = load(MAIN).instantiate()
	add_child(world)
	var player := world.get_node("%Игрок")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("CanvasLayer").hide()
	cam = player.get_node("Camera3D")
	cam.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.make_current()
	var state := await mcp.read_node(cam)
	assert(not state.is_empty(), "Runtime MCP must return active camera state")
	var angles := [
		["inside", Vector3(-3.93,1.55,-4.48), Vector3(-5.94,2.85,-4.48)],
		["inside-left", Vector3(-3.82,1.55,-5.23), Vector3(-5.94,2.61,-4.48)],
		["inside-right", Vector3(-3.37,1.56,-3.62), Vector3(-5.94,2.61,-4.48)],
		["outside", Vector3(-10.82,1.55,-5.85), Vector3(-5.94,2.78,-4.47)],
		["nave", Vector3(.15,1.76,5.78), Vector3(0,3.52,-10.85)],
	]
	for phase: int in [GameState.Phase.DAY, GameState.Phase.EVENING, GameState.Phase.NIGHT]:
		GameState.set_phase(phase)
		world.get_node("Окружение/Небо и туман").snap_to_phase()
		for angle: Array in angles:
			if phase == GameState.Phase.EVENING and angle[0] not in ["inside", "nave"]:
				continue
			await _capture("%d-%s" % [phase,angle[0]], angle[1], angle[2])
	world.queue_free()
	await get_tree().process_frame
	print("B11_GLASS PASS")
	get_tree().quit()

func _capture(id: String, at: Vector3, aim: Vector3) -> void:
	cam.global_position = at
	cam.look_at(aim)
	for i in 5:
		await get_tree().process_frame
		RenderingServer.force_draw(true, 0.0)
	RenderingServer.force_sync()
	var shot := await mcp.screenshot()
	assert(shot != null, "Runtime MCP screenshot expected")
	assert(shot.save_png(output.path_join(id + ".png")) == OK)
	print("B11_GLASS ", id)
