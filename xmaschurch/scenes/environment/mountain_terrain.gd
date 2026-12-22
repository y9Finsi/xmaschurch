@tool
extends MeshInstance3D

## Процедурная заснеженная гора. Стандартный рельеф запечён без изменений;
## отличающиеся параметры по-прежнему генерируют свою сетку.
const BAKED := preload("res://assets/models/mountain_terrain_runtime.res")
const SNOW_GRAIN := preload("res://assets/materials/grounds/snow.tres")
const WELL_APERTURE := preload("res://scenes/events/day_01/yard_art/plateau_with_open_well.gdshader")
var _ordinary_surface: ShaderMaterial
var _day1_surface: ShaderMaterial

const DEFAULT_GRID := 52
const DEFAULT_SIZE := 116.0
const DEFAULT_DROP := 24.0
const DEFAULT_NOISE := 5.5
const DEFAULT_SNOW := Color(0.86, 0.91, 0.98)
const DEFAULT_ROCK := Color(0.22, 0.24, 0.28)

@export var grid_size: int = DEFAULT_GRID
@export var world_size: float = DEFAULT_SIZE
@export var max_drop: float = DEFAULT_DROP
@export var noise_strength: float = DEFAULT_NOISE
@export var snow_color: Color = DEFAULT_SNOW
@export var rock_color: Color = DEFAULT_ROCK


func _ready() -> void:
	var use_baked := grid_size == DEFAULT_GRID and world_size == DEFAULT_SIZE \
		and max_drop == DEFAULT_DROP and noise_strength == DEFAULT_NOISE \
		and snow_color == DEFAULT_SNOW and rock_color == DEFAULT_ROCK
	mesh = BAKED if use_baked else build_mesh()
	var mat := SNOW_GRAIN.duplicate() as ShaderMaterial
	mat.set_shader_parameter("inherit_vertex_color", true)
	mat.set_shader_parameter("tint", Color.WHITE)
	mat.set_shader_parameter("grain_strength", .31)
	mat.set_shader_parameter("relief_strength", .08)
	mat.set_shader_parameter("sky_bounce", .0)
	_ordinary_surface = mat
	material_override = mat
	if not Engine.is_editor_hint():
		_day1_surface = mat.duplicate() as ShaderMaterial
		_day1_surface.shader = WELL_APERTURE
		GameState.state_changed.connect(_select_plateau)
		_select_plateau()


func _select_plateau() -> void:
	var selected := _day1_surface if GameState.day == 1 else _ordinary_surface
	if material_override != selected:
		material_override = selected


func _get_height(x: float, z: float, noise: FastNoiseLite) -> float:
	# Площадка под храмом, жилым крылом и двором в локальных координатах остаётся ровной.
	var dx: float = 0.0
	if x < -26.5:
		dx = -26.5 - x
	elif x > 26.5:
		dx = x - 26.5

	var dz: float = 0.0
	if z < -36.5:
		dz = -36.5 - z
	elif z > 36.5:
		dz = z - 36.5

	var dist: float = sqrt(dx * dx + dz * dz)
	if dist <= 0.01:
		return -0.21

	var falloff: float = clamp(dist / 28.0, 0.0, 1.0)
	var n: float = noise.get_noise_2d(x, z) * noise_strength * falloff
	return -0.21 - (falloff * falloff * max_drop) + n


func build_mesh() -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = 42
	noise.frequency = 0.045
	noise.fractal_octaves = 3

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var step: float = world_size / float(grid_size)
	var half: float = world_size * 0.5
	var z_offset: float = 8.0

	var heights: Array[float] = []
	heights.resize((grid_size + 1) * (grid_size + 1))

	for iz in range(grid_size + 1):
		for ix in range(grid_size + 1):
			var wx: float = -half + ix * step
			var wz: float = -half + iz * step + z_offset
			heights[iz * (grid_size + 1) + ix] = _get_height(wx, wz, noise)

	for iz in range(grid_size):
		for ix in range(grid_size):
			var i00: int = iz * (grid_size + 1) + ix
			var i10: int = i00 + 1
			var i01: int = i00 + (grid_size + 1)
			var i11: int = i01 + 1

			var v00 := Vector3(-half + ix * step, heights[i00], -half + iz * step + z_offset)
			var v10 := Vector3(-half + (ix + 1) * step, heights[i10], -half + iz * step + z_offset)
			var v01 := Vector3(-half + ix * step, heights[i01], -half + (iz + 1) * step + z_offset)
			var v11 := Vector3(-half + (ix + 1) * step, heights[i11], -half + (iz + 1) * step + z_offset)

			_add_tri(st, v00, v10, v11)
			_add_tri(st, v00, v11, v01)

	st.generate_normals()
	return st.commit()


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a).normalized()
	var slope: float = abs(n.y)
	var col: Color = rock_color.lerp(snow_color, smoothstep(0.55, 0.85, slope))
	st.set_color(col)
	st.add_vertex(a)
	st.set_color(col)
	st.add_vertex(b)
	st.set_color(col)
	st.add_vertex(c)
