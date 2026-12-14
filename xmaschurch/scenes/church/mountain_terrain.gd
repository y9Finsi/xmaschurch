@tool
extends MeshInstance3D

## Процедурная заснеженная гора вокруг храма (оптимизирована: ~3200 треугольников, 1 draw call).
@export var grid_size: int = 40
@export var world_size: float = 84.0
@export var max_drop: float = 22.0
@export var noise_strength: float = 5.5
@export var snow_color: Color = Color(0.86, 0.91, 0.98)
@export var rock_color: Color = Color(0.22, 0.24, 0.28)


func _ready() -> void:
	_generate()


func _get_height(x: float, z: float, noise: FastNoiseLite) -> float:
	# Площадка под храмом и двором (x: -10..10, z: -6..22) остаётся ровной.
	var dx: float = max(0.0, abs(x) - 10.5)
	var dz: float = 0.0
	if z < -6.5:
		dz = -6.5 - z
	elif z > 22.5:
		dz = z - 22.5

	var dist: float = sqrt(dx * dx + dz * dz)
	if dist <= 0.01:
		return -0.35

	var falloff: float = clamp(dist / 28.0, 0.0, 1.0)
	var n: float = noise.get_noise_2d(x, z) * noise_strength * falloff
	return -0.35 - (falloff * falloff * max_drop) + n


func _generate() -> void:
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
	mesh = st.commit()

	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	material_override = mat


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
