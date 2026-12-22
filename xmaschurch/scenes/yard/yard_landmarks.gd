@tool
extends Node3D

const GROUND := -0.2
const SNOW := preload("res://assets/materials/grounds/snow.tres")


func _ready() -> void:
	# Декорации без owner: не попадают в сохранённую сцену второй раз.
	var surface := PlaneMesh.new()
	surface.size = Vector2(46, 56)
	var tracks := ShaderMaterial.new()
	tracks.shader = preload("res://assets/shaders/yard_paths.gdshader")
	tracks.set_shader_parameter("snow_grain", preload("res://assets/textures/pbr_refboard/snow_powder_color_roughness.png"))
	tracks.set_shader_parameter("relief", preload("res://assets/textures/normal_pilot/snow_powder_n.png"))
	tracks.set_shader_parameter("packed_grain", preload("res://assets/textures/pbr_refboard/snow_compacted_color_roughness.png"))
	tracks.set_shader_parameter("packed_relief", preload("res://assets/textures/normal_pilot/snow_compacted_n.png"))
	if not Engine.is_editor_hint():
		GameState.state_changed.connect(_sync_wear.bind(tracks))
		_sync_wear(tracks)
	surface.material = tracks
	_place(self, surface, Vector3(2, GROUND + 0.004, 2)).cast_shadow = 0
	_banks()
	_footprints()


func _place(root: Node3D, mesh: Mesh, pos: Vector3) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = mesh
	item.position = pos
	root.add_child(item)
	return item


func _banks() -> void:
	var bank := SphereMesh.new()
	bank.radial_segments = 10
	bank.rings = 5
	bank.material = SNOW
	var rng := RandomNumberGenerator.new()
	rng.seed = 1612
	for i in range(-18, 24, 2):
		if abs(i) > 1:
			var edge := _place(self, bank, Vector3(i, GROUND - 0.06, 27.55))
			edge.scale = Vector3(3.65, rng.randf_range(0.65, 1.33), 1.85)
	for i in range(12, 28, 2):
		if i != 16:
			var side := _place(self, bank, Vector3(23.65, GROUND - 0.04, i))
			side.scale = Vector3(1.2, rng.randf_range(0.56, 1.13), 2.9)


func _footprints() -> void:
	var hollow := preload("res://assets/materials/grounds/pressed_trace.tres")
	var wet := StandardMaterial3D.new()
	wet.albedo_color = Color(0.12, 0.14, 0.16, 0.55)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.roughness = 0.17
	for x in [-0.91, 0.38, 0.67]:
		_patch(self, wet, Vector3(x, 0.005, 12.52), 0.54, 0.31)
		_patch(self, wet, Vector3(x + 0.07, -0.085, 13.06), 0.43, 0.22)

	# У ворот следы поднимаются на занос. Внутри двора остаются слева
	# от ветки, не заходят на бутылку и доходят до ступени на третий день.
	for i in 30:
		var z := 34.4 - i * 0.72
		var side := 1.0 if i % 2 == 0 else -1.0
		var x := -0.35 + side * 0.135 + 0.07 * sin(i * 0.64)
		var stride := .94 + .12 * sin(i*2.13 + .4)
		_boot($FootprintsDay2 if i < 24 else $FootprintsDay3, hollow, Vector3(x+.028*sin(i*1.37), -0.189, z), side, stride)
	_boot($FootprintsDay3, wet, Vector3(-0.47, -0.078, 13.04), -1.0)
	_boot($FootprintsDay3, wet, Vector3(-0.21, 0.012, 12.46), 1.0)


func _boot(root: Node3D, mat: Material, pos: Vector3, side: float, stride := 1.0) -> void:
	for offset in [-0.07, 0.108]:
		var sole := pos + Vector3(-offset * side * 0.12, 0, offset)
		if absf(sole.z - 28.02) < 0.5:
			var slope := (sole.z - 28.02) / 0.5
			sole.y = -0.087 + 0.85 * sqrt(maxf(0.0, 1.0 - slope * slope - pow(sole.x / 1.18, 2)))
		var toe: bool = offset < 0.0
		var piece := _patch(root, mat, sole, (0.153 if toe else 0.125)*stride, (0.202 if toe else 0.105)*stride)
		piece.rotation.y = -0.12 * side
		if sole.y > 0.1:
			piece.rotation.x = atan((sole.z - 28.02) * 3.4 / (sole.y + 0.091))


func _patch(root: Node3D, mat: Material, pos: Vector3, width: float, depth: float) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.height = 0.008
	shape.radial_segments = 9
	shape.material = mat
	var mark := _place(root, shape, pos)
	mark.scale = Vector3(width, 1.0, depth)
	mark.cast_shadow = 0
	return mark

func _sync_wear(tracks: ShaderMaterial) -> void:
	# Tied to the existing chores, not a new step. Night 2's marked prints sit
	# higher than this plane and keep a different shape and much darker tone.
	var swept: bool = GameState.current_tasks.get("clean_yard", false)
	var daylight: bool = GameState.phase == GameState.Phase.DAY
	tracks.set_shader_parameter("compaction", .34 if swept and daylight else .0)
