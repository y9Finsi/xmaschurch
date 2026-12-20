extends Node
## Run with Godot's Runtime MCP enabled. Read-only checks against the live
## night scene and imported textures; not a shader render/FPS benchmark.

const MCP := preload("res://tools/tape_mcp_probe.gd")
const PACKS := [
	["refboard_pilot/cemetery_powder_color.png","pbr_refboard/snow_powder_color_roughness.png",.918],
	["refboard_pilot/cemetery_packed_grit_color.png","pbr_refboard/snow_compacted_color_roughness.png",.780],
	["refboard_world/dream_frosted_asphalt_color.png","pbr_refboard/dream_asphalt_color_roughness.png",.773],
]
var _failures := 0
var _trail_ready := false
var _stone_wet: Array[float] = []
var _iron_wet: Array[float] = []


func _ready() -> void:
	_run.call_deferred()


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
	print("REFBOARD_PBR ", "OK " if ok else "FAIL ", what)


func _run() -> void:
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.NIGHT
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState._load_tasks_for_day(1)
	var world: Node = load("res://main.tscn").instantiate()
	add_child(world)
	var north := world.get_node("Старое кладбище")
	var mcp := MCP.new()
	_check(await mcp.open(self), "localhost Runtime MCP connected")
	var state := await mcp.read_node(north)
	_check(state.get("class") == "Node3D", "production cemetery exists in night scene")
	_materials(world)
	_check(_trail_ready, "active cemetery material reads both RGB+roughness packs")
	_check(_stone_wet.any(func(x): return absf(x-.72)<.01) and
		_stone_wet.any(func(x): return absf(x-.58)<.01),
		"positive contact strength only on affected stone materials")
	_check(not _iron_wet.is_empty() and _iron_wet.all(func(x): return x == 0.0),
		"iron does not pick up the wet-stone contact settings")
	for pair: Array in PACKS:
		_validate_texture(pair)
	if mcp.socket:
		mcp.socket.close()
	world.queue_free()
	await get_tree().process_frame
	print("REFBOARD_PBR_RESULT fails=", _failures)
	get_tree().quit(1 if _failures else 0)


func _validate_texture(pair: Array) -> void:
	var root := "res://assets/textures/"
	var original: Texture2D = load(root + pair[0])
	var packed: Texture2D = load(root + pair[1])
	var a: Image = original.get_image()
	var b: Image = packed.get_image()
	if not a or not b:
		_check(false, "texture image missing: " + pair[1])
		return
	_check(b.has_mipmaps() and a.get_size() == b.get_size(), "dimensions/mips: " + pair[1])
	var rgb_error := 0.0
	var alpha := PackedFloat32Array()
	for y in range(0,b.get_height(),3):
		for x in range(0,b.get_width(),3):
			var p := a.get_pixel(x,y)
			var q := b.get_pixel(x,y)
			rgb_error = maxf(rgb_error, maxf(absf(p.r-q.r), maxf(absf(p.g-q.g),absf(p.b-q.b))))
			alpha.append(q.a)
	alpha.sort()
	var median: float = alpha[alpha.size()/2]
	_check(rgb_error < .00005 and absf(median-pair[2]) < .018,
		"exact RGB samples and linear alpha median %.3f: %s" % [median,pair[1]])


func _test_material(mat: Material) -> void:
	if not mat is ShaderMaterial:
		return
	var shader: String = mat.shader.resource_path if mat.shader else ""
	if shader == "res://scenes/cemetery/trail.gdshader":
		var snow := mat.get_shader_parameter("snow_color") as Texture2D
		var packed := mat.get_shader_parameter("grit_color") as Texture2D
		_trail_ready = (snow != null and packed != null
			and snow.resource_path.ends_with(PACKS[0][1])
			and packed.resource_path.ends_with(PACKS[1][1]))
	if shader == "res://assets/shaders/yard_atlas_finish.gdshader":
		var wet: Variant = mat.get_shader_parameter("footing_wetness")
		var strength: float = float(wet) if wet != null else 0.0
		if mat.get_shader_parameter("is_iron"):
			_iron_wet.append(strength)
		else:
			_stone_wet.append(strength)


func _materials(root: Node) -> void:
	if root is MeshInstance3D and root.mesh and root.is_visible_in_tree():
		for i in root.mesh.get_surface_count():
			_test_material(root.get_active_material(i))
	elif root is MultiMeshInstance3D and root.multimesh and root.multimesh.mesh and root.is_visible_in_tree():
		var mesh: Mesh = root.multimesh.mesh
		for i in mesh.get_surface_count():
			_test_material(root.material_override if root.material_override else mesh.surface_get_material(i))
	for child in root.get_children():
		_materials(child)
