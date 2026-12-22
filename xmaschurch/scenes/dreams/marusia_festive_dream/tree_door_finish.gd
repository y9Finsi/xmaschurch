extends RefCounted
## Only the playable door at the star uses these materials. All geometry is
## optical: the existing jamb, leaf, entrance test, and smoke keep their roles.

const STOCK := preload("res://assets/materials/finish_library/organ_oak.tres")
const BRONZE := preload("res://assets/materials/finish_library/patinated_bronze.tres")
const WOOD := preload("res://assets/textures/finish_library/wood.png")
const LINING := preload("res://scenes/dreams/marusia_festive_dream/shaders/door_passage.gdshader")
const CUT := preload("res://scenes/dreams/marusia_festive_dream/shaders/star_door_cut.gdshader")

static func wood(horizontal: bool, panel: bool) -> ShaderMaterial:
	var mat := STOCK.duplicate() as ShaderMaterial
	# These are actual box dimensions, not scaled unit cubes. Follow the joinery.
	mat.set_shader_parameter(&"grain_axis", 1 if horizontal else 2)
	mat.set_shader_parameter(&"repeats_per_metre", Vector2(.53, .78) if panel else Vector2(.63, .91))
	mat.set_shader_parameter(&"tint", Color("#fee7ce") if panel else Color("#dec6ad"))
	mat.set_shader_parameter(&"roughness_floor", .64)
	mat.set_shader_parameter(&"relief_strength", .19)
	return mat

static func install(gate: Node3D, star: Node3D) -> void:
	# The original decoration spans the corridor at z=-.46..-1.45.
	# Cut only that physical opening. The rest of the original model retains
	# its maps and resin, including its silhouette and its rear face.
	for piece: MeshInstance3D in star.find_children("*", "MeshInstance3D", true, false):
		for index in piece.mesh.get_surface_count():
			var src := piece.get_active_material(index) as StandardMaterial3D
			if not src:
				continue
			var mat := ShaderMaterial.new()
			mat.shader = CUT
			mat.set_shader_parameter(&"piece_to_gate", gate.global_transform.affine_inverse() * piece.global_transform)
			mat.set_shader_parameter(&"pigment", src.albedo_color)
			mat.set_shader_parameter(&"emissive_tint", src.emission)
			mat.set_shader_parameter(&"emissive_gain", src.emission_energy_multiplier if src.emission_enabled else 0.0)
			mat.set_shader_parameter(&"roughness_value", src.roughness)
			mat.set_shader_parameter(&"metallic_value", src.metallic)
			mat.set_shader_parameter(&"specular_value", src.metallic_specular)
			if src.albedo_texture:
				mat.set_shader_parameter(&"albedo_map", src.albedo_texture)
			if src.normal_enabled and src.normal_texture:
				mat.set_shader_parameter(&"bump_map", src.normal_texture)
				mat.set_shader_parameter(&"bump_scale", src.normal_scale)
			if src.roughness_texture:
				mat.set_shader_parameter(&"orm_map", src.roughness_texture)
			piece.set_surface_override_material(index, mat)
	_build_lining(gate)

static func _build_lining(gate: Node3D) -> void:
	# One opaque draw: four actual walls with a distant end recessed 2.85 m.
	# The open front sits inside the original timber rebate. Perspective and
	# occlusion come from real world positions, not a texture on the opening.
	var rings := [
		Vector4(1.014, .030, 3.255, .035),
		Vector4(.997, .052, 3.237, -.18),
		Vector4(.973, .061, 3.213, -.66),
		Vector4(.946, .091, 3.156, -1.50),
		Vector4(.925, .120, 3.091, -2.85),
	]
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	for ring: Vector4 in rings:
		vertices.append_array(PackedVector3Array([
			Vector3(-ring.x, ring.y, ring.w), Vector3(ring.x, ring.y, ring.w),
			Vector3(ring.x, ring.z, ring.w), Vector3(-ring.x, ring.z, ring.w)
		]))
	for k in range(rings.size()-1):
		for side in 4:
			var a := 4*k + side
			var b := 4*k + (side+1)%4
			indices.append_array(PackedInt32Array([a,b,b+4,a,b+4,a+4]))
	var end := 4*(rings.size()-1)
	indices.append_array(PackedInt32Array([end,end+1,end+2,end,end+2,end+3]))
	var surfaces := []
	surfaces.resize(Mesh.ARRAY_MAX)
	surfaces[Mesh.ARRAY_VERTEX] = vertices
	surfaces[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfaces)
	var lining := MeshInstance3D.new()
	lining.name = "RecessedPassage"
	lining.mesh = mesh
	lining.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	lining.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var finish := ShaderMaterial.new()
	finish.shader = LINING
	finish.set_shader_parameter(&"wood_map", WOOD)
	lining.material_override = finish
	gate.add_child(lining)