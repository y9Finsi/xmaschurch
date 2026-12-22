extends RefCounted
## The rectory reuses the original painted textures. Touch only the handmade
## model instances; imported props keep their UV layouts, original textures and shaders.
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const HANDLE_WEAR := preload("res://scenes/living_wing/rectory_appliance.gdshader")
const REGISTERED := preload("res://scenes/living_wing/registered_rectory_micro.gdshader")
const HARDWOOD := [
	preload("res://assets/textures/finish_library/wood.png"),
	preload("res://assets/textures/final_world/dark_wood_n.png"),
	Vector2(2.5, .91), .22, .24, .15,
]
const WHITEWASH := [
	preload("res://assets/textures/dream_opaque/Plaster001.png"),
	preload("res://assets/textures/dream_opaque/Plaster001_paired_gl.png"),
	Vector2(3.2, 3.2), .28, .0, .48,
]
const FABRIC := [
	preload("res://assets/textures/psx_chapel_finish/linen.png"),
	preload("res://assets/textures/psx_chapel_finish/linen_n.png"),
	Vector2(6.2, 6.2), .22, .26, .30,
]
const HEAVY_WEAVE := [
	preload("res://assets/textures/refboard_world/vestibule_woven_mat_color.png"),
	preload("res://assets/textures/refboard_world/vestibule_woven_mat_n.png"),
	Vector2(5.8, 5.8), .23, .0, .23,
]
const BRASS := [
	preload("res://assets/textures/finish_library/bronze.png"),
	preload("res://assets/textures/final_world/bronze_n.png"),
	Vector2(7.1, 7.1), .16, .28, .24,
]
const OLD_IRON := [
	preload("res://assets/textures/finish_library/iron.png"),
	preload("res://assets/textures/final_world/rusty_iron_n.png"),
	Vector2(5.4, 5.4), .19, .29, .20,
]
const GLAZE := [
	preload("res://assets/textures/refboard_world/shower_glaze_color_roughness.png"),
	preload("res://assets/textures/refboard_world/shower_glaze_n.png"),
	Vector2(4.25, 4.25), .15, .29, .44,
]
const CAST_IRON := preload("res://assets/materials/finish_library/forged_iron.tres")
const STAINED_WOOD := preload("res://assets/materials/finish_library/cabinet_wood.tres")

# A blank recipe intentionally keeps the original painted UV diffuse and a
# smooth mesonormal: plain enamel and paper do not have a stucco surface.
const SWATCHES := {
	"Old grey olive oil paint": [WHITEWASH, .16, .89, .21],
	"Flaked warm limewash": [WHITEWASH, .22, .96, .18],
	"Rubbing on dark stained pine": [HARDWOOD, .23, .91, .18],
	"Smoked scrubbed pine": [HARDWOOD, .26, .87, .21],
	"Flaking grey-green cabinet paint": [HARDWOOD, .19, .90, .22],
	"Dulled brass": [BRASS, .20, .76, .26],
	"Old iron with chips": [OLD_IRON, .23, .85, .22],
	"Olive enamel kettle": [[], 0., .69, .26],
	"Soot on enamel": [[], 0., .78, .23],
	"Old grey cream appliance enamel": [[], 0., .75, .24],
	"Ivory enamel squares": [GLAZE, .17, .72, .25],
	"Ivory enamel backsplash": [GLAZE, .27, .77, .23],
	"Madder brown checked wool": [HEAVY_WEAVE, .22, .96, .12],
	"Tobacco heavy drapery": [FABRIC, .18, .96, .14],
	"Ticking": [FABRIC, .19, .96, .12],
	"Braided stair runner": [HEAVY_WEAVE, .19, .96, .12],
	"Half-lit parchment": [[], 0., .95, .17],
	"Darkened edge of paper": [[], 0., .96, .15],
	"Unbleached linen": [FABRIC, .20, .96, .14],
}
const SOFT_SHAPES := [
	"Quilt", "Bolster", "Pillow", "DrawnDrapery", "EastLinenShade", "ReadingLamp",
	"KitchenTowel", "Kettle", "FoldedLinenEdge", "IronFrame", "PlateStack", "DryGoods",
]


static func apply(root: Node3D) -> void:
	for item in root.find_children("*", "MeshInstance3D", true, false):
		var section := item as MeshInstance3D
		if not section.mesh:
			continue
		for i in section.mesh.get_surface_count():
			var authored := section.get_active_material(i) as BaseMaterial3D
			if not authored or not SWATCHES.has(authored.resource_name):
				continue
			var key := authored.resource_name
			var recipe: Array = SWATCHES[key]
			var finish := authored.duplicate() as BaseMaterial3D
			finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			finish.roughness = maxf(finish.roughness, recipe[2])
			finish.metallic_specular = recipe[3]
			# The custom atlas sometimes has a material-specific normal; do
			# not replace it with a generic map just because both are wood.
			var has_native_normal := finish.normal_enabled and finish.normal_texture != null
			var relief_gain := float(recipe[1])
			if key == "Old grey cream appliance enamel":
				finish.albedo_color *= Color(1.05,.99,.90)
			# Keep the cool, close-woven ticking distinct from the heavy
			# wool quilt and warmer linen shade under the same practical.
			if key == "Ticking" or key == "Unbleached linen":
				finish.albedo_color *= Color(.965,1.027,1.043)
				relief_gain *= .72
			if key == "Madder brown checked wool":
				finish.albedo_color *= Color(1.05,.885,.79)
			if key == "Braided stair runner":
				finish.albedo_color *= Color(.82,.936,1.04)
			if key == "Flaked warm limewash":
				finish.albedo_color *= Color(.964,.976,.996)
			if key == "Rubbing on dark stained pine":
				finish.roughness = .79
				finish.metallic_specular = .31
			if key == "Dulled brass":
				finish.albedo_color *= Color(.91,.90,.85)
			var micro: Array = recipe[0]
			var final_finish: Material = finish
			if not has_native_normal and not micro.is_empty() and authored.albedo_texture and authored.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
				final_finish = registered_micro(finish, micro, relief_gain)
			section.set_surface_override_material(i, final_finish)
		if str(section.name) in SOFT_SHAPES:
			_soften(section)


static func registered_micro(finish: BaseMaterial3D, micro: Array, gain: float, two_sided := false) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.resource_name = "%s / registered real grain" % finish.resource_name
	material.shader = REGISTERED
	if two_sided or finish.cull_mode != BaseMaterial3D.CULL_BACK:
		var custom_faces := Shader.new()
		var cull := "cull_disabled" if two_sided or finish.cull_mode == BaseMaterial3D.CULL_DISABLED else "cull_front"
		custom_faces.code = REGISTERED.code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode %s;" % cull)
		material.shader = custom_faces
	material.set_shader_parameter(&"authored", finish.albedo_texture)
	material.set_shader_parameter(&"base_tint", finish.albedo_color)
	material.set_shader_parameter(&"micro_color", micro[0])
	material.set_shader_parameter(&"micro_normal", micro[1])
	material.set_shader_parameter(&"repeats_per_m", micro[2])
	material.set_shader_parameter(&"reveal", gain)
	material.set_shader_parameter(&"shade_strength", micro[3])
	material.set_shader_parameter(&"packed_roughness", micro[4])
	material.set_shader_parameter(&"micro_reference", micro[5])
	material.set_shader_parameter(&"rough_floor", finish.roughness)
	material.set_shader_parameter(&"metallic", finish.metallic)
	material.set_shader_parameter(&"specular", finish.metallic_specular)
	# Face geometry is unchanged. The one non-closed fabric sheet keeps the
	# prior double-sided material in its caller.
	return material


static func _soften(section: MeshInstance3D) -> void:
	# Rounded objects keep existing vertices and winding. Blend normals only
	# within a 34-degree crease, so metal rims and fold silhouettes stay crisp.
	var source := section.mesh
	var result := ArrayMesh.new()
	for i in source.get_surface_count():
		var arrays: Array = source.surface_get_arrays(i)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		if norms.size() == verts.size():
			var shared := {}
			for v in verts.size():
				var key := verts[v].snapped(Vector3.ONE * .0001)
				if not shared.has(key):
					shared[key] = []
				shared[key].append(norms[v])
			var new_normals := norms.duplicate()
			var tangents: Variant = arrays[Mesh.ARRAY_TANGENT]
			for v in verts.size():
				var n := norms[v]
				var smooth := Vector3.ZERO
				for other: Vector3 in shared[verts[v].snapped(Vector3.ONE * .0001)]:
					if n.dot(other) > .829:
						smooth += other
				var detail := n.lerp(smooth.normalized(), .66).normalized()
				new_normals[v] = detail
				if tangents != null and tangents.size() == verts.size()*4:
					var j := v*4
					var t := Vector3(tangents[j], tangents[j+1], tangents[j+2])
					var tangent := (t-detail*detail.dot(t)).normalized()
					if tangent.length_squared() > .5:
						tangents[j] = tangent.x
						tangents[j+1] = tangent.y
						tangents[j+2] = tangent.z
			arrays[Mesh.ARRAY_NORMAL] = new_normals
			arrays[Mesh.ARRAY_TANGENT] = tangents
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		result.surface_set_material(i, source.surface_get_material(i))
	var overrides: Array[Material] = []
	for i in source.get_surface_count():
		overrides.append(section.get_surface_override_material(i))
	section.mesh = result
	for i in overrides.size():
		section.set_surface_override_material(i, overrides[i])


static func soften_appliance(root: Node3D) -> void:
	# Keep the old fitted coordinates and collider. These rounded shell
	# corners are only 6–17 mm; no new space is taken from the aisle.
	var body := root.get_node("FridgeCabinet") as MeshInstance3D
	var top := root.get_node("FridgeTopEnamel") as MeshInstance3D
	var door := root.get_node("FridgeDoors") as MeshInstance3D
	var trim := root.get_node("FridgeDoorTrim") as MeshInstance3D
	var steel := body.get_active_material(0).duplicate() as BaseMaterial3D
	steel.uv1_triplanar = true
	steel.uv1_scale = Vector3.ONE * 1.59
	for case_part in [body,top]:
		var bounds: AABB = case_part.mesh.get_aabb()
		var shell := _trim(root, "Rounded" + str(case_part.name), bounds.get_center(),
				bounds.size, .017 if case_part == body else .009, steel)
		shell.transform = case_part.transform * shell.transform
		case_part.queue_free()
	for datum: Vector3 in [Vector3(.633,1.012,.88),Vector3(1.398,.394,1.39)]:
		var worn := _door_face_material(door, datum.z-datum.x)
		_trim(root,"EnamelDoor",Vector3(13.972,datum.x,2.049),Vector3(.048,datum.y,.69),.014,worn)
	door.queue_free()
	trim.queue_free()


static func _door_face_material(part: MeshInstance3D, height: float) -> ShaderMaterial:
	var existing := part.get_active_material(0) as BaseMaterial3D
	var finish := ShaderMaterial.new()
	finish.shader = HANDLE_WEAR
	finish.set_shader_parameter(&"enamel_map", existing.albedo_texture)
	finish.set_shader_parameter(&"base", existing.albedo_color)
	finish.set_shader_parameter(&"grip", Vector2(.234,height))
	return finish

static func dress_small_niches(wing: Node3D) -> void:
	var wash := wing.get_node("Умывальник") as Node3D
	# A basin needs a return into the wall, not five disconnected bits.
	var backing := STAINED_WOOD.duplicate() as ShaderMaterial
	backing.set_shader_parameter("tint",Color(.88,.91,.83))
	_trim(wash,"BasinBackboard",Vector3(8.875,.89,-3.99),Vector3(.045,.75,.71),.009,backing)
	_trim(wash,"BasinSupport",Vector3(8.735,.566,-3.99),Vector3(.284,.085,.401),.011,CAST_IRON)
	_pipe(wash,Vector3(8.685,.552,-3.99),Vector3(8.685,.350,-3.99))
	_pipe(wash,Vector3(8.685,.350,-3.99),Vector3(8.895,.350,-3.99))
	var sink := wash.get_node("Раковина/Модель мойки") as Node3D
	for item in sink.find_children("*","MeshInstance3D",true,false):
		var mesh := item as MeshInstance3D
		for i in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(i) as BaseMaterial3D
			if not source or not source.albedo_texture:
				continue
			var finish := source.duplicate() as BaseMaterial3D
			finish.albedo_color *= Color(.86,.90,1.05)
			finish.roughness = maxf(finish.roughness,.79)
			finish.metallic_specular = .21
			mesh.set_surface_override_material(i,finish)


static func dress_joinery(wing: Node3D) -> void:
	# Only residential windows, not the north sightline or sanctuary glass.
	# Keep the common window shader and its Day 3 actor inputs.
	var glazing := wing.get_parent().get_node("Храм/Здание/Structure/Glazing")
	var oak := STAINED_WOOD.duplicate() as ShaderMaterial
	oak.set_shader_parameter(&"tint", Color(.88,.92,.88))
	oak.set_shader_parameter(&"grain_axis", 0)
	oak.set_shader_parameter(&"wood_grain", true)
	for slot in 3:
		var pane := glazing.get_node("Pane%d" % slot) as MeshInstance3D
		pane.set_instance_shader_parameter(&"window_finish", 1.0)
		# Recessed jambs on the existing masonry returns. Sparse timber
		# mouldings are the near face, not boards over the pane or a new wall.
		var opening := Node3D.new()
		opening.name = "TimberWindow%d" % slot
		opening.transform = pane.transform
		opening.rotation.y += PI
		wing.add_child(opening)
		for x: float in [-1.045,1.045]:
			_trim(opening,"Jamb",Vector3(x,0,.284),Vector3(.095,1.57,.092),.011,oak)
		_trim(opening,"Head",Vector3(0,.798,.284),Vector3(2.208,.113,.106),.011,oak)
		_trim(opening,"Apron",Vector3(0,-.803,.285),Vector3(2.208,.101,.10),.011,oak)
		_trim(opening,"Sill",Vector3(0,-.753,.303),Vector3(2.229,.052,.145),.008,oak)
	var wardrobe := wing.get_node("Спальня/Шкаф/WardrobeModel")
	for item in wardrobe.find_children("*", "MeshInstance3D", true, false):
		var section := item as MeshInstance3D
		for i in section.mesh.get_surface_count():
			var src := section.get_active_material(i)
			if src and src.resource_name == "metal":
				section.set_surface_override_material(i,CAST_IRON)


static func _trim(parent: Node3D, label: String, center: Vector3, size: Vector3,
		bevel: float, finish: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.position = center
	part.mesh = FORM.bevel_box(size,bevel)
	part.material_override = finish
	parent.add_child(part,true)
	return part


static func _pipe(parent: Node3D, from: Vector3, to: Vector3) -> void:
	var fixture := MeshInstance3D.new()
	fixture.name = "WastePipe"
	var pipe := CylinderMesh.new()
	pipe.radial_segments = 8
	pipe.rings = 0
	pipe.top_radius = .022
	pipe.bottom_radius = .022
	pipe.height = from.distance_to(to)+.012
	fixture.mesh = pipe
	fixture.material_override = CAST_IRON
	fixture.position = (from+to)*.5
	fixture.quaternion = Quaternion(Vector3.UP, from.direction_to(to))
	parent.add_child(fixture,true)
