extends RefCounted

const VAPOR := preload("res://scenes/environment/atmosphere_reset/vapor_volume.gdshader")
const SNOW := preload("res://assets/shaders/church_snow_volume.gdshader")


static func puff(tint: Color, density: float, ambient_air := 0.013) -> SphereMesh:
	var mat := ShaderMaterial.new()
	mat.shader = VAPOR
	mat.set_shader_parameter("vapor_color", tint)
	mat.set_shader_parameter("density", density)
	mat.set_shader_parameter("ambient_air", ambient_air)
	var volume := SphereMesh.new()
	volume.radius = 0.5
	volume.height = 1.0
	volume.radial_segments = 12
	volume.rings = 5
	volume.material = mat
	return volume


static func snow(radius: float, height: float, mask: int, view_range: Vector2, storm := false) -> QuadMesh:
	var mat := ShaderMaterial.new()
	mat.shader = SNOW
	mat.set_shader_parameter("shell_mask", mask)
	mat.set_shader_parameter("distance_range", view_range)
	mat.set_shader_parameter("soft_flakes", storm)
	var flake := QuadMesh.new()
	flake.size = Vector2(radius*2.4, height*1.7)
	flake.material = mat
	return flake


static func life_ramp(stamps: PackedFloat32Array, levels: PackedFloat32Array) -> Gradient:
	var ramp := Gradient.new()
	ramp.offsets = stamps
	var rgba := PackedColorArray()
	for level in levels:
		rgba.append(Color(1.0, 1.0, 1.0, level))
	ramp.colors = rgba
	return ramp
