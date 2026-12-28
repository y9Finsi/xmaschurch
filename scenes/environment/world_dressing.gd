@tool
extends Node3D
## Static dressing, partitioned by landmark and finish. Collision is authored
## only for solid landmarks; small props never catch the player or interaction ray.

const STONE := preload("res://assets/materials/chapel_stone.tres")
const PARISH_MASONRY := preload("res://assets/materials/temple_structure/masonry.tres")
const WOOD := preload("res://assets/materials/gls_wood_planks_tri.tres")
const SLATE := preload("res://assets/materials/chapel_slate.tres")
const OUTDOOR := preload("res://scenes/environment/outdoor_environment.gd")
const GLASS := preload("res://assets/materials/chapel_glass.tres")
const SANCTUARY_ANGEL := preload("res://assets/final_church_assets/stone_garden_angel.glb")
const SANCTUARY_CROSS := preload("res://assets/final_church_assets/wooden_wall_cross.glb")
const SANCTUARY_ALTAR := preload("res://assets/final_church_assets/cathedral_stone_altar_source.glb")
const PRINT_FRAME := preload("res://assets/final_church_assets/wall_artwork_panel.glb")
const LOCAL_FILL := preload("res://scenes/church/opaque_fixture_finish.gd")
const WELL := Vector3(-7.8, -0.2, 19.0)
const WELL_RADIUS := 0.94
const WELL_STONE := preload("res://assets/materials/grounds/well_limestone.tres")
const YARD_SNOW := preload("res://assets/materials/grounds/snow.tres")
const OLD_BRASS := preload("res://assets/materials/finish_library/patinated_bronze.tres")
const YARD_TIMBER := preload("res://assets/materials/grounds/yard_wood.tres")
const SMALL_FINISH := preload("res://scenes/dreams/dream_0/handcrafted_finish.gdshader")
const SMALL_MINERAL := preload("res://assets/textures/finish_library/paper.png")
const SMALL_WAX := preload("res://assets/textures/refboard_world/shower_glaze_color_roughness.png")
const WAX_RELIEF := preload("res://assets/textures/refboard_world/shower_glaze_n.png")
const MINERAL_NORMAL := preload("res://assets/textures/final_world/rectory_plaster_n.png")
const SMALL_IRON := preload("res://assets/materials/finish_library/forged_iron.tres")
const YARD_SOIL := preload("res://assets/materials/grounds/yard_soil.tres")

## Only the offline bake reads transform metadata (the Dummy renderer has no buffer).
var capture_bake_transforms := false
var _batches: Dictionary
var _zone: Node3D
var _palette := {}
var _legacy_well_visual: Node3D


func _ready() -> void:
	if not Engine.is_editor_hint() and OS.get_cmdline_user_args().has("world-before"):
		return
	_materials()
	_section("Exterior stone")
	_walls()
	_glazing()
	_section("Sanctuary")
	_sanctuary()
	_section("Grounded nave details")
	_nave()
	_section("Well")
	_well()
	var yard := get_parent().get_node_or_null("Окружение/Лес и камни")
	if yard:
		for rock in yard.find_children("Rock*","Node3D",false,false):
			for surface in rock.find_children("*","MeshInstance3D",true,false):
				surface.material_override = preload("res://assets/materials/grounds/winter_rock.tres")
	_section("Garden")
	_garden()
	_flush()
	var outdoor := OUTDOOR.new()
	outdoor.name = "Winter yard and forest"
	add_child(outdoor)


func _materials() -> void:
	for entry in [
		["ice", "8da9b7"], ["damp", "434858"], ["iron", "282a34"], ["brass", "ae8150"],
		["cloth", "6d2632"], ["linen", "ccbca3"], ["lit", "ffd199"], ["soil", "353b45"],
		["needles", "293d33"], ["needles2", "3d5142"], ["wax", "bca486"], ["berry", "8b303a"],
		["gold", "a27b57"], ["ink", "29212a"], ["stone_patch", "8f8990"],
	]:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(entry[1])
		mat.roughness = 0.86
		if entry[0] == "lit":
			mat.emission_enabled = true
			mat.emission = Color("fdb15b")
			mat.emission_energy_multiplier = 1.3
		_palette[entry[0]] = mat
	# Thin original accents remain the same geometry and colours; give the
	# visible mineral patches and candle wax a restrained finish as well.
	for finish in [["damp", SMALL_MINERAL, .09], ["stone_patch", SMALL_MINERAL, .135], ["wax", SMALL_WAX, .048]]:
		var key: String = finish[0]
		var original := _palette[key] as StandardMaterial3D
		var detail := ShaderMaterial.new()
		detail.shader = SMALL_FINISH
		detail.set_shader_parameter(&"finish_tex", finish[1])
		detail.set_shader_parameter(&"relief_tex", WAX_RELIEF if key == "wax" else MINERAL_NORMAL)
		detail.set_shader_parameter(&"base_tone", original.albedo_color)
		detail.set_shader_parameter(&"tiling", Vector2(3.8,3.8))
		detail.set_shader_parameter(&"relief", finish[2])
		detail.set_shader_parameter(&"grain", .76)
		detail.set_shader_parameter(&"matte", .92)
		_palette[key] = detail
	_palette["iron"] = SMALL_IRON


func _section(label: String) -> void:
	_flush()
	_zone = Node3D.new()
	_zone.name = label
	add_child(_zone)


func _flush() -> void:
	for key in _batches:
		var primitive: PrimitiveMesh
		match key[0]:
			"cylinder", "cone":
				var cylinder := CylinderMesh.new()
				cylinder.top_radius = 0.0 if key[0] == "cone" else 0.5
				cylinder.bottom_radius = 0.5
				cylinder.height = 1.0
				cylinder.radial_segments = 10
				cylinder.rings = 0
				primitive = cylinder
			"snowdrift":
				var snowdrift := SphereMesh.new()
				snowdrift.radial_segments = 9
				snowdrift.rings = 4
				primitive = snowdrift
			_:
				primitive = BoxMesh.new()
		primitive.material = key[1]
		var multimesh := MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_3D
		multimesh.mesh = primitive
		multimesh.instance_count = _batches[key].size()
		for i in multimesh.instance_count:
			multimesh.set_instance_transform(i, _batches[key][i])
		if capture_bake_transforms:
			multimesh.set_meta(&"bake_transforms", _batches[key])
		var model := MultiMeshInstance3D.new()
		model.multimesh = multimesh
		# Lighting reads the shapes, but no extra shadow maps for fine dressing.
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_zone.add_child(model)
	_batches.clear()


func _part(p: Vector3, size: Vector3, mat: Material, shape := "box", basis := Basis.IDENTITY) -> void:
	var key := [shape, mat]
	if not _batches.has(key):
		_batches[key] = []
	_batches[key].append(Transform3D(basis * Basis.from_scale(size), p))


func _box(p: Vector3, size: Vector3, material: Variant, turn := 0.0) -> void:
	_part(p, size, _palette[material] if material is String else material, "box", Basis(Vector3.UP, turn))


func _beam(a: Vector3, b: Vector3, width: float, material: Variant) -> void:
	var d := a.direction_to(b)
	var basis := Basis.looking_at(d, Vector3.BACK if absf(d.y) > 0.98 else Vector3.UP)
	_part((a + b) * 0.5, Vector3(width, width, a.distance_to(b)), _palette[material] if material is String else material, "box", basis)


func _solid(label: String, p: Vector3, size: Vector3, cylinder := false) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = label
	body.position = p
	_zone.add_child(body)
	var shape := CollisionShape3D.new()
	if cylinder:
		var shape_cylinder := CylinderShape3D.new()
		shape_cylinder.radius = size.x * 0.5
		shape_cylinder.height = size.y
		shape.shape = shape_cylinder
	else:
		var shape_box := BoxShape3D.new()
		shape_box.size = size
		shape.shape = shape_box
	body.add_child(shape)
	return body


func _glazing() -> void:
	var building := get_parent().get_node_or_null("Храм/Здание/Structure")
	if building == null:
		return
	for window_node in building.find_children("*", "MeshInstance3D", true, false):
		var pane := window_node as MeshInstance3D
		if pane.mesh == null or pane.mesh.get_surface_count() < 2 or pane.get_surface_override_material(1) != GLASS:
			continue
		var name_text := str(pane.name)
		var style := 0.0
		if "Nave_" in name_text:
			style = 3.0 if name_text == "Nave_W1_p45" else 1.0
		elif "Apse_1" in name_text:
			style = 2.0
		pane.set_instance_shader_parameter("window_finish", style)


func _walls() -> void:
	# Broad structural stone belongs to the same church masonry family, not
	# small-scale ashlar, roof slate or unregistered coloured patch cards.
	# One metric world chart follows the parent walls across buttress joints.
	for z: float in [-9.0, -6.0, -3.0, 3.0, 6.0]:
		for s: float in [-1.0, 1.0]:
			# The arms of the building hide alternating bays. The east return
			# and the scaffold landing deliberately stay free.
			if (s == -1.0 and absf(z) <= 3.0) or (s == 1.0 and z in [-9.0, -6.0, -3.0, 3.0]):
				continue
			var p := Vector3(s * 6.46, 1.9, z)
			_box(p, Vector3(0.84, 4.2, 0.72), PARISH_MASONRY)
			_box(Vector3(s * 6.65, 0.55, z), Vector3(1.32, 1.43, 0.88), PARISH_MASONRY)
			_box(Vector3(s * 6.55, 1.29, z), Vector3(1.15, 0.12, 0.94), YARD_SNOW)
			_box(Vector3(s * 6.47, 4.02, z), Vector3(0.89, 0.11, 0.81), YARD_SNOW)
			_solid("Buttress", p, Vector3(0.84, 4.2, 0.72))
			_solid("Buttress base", Vector3(s * 6.65, 0.55, z), Vector3(1.32, 1.43, 0.88))
			_part(Vector3(s * 6.72, -0.25, z + 0.35), Vector3(1.37, 0.36, 2.28), YARD_SNOW, "snowdrift")
	for s: float in [-1.0, 1.0]:
		_box(Vector3(s * 6.2, 0.19, -7.9 if s < 0 else 7.4), Vector3(0.22, 0.65, 7.3 if s < 0 else 8.2), PARISH_MASONRY)
		var x := s * 4.48
		for i in 4:
			_box(Vector3(x + s * i * 0.075, 1.21 + 0.04 * i, -12.145), Vector3(0.055, 0.65 - 0.13 * i, 0.023), PARISH_MASONRY)
			_box(Vector3(x + s * (0.38 + i * 0.22), 0.52 + 0.13 * (i % 2), -12.156), Vector3(0.21, 0.105, 0.026), PARISH_MASONRY, s * 0.012)
	_beam(Vector3(-6.6, 5.77, 11.36), Vector3(-6.6, 0.26, 11.36), 0.108, "iron")
	_beam(Vector3(-6.6, 0.26, 11.36), Vector3(-7.02, -0.02, 11.36), 0.108, "iron")
	for i in 4:
		_box(Vector3(-6.353, 0.9 + i * 1.38, 11.36), Vector3(0.475, 0.07, 0.145), "iron")


func _sanctuary() -> void:
	var z := -10.03
	var altar := _prop(_zone, SANCTUARY_ALTAR, "Limestone altar", Vector3(0, .22, z), Vector3(.79, .705, .67))
	# Reapply the level's stone to the downloaded altar body; its profile,
	# cloth and metalwork still come from the CC0 model.
	LOCAL_FILL.apply_local(altar,LOCAL_FILL.ALTAR)
	var altar_stone := altar.find_child("*altar*0", true, false) as MeshInstance3D
	if altar_stone and altar_stone.mesh:
		altar_stone.set_surface_override_material(0, STONE)
	_solid("Altar", Vector3(0, .699, z), Vector3(1.975, .958, .938))
	var assemblage := Node3D.new()
	assemblage.name = "Sanctuary angel with cross"
	_zone.add_child(assemblage)
	assemblage.position = Vector3(-.075, 1.178, z)
	var angel := _prop(assemblage, SANCTUARY_ANGEL, "Stone garden angel", Vector3(-.04, .598, -.012), Vector3.ONE * .630)
	_tinted_prop(angel,Color(1.05, 1.03, .98, 1.0))
	var cross := _prop(assemblage, SANCTUARY_CROSS, "Weathered Latin cross", Vector3(.220, .478, .099), Vector3(.39, .46, .43))
	cross.rotation = Vector3(deg_to_rad(-6), deg_to_rad(-13), deg_to_rad(7))
	_tinted_prop(cross,Color(.70,.74,.78,1.0))


func _tinted_prop(prop: Node3D, tint: Color) -> void:
	for child in prop.find_children("*", "MeshInstance3D", true, false):
		var art := child as MeshInstance3D
		if not art.mesh:
			continue
		for i in art.mesh.get_surface_count():
			var source := art.get_active_material(i) as BaseMaterial3D
			if source:
				var finish := source.duplicate() as BaseMaterial3D
				finish.albedo_color *= tint
				art.set_surface_override_material(i,finish)


func _prop(parent: Node3D, packed: PackedScene, label: String, at: Vector3, stretch: Vector3) -> Node3D:
	var prop := packed.instantiate() as Node3D
	prop.name = label
	parent.add_child(prop)
	prop.position = at
	prop.scale = stretch
	var meshes := prop.find_children("*", "MeshInstance3D", true, false)
	if prop is MeshInstance3D:
		meshes.push_front(prop)
	for view: MeshInstance3D in meshes:
		if not view.mesh:
			continue
		for i in view.mesh.get_surface_count():
			var source := view.get_active_material(i) as BaseMaterial3D
			if source:
				var matte := source.duplicate() as BaseMaterial3D
				matte.roughness = maxf(.83, source.roughness)
				matte.metallic_specular = .24
				matte.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
				view.set_surface_override_material(i, matte)
	return prop



func _candle(p: Vector3, h: float, lit: bool) -> void:
	_part(p + Vector3.UP * 0.02, Vector3(0.17, 0.039, 0.17), OLD_BRASS, "cylinder")
	_part(p + Vector3.UP * (h * 0.5 + 0.04), Vector3(0.077, h, 0.077), _palette["wax"], "cylinder")
	_part(p + Vector3.UP * (h + 0.067), Vector3(0.038, 0.076, 0.038) if lit else Vector3(0.012, 0.032, 0.012), _palette["lit" if lit else "iron"], "cone")


func _nave() -> void:
	# The solid east wall was measured at X=5.870 in Godot. The rear of each
	# wooden frame meets that wall; glazing, arches and door swings stay clear.
	_install_print("Angel with palm", "res://assets/world_rework_art/art_pass/angel_palm.png", Vector3(5.85, 1.74, -3.78), Vector2(0.57, 0.78))
	_install_print("Angel indicates a cross", "res://assets/world_rework_art/art_pass/angel_cross.png", Vector3(5.85, 1.87, -2.20), Vector2(0.75, 1.04))


func _install_print(label: String, path: String, p: Vector3, size: Vector2) -> void:
	if not ResourceLoader.exists(path, "Texture2D"):
		return
	var texture := load(path) as Texture2D
	if not texture:
		return
	var frame := Node3D.new()
	frame.name = label
	_zone.add_child(frame)
	frame.position = p
	frame.rotation.y = -PI * 0.5
	var oak_frame := _prop(frame, PRINT_FRAME, "Oak frame", Vector3(0, -size.y * .5, 0), Vector3(size.x, size.y/.72, .9))
	LOCAL_FILL.apply_local(oak_frame,LOCAL_FILL.FRAME)
	var paper := StandardMaterial3D.new()
	paper.albedo_texture = texture
	paper.albedo_color = Color("d0c5ae")
	paper.roughness = 0.95
	paper.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	var quad := QuadMesh.new()
	quad.size = size - Vector2(0.080, 0.089)
	quad.material = paper
	var print_mesh := MeshInstance3D.new()
	print_mesh.name = "Recessed paper"
	print_mesh.mesh = quad
	print_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	frame.add_child(print_mesh)
	print_mesh.position.z = 0.052



func _well() -> void:
	# Staggered wedge blocks: no rectangular gaps or snow floating above an
	# off-angle box. One surface for the ring, original hit/AI shape unchanged.
	var masonry := SurfaceTool.new()
	masonry.begin(Mesh.PRIMITIVE_TRIANGLES)
	masonry.set_material(WELL_STONE)
	for course in 4:
		for i in 12:
			var a := TAU * (i + 0.5 * (course % 2)) / 12.0
			var width := TAU / 24.0 - (0.014 + 0.006 * sin(i * 5.3 + course))
			var ring := 0.907 + 0.009 * cos(i * 4.73 + course * 2.0) + (0.024 if course == 3 else 0.0)
			var y := 0.012 + course * 0.216 + 0.006 * sin(float(i * 3 + course))
			var foot: Array[Vector3] = []
			for spec: Vector2 in [Vector2(a - width, ring), Vector2(a + width, ring), Vector2(a + width, 0.68), Vector2(a - width, 0.68)]:
				foot.append(WELL + Vector3(sin(spec.x) * spec.y, y, cos(spec.x) * spec.y))
			var center: Vector3 = (foot[0] + foot[1] + foot[2] + foot[3]) * 0.25
			var upper: Array[Vector3] = []
			var rim: Array[Vector3] = []
			for k in 4:
				rim.append(foot[k] + Vector3.UP * (0.189 + 0.007 * sin(float(i * 2 + k))))
				upper.append(foot[k].lerp(center, 0.13) + Vector3.UP * (0.214 + 0.006 * sin(float(i * 2 + k))))
			for k in 4:
				var n := (k + 1) % 4
				var outward := center.direction_to((foot[k] + foot[n]) * 0.5)
				_stone_face(masonry, foot[k], foot[n], rim[n], rim[k], outward)
				_stone_face(masonry, rim[k], rim[n], upper[n], upper[k], (outward + Vector3.UP).normalized())
			_stone_face(masonry, upper[0], upper[1], upper[2], upper[3], Vector3.UP)
	var wall := MeshInstance3D.new()
	wall.name = "Staggered beveled masonry"
	masonry.generate_tangents()
	wall.mesh = masonry.commit()
	_zone.add_child(wall)
	var timber := WOOD.duplicate() as StandardMaterial3D
	timber.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	timber.albedo_color = Color("#bab4ab")
	timber.normal_scale = .31
	timber.roughness = .95
	# Shingles and timber are illuminated by the existing environment.
	timber.emission_enabled = false
	# A recessed continuous core catches light between the wedge units
	# as dark mortar, never as a hole through the ring. It is visual only.
	var mortar := SurfaceTool.new()
	mortar.begin(Mesh.PRIMITIVE_TRIANGLES)
	mortar.set_material(YARD_SOIL)
	for i in 24:
		var a := TAU * i / 24.0
		var b := TAU * (i + 1) / 24.0
		var r0 := Vector3(sin(a),0,cos(a))
		var r1 := Vector3(sin(b),0,cos(b))
		var mid := (r0+r1).normalized()
		for r: float in [.72,.84]:
			var p0 := WELL + r0*r + Vector3.UP*.022
			var p1 := WELL + r1*r + Vector3.UP*.022
			_stone_face(mortar,p0,p1,p1+Vector3.UP*.79,p0+Vector3.UP*.79,mid if r>.8 else -mid)
	var seams := MeshInstance3D.new()
	seams.name = "Recessed dark joints inside well"
	seams.mesh = mortar.commit()
	seams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_zone.add_child(seams)
	# The legacy shallow floor and short dummy gear are a single switchable visual.
	_flush()
	var masonry_zone := _zone
	var day_other := Node3D.new()
	day_other.name = "Traditional shallow well dressing"
	masonry_zone.add_child(day_other)
	_zone = day_other
	_part(WELL + Vector3.UP * 0.31, Vector3(1.51, 0.08, 1.51), YARD_SOIL, "cylinder")
	_beam(WELL + Vector3(0.13, 1.61, 0), WELL + Vector3(0.13, 0.75, 0), 0.021, YARD_TIMBER)
	_part(WELL + Vector3(0.13, 0.65, 0), Vector3(0.25, 0.21, 0.25), timber, "cylinder")
	_flush()
	_zone = masonry_zone
	if not Engine.is_editor_hint():
		_legacy_well_visual = day_other
		add_to_group(&"shared_well_dressing")
		_sync_well_visual()
	for s: float in [-1.0, 1.0]:
		_box(WELL + Vector3(s * 0.82, 1.55, 0), Vector3(0.12, 2.25, 0.14), timber)
		_beam(WELL + Vector3(s * 0.82, 1.96, 0), WELL + Vector3(s * 0.51, 2.46, 0), 0.09, timber)
		_part(WELL + Vector3(0, 2.56, s * 0.37), Vector3(2.02, 0.085, 0.88), SLATE, "box", Basis(Vector3.RIGHT, s * 0.45))
		_part(WELL + Vector3(0, 2.61, s * 0.397), Vector3(1.87, 0.048, 0.62), YARD_SNOW, "box", Basis(Vector3.RIGHT, s * 0.45))
	_beam(WELL + Vector3(-0.81, 1.62, 0), WELL + Vector3(0.91, 1.62, 0), 0.09, timber)
	var solid := _solid("Well collider", WELL + Vector3.UP * 0.44, Vector3(WELL_RADIUS * 2.0, 0.88, WELL_RADIUS * 2.0), true)
	solid.add_to_group("finale_well")
	solid.set_meta("radius", WELL_RADIUS)


func _sync_well_visual() -> void:
	if not is_instance_valid(_legacy_well_visual) or not is_inside_tree():
		return
	# The family scene brings the interactive well in after breakfast, not
	# at the day boundary. Never show dummy gear together with a real shaft.
	var world := get_parent()
	for well in get_tree().get_nodes_in_group(&"interactive_well_art"):
		if well is Node3D and world.is_ancestor_of(well) and well.is_visible_in_tree():
			_legacy_well_visual.hide()
			return
	_legacy_well_visual.show()


func _stone_face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outside: Vector3) -> void:
	var reverse := (b - a).cross(c - a).dot(outside) > 0
	var along := a.direction_to(b)
	var normal := (b - a).cross(d - a).normalized()
	var across := normal.cross(along)
	for triangle in [[a, c, b], [a, d, c]] if reverse else [[a, b, c], [a, c, d]]:
		for point: Vector3 in triangle:
			var delta := point - a
			st.set_normal(outside)
			st.set_uv(Vector2(delta.dot(along), delta.dot(across)) * 2.15)
			st.add_vertex(point)


func _garden() -> void:
	for z in [-6.,-17.]:
		var seat := Vector3(-18,.25,z)
		_box(seat,Vector3(.56,.09,2.35),YARD_TIMBER)
		_box(seat+Vector3.UP*.06,Vector3(.55,.035,2.3),YARD_SNOW)
		_box(seat+Vector3(-.26,.32,0),Vector3(.08,.27,2.35),YARD_TIMBER)
		for side in [-.9,.9]:
			_box(seat+Vector3(0,-.24,side),Vector3(.42,.44,.15),STONE)
			_box(seat+Vector3(-.26,.18,side),Vector3(.085,.45,.09),YARD_TIMBER)
		_solid("Garden bench",seat+Vector3.UP*.02,Vector3(.56,.95,2.35))
	_box(Vector3(-18,.87,-11.5),Vector3(.17,2.16,.17),YARD_TIMBER)
	_box(Vector3(-18,1.38,-11.5),Vector3(.17,.15,1.24),YARD_TIMBER)
	_solid("Wayside cross",Vector3(-18,.87,-11.5),Vector3(.17,2.16,.17))
	for offset in [-.24,.03,.29]:
		_candle(Vector3(-17.64,-.18,-11.5+offset),.16+offset*.22,true)
