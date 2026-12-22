extends Node3D
## Permanent kitchen fittings. The morning sequence only owns breakfast and the cook.
const STOVE_CAST_IRON := preload("res://assets/materials/interior_prop_fits/stove_cast_iron.tres")
const STOVE_LATCH_BRONZE := preload("res://assets/materials/interior_prop_fits/stove_latch_bronze.tres")
const OAK := preload("res://assets/textures/psx_chapel_finish/oak.png")
const LINEN := preload("res://assets/textures/psx_chapel_finish/linen.png")
const CHURCH_BRICK := preload("res://assets/materials/gls_wall_brick_tri.tres")
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const METAL := preload("res://assets/textures/psx_chapel_finish/iron.png")
const BRASS := preload("res://assets/textures/psx_chapel_finish/brass.png")
const CERAMIC := preload("res://assets/textures/refboard_world/shower_glaze_color_roughness.png")
const NORMALS := {
	CERAMIC: preload("res://assets/textures/refboard_world/shower_glaze_n.png"),
	OAK: preload("res://assets/textures/psx_chapel_finish/oak_n.png"),
	LINEN: preload("res://assets/textures/psx_chapel_finish/linen_n.png"),
	METAL: preload("res://assets/textures/psx_chapel_finish/iron_n.png"),
	BRASS: preload("res://assets/textures/psx_chapel_finish/brass_n.png"),
}
# Punga, PSX Kitchen Pack, Cabinets.png (https://punga9.itch.io/psx-kitchen-pack)
const FRONTS := preload("res://scenes/living_wing/day1_kitchen_v2/punga_cabinets.png")
var _materials := {}


func _ready() -> void:
	_finish("oak", OAK, "f1e4d0")
	_finish("walnut", OAK, "b09b82")
	_finish("green", OAK, "aca393")
	_finish("edge", OAK, "c6b694")
	_finish("tin", METAL, "f6f6ed")
	_finish("enamel", CERAMIC, "e1e0c8")
	_finish("porcelain_rim", CERAMIC, "d5d3b8")
	_finish("brushed_fitting", METAL, "d6d8d4")
	_finish("iron", METAL, "928c83")
	_finish("brass", BRASS, "cfba98")
	_finish("linen", LINEN, "eee4ce")
	_finish("stripe", LINEN, "904039")
	_finish("shade", LINEN, "ffcf88")
	_materials.shade.emission_enabled = true
	_materials.shade.emission = Color("e39c57")
	var front := ShaderMaterial.new()
	front.resource_name = "Cabinet front / registered painted timber"
	front.shader = preload("res://scenes/living_wing/day1_kitchen_v2/cabinet_painted_wood.gdshader")
	front.set_shader_parameter(&"front_atlas", FRONTS)
	front.set_shader_parameter(&"stain", Color("ad9e8d"))
	front.set_shader_parameter(&"paint_normal", preload("res://assets/textures/night_art/julio_paint_n.png"))
	front.set_shader_parameter(&"paint_roughness", preload("res://assets/textures/night_art/julio_paint_r.png"))
	_materials.front = front
	_shell()
	_dining()
	_counter()
	_sink()
	_hood()
	_window()
	_finish_stove()


func _finish_stove() -> void:
	# This imported cooker has no UVs. Project matching relief onto only its
	# bare cast body and latch; the dish/glass/steam materials aren't involved.
	for child in $Stove.find_children("*", "MeshInstance3D", true, false):
		var renderable := child as MeshInstance3D
		if not renderable.mesh:
			continue
		for surface in renderable.mesh.get_surface_count():
			var authored := renderable.mesh.surface_get_material(surface)
			if not authored:
				continue
			match authored.resource_name:
				"iron":
					renderable.set_surface_override_material(surface, STOVE_CAST_IRON)
				"brass":
					renderable.set_surface_override_material(surface, STOVE_LATCH_BRONZE)


func _finish(key: String, texture: Texture2D, tint: String) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = texture
	m.albedo_color = Color(tint)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC if key in ["porcelain_rim", "brushed_fitting", "oak", "walnut"] else BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	m.roughness = .90 if texture == CERAMIC else .91
	m.metallic_specular = .24
	if NORMALS.has(texture):
		m.normal_enabled = true
		m.normal_texture = NORMALS[texture]
		m.normal_scale = .13 if texture == LINEN else (.17 if texture == CERAMIC else .21)
		m.roughness_texture = texture
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
		if texture == BRASS or texture == METAL:
			m.metallic = .32
			m.normal_scale = .23
	# Replace the previous same-matte look only on physical touch/use stock.
	match key:
		"porcelain_rim":
			m.roughness = .73
			m.metallic_specular = .49
			m.normal_scale = .08
		"brushed_fitting":
			m.roughness = .57
			m.metallic = .84
			m.metallic_specular = .43
			m.normal_scale = .11
		"oak":
			m.roughness = .69
			m.metallic_specular = .38
		"walnut":
			m.roughness = .85
			m.metallic_specular = .28
	_materials[key] = m


func _part(root: Node3D, label: String, at: Vector3, mesh: Mesh, finish: String) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.material_override = _materials[finish]
	item.position = at
	root.add_child(item, true)
	return item


func _box(root: Node3D, label: String, at: Vector3, size: Vector3, finish: String) -> MeshInstance3D:
	if finish == "brick" or _materials[finish] is ShaderMaterial:
		var flat := BoxMesh.new()
		flat.size = size
		return _part(root, label, at, flat, finish)
	var edge := minf(.004, size[size.min_axis_index()] * .12)
	# A single solid with a narrow chamfer. Give the long axis the V direction
	# of the oak scan, including on end caps, legs and diagonal braces.
	var source := FORM.bevel_box(size, edge)
	var arrays := source.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var grain := Vector3.ZERO
	grain[size.max_axis_index()] = 1.0
	var span := .66 if _materials[finish].albedo_texture == LINEN else 1.15
	var offset := Vector2(at.x + at.y * .37, at.z + at.y * .17)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in vertices.size():
		var n := normals[i].normalized()
		var along := grain.slide(n)
		if along.length_squared() < .001:
			along = Vector3.RIGHT if absf(n.x) < .5 else Vector3.BACK
		along = along.normalized()
		var across := n.cross(along)
		var point := vertices[i]
		st.set_uv((Vector2(point.dot(across),point.dot(along)) + offset) / span)
		st.set_normal(n)
		st.add_vertex(point)
	st.generate_tangents()
	st.index()
	return _part(root, label, at, st.commit(), finish)


func _round(root: Node3D, label: String, at: Vector3, height: float, bottom: float, top: float, finish: String) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.height = height
	mesh.bottom_radius = bottom
	mesh.top_radius = top
	mesh.radial_segments = 12
	mesh.rings = 0
	return _part(root, label, at, mesh, finish)


func _dining() -> void:
	var t := $DiningTable
	# Breadboard ends, four long boards and pegged trestles. Top at 0.830.
	for i in 4:
		var board := _box(t,"Board",Vector3(0,.805,(i-1.5)*.1875),Vector3(1.14,.05,.1865),"oak")
		if i % 2:
			board.rotation.y = PI
	for side in [-1,1]:
		_box(t,"EndCap",Vector3(.5975*side,.805,0),Vector3(.055,.05,.75),"walnut")
		_box(t,"Apron",Vector3(0,.742,.312*side),Vector3(1.12,.076,.04),"green")
		var x: float = side*.454
		_box(t,"Shoe",Vector3(x,.087,0),Vector3(.109,.08,.626),"green")
		_box(t,"Rail",Vector3(x,.731,0),Vector3(.104,.098,.58),"green")
		_box(t,"Post",Vector3(x,.404,0),Vector3(.096,.554,.125),"green")
		_box(t,"Key",Vector3(x+side*.073,.258,0),Vector3(.018,.128,.043),"walnut")
		for end in [-1,1]:
			_box(t,"Foot",Vector3(x,.034,.244*end),Vector3(.105,.026,.103),"walnut")
			_box(t,"Knee",Vector3(x,.59,.131*end),Vector3(.067,.27,.065),"green").rotation.x = end*.75
	_box(t,"Stretcher",Vector3(0,.251,0),Vector3(1.104,.072,.064),"oak")
	# Narrow woven runner clear of every dish and the interaction ray.
	_box(t,"Runner",Vector3(0,.831,-.305),Vector3(1.254,.002,.129),"linen")
	for z in [-.35,-.34,-.269,-.259]:
		_box(t,"Weave",Vector3(0,.8323,z),Vector3(1.254,.0005,.004),"stripe")
	for side in [-1,1]:
		_box(t,"Hem",Vector3(side*.627,.761,-.305),Vector3(.003,.14,.129),"linen")


func _counter() -> void:
	var c := $Worktop
	_box(c,"Plinth",Vector3(0,.075,0),Vector3(1.82,.11,.72),"iron")
	_box(c,"Dresser",Vector3(0,.441,-.016),Vector3(1.864,.622,.83),"walnut")
	_box(c,"Block",Vector3(0,.776,0),Vector3(1.9,.048,.9),"oak")
	for x in [-.464,.464]:
		var face := QuadMesh.new()
		face.size = Vector2(.914,.603)
		_part(c,"PanelDoors",Vector3(x,.44,.401),face,"front")
	_box(c,"Landing",Vector3(1.128,.395,-.06),Vector3(.337,.73,.68),"green")
	_box(c,"Stone",Vector3(1.128,.777,-.06),Vector3(.343,.034,.696),"tin")
	for y in [.19,.409,.632]:
		_box(c,"Drawer",Vector3(1.128,y,.292),Vector3(.314,.187,.023),"edge")
		_box(c,"Handle",Vector3(1.128,y,.321),Vector3(.112,.019,.035),"brass")


func _sink() -> void:
	var s := $Sink
	_box(s,"Carcass",Vector3(0,.389,0),Vector3(1.02,.727,.741),"green")
	for x in [-.247,.247]:
		_box(s,"Door",Vector3(x,.381,.38),Vector3(.481,.598,.026),"edge")
		_box(s,"Inset",Vector3(x,.381,.396),Vector3(.403,.51,.009),"green")
		_round(s,"Knob",Vector3(x*.32,.594,.416),.03,.017,.015,"brass").rotation.x = PI/2
	_box(s,"Basin",Vector3(0,.759,0),Vector3(1.04,.02,.774),"tin")
	for side in [-1,1]:
		_box(s,"Rim",Vector3(0,.798,.328*side),Vector3(1.044,.09,.12),"porcelain_rim")
		_box(s,"Lip",Vector3(.44*side,.798,0),Vector3(.164,.09,.536),"porcelain_rim")
	_round(s,"Drain",Vector3(0,.771,0),.003,.046,.046,"iron")
	_round(s,"Tap",Vector3(0,.978,-.32),.27,.022,.017,"brushed_fitting")
	_round(s,"Spout",Vector3(0,1.11,-.2),.265,.017,.017,"brushed_fitting").rotation.x = PI/2
	_round(s,"Nozzle",Vector3(0,1.087,-.076),.055,.02,.018,"brushed_fitting")
	for x in [-.139,.139]:
		_round(s,"Valve",Vector3(x,.878,-.32),.07,.023,.018,"brushed_fitting")
		_box(s,"Cross",Vector3(x,.916,-.32),Vector3(.09,.016,.017),"brass")
	_box(s,"Ledge",Vector3(0,1.534,-.272),Vector3(1.051,.044,.267),"oak")
	for i in 3:
		var x := -.32+i*.225
		_round(s,"Crock",Vector3(x,1.655,-.26),.195,.072,.083,"enamel")
		_round(s,"Band",Vector3(x,1.713,-.26),.017,.084,.084,"green")
		_round(s,"Lid",Vector3(x,1.77,-.26),.035,.089,.06,"walnut")


func _hood() -> void:
	var h := $Canopy
	_box(h,"Flue",Vector3(0,2.884,-.19),Vector3(.318,1.08,.319),"iron")
	_box(h,"Skirt",Vector3(0,2.074,0),Vector3(.877,.131,.753),"green")
	_box(h,"Trim",Vector3(0,2.018,0),Vector3(.89,.029,.761),"brass")
	_box(h,"Underside",Vector3(0,2.001,.249),Vector3(.56,.012,.119),"shade")
	var taper := PrismMesh.new()
	taper.size = Vector3(.856,.368,.72)
	taper.left_to_right = .5
	_part(h,"Hood",Vector3(0,2.321,0),taper,"tin")
	_box(h,"Collar",Vector3(0,2.439,-.19),Vector3(.408,.091,.345),"iron")


func _window() -> void:
	var w := $Window
	_box(w,"Sill",Vector3(.008,1.024,0),Vector3(.277,.056,2.46),"walnut")
	_round(w,"HerbPot",Vector3(-.035,1.14,.885),.176,.072,.103,"stripe")
	_round(w,"Lip",Vector3(-.035,1.224,.885),.032,.11,.11,"stripe")
	_round(w,"Soil",Vector3(-.035,1.241,.885),.008,.096,.096,"iron")
	for i in 13:
		var angle := i*2.4
		var leaf := _round(w,"Chives",Vector3(-.035+.054*cos(angle),1.321,.885+.054*sin(angle)),.225+.068*sin(i),.009,.001,"edge")
		leaf.rotation = Vector3(.38*sin(angle),0,-.38*cos(angle))


func _shell() -> void:
	var wall := Node3D.new()
	wall.name = "Lining"
	add_child(wall)
	# Match EastWing's original world-space bond, scale and normal texture.
	var brick := CHURCH_BRICK.duplicate() as StandardMaterial3D
	brick.albedo_color = Color(1.03,.935,.84)
	brick.normal_scale = .51
	brick.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	brick.metallic_specular = .29
	brick.roughness = 1.0
	brick.roughness_texture = preload("res://assets/LoafbrrAssets/GothicLikeStructures/textures/Wall_Brick_A/Wall_Brick_A_ORM_1k.png")
	brick.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	_materials["brick"] = brick
	var clinker := ShaderMaterial.new()
	clinker.shader = preload("res://scenes/living_wing/day1_kitchen_v2/masonry.gdshader")
	clinker.set_shader_parameter("glazed",false)
	clinker.set_shader_parameter(&"fired_surface", preload("res://assets/textures/night_art/julio_clinker_surface.png"))
	clinker.set_shader_parameter(&"fired_normal", preload("res://assets/textures/night_art/julio_clinker_n.png"))
	_materials["clinker"] = clinker
	var tile := ShaderMaterial.new()
	tile.shader = preload("res://assets/materials/refboard_b4/kitchen_glaze.gdshader")
	tile.set_shader_parameter("glaze_map", CERAMIC)
	tile.set_shader_parameter("glaze_relief", NORMALS[CERAMIC])
	_materials["tile"] = tile
	# Inside faces only. The original CSG floor top and collision stay at y=.02.
	_box(wall,"Floor",Vector3(11.985,.021,-.015),Vector3(5.77,.006,5.77),"clinker")
	_box(wall,"Threshold",Vector3(9.124,.025,0),Vector3(.047,.008,1.31),"brass")
	_box(wall,"North",Vector3(11.985,1.70,-2.897),Vector3(5.77,3.38,.011),"brick")
	_box(wall,"Splash",Vector3(12.2,1.224,-2.878),Vector3(4.25,.92,.026),"tile")
	_box(wall,"Cap",Vector3(12.2,1.691,-2.865),Vector3(4.26,.018,.044),"green")
	for sign_x in [-1,1]:
		_box(wall,"SouthPier",Vector3(12+sign_x*1.94,1.70,2.866),Vector3(1.88,3.38,.012),"brick")
		_box(wall,"EastPier",Vector3(14.865,1.70,sign_x*1.94),Vector3(.012,3.38,1.88),"brick")
		_box(wall,"DoorPier",Vector3(9.105,1.70,sign_x*1.77),Vector3(.012,3.38,2.22),"brick")
		_box(wall,"Skirting",Vector3(9.127,.086,sign_x*1.79),Vector3(.035,.135,2.16),"walnut")
	_box(wall,"Lintel",Vector3(9.105,2.94,0),Vector3(.012,.88,1.32),"brick")
	for opening in [Vector2(.55,1.1),Vector2(2.99,.78)]:
		_box(wall,"South",Vector3(12,opening.x,2.866),Vector3(2,opening.y,.012),"brick")
		_box(wall,"East",Vector3(14.865,opening.x,0),Vector3(.012,opening.y,2),"brick")
	for z in [-2.875,2.845]:
		_box(wall,"Skirting",Vector3(11.985,.086,z),Vector3(5.70,.135,.034),"walnut")
	_box(wall,"Skirting",Vector3(14.842,.086,0),Vector3(.032,.135,5.68),"walnut")
	# Return the timber surrounds over the pale ends of the existing window reveals.
	for y in [1.061,2.634]:
		_box(wall,"EastCasing",Vector3(14.803,y,0),Vector3(.109,.108,2.32),"walnut")
		_box(wall,"SouthCasing",Vector3(12,y,2.803),Vector3(2.32,.108,.109),"walnut")

	# Tie the west jamb and ceiling into the same timber frame as the corridor.
	for z in [-2.842,2.812]:
		_box(wall,"Cornice",Vector3(11.985,3.294,z),Vector3(5.75,.17,.105),"walnut")
		_box(wall,"Bead",Vector3(11.985,3.217,z),Vector3(5.75,.029,.124),"oak")
	for x in [9.163,14.806]:
		_box(wall,"Cornice",Vector3(x,3.294,-.015),Vector3(.105,.17,5.54),"walnut")
		_box(wall,"Bead",Vector3(x,3.217,-.015),Vector3(.124,.029,5.54),"oak")
	for z in [-.729,.729]:
		_box(wall,"Jamb",Vector3(9.149,1.276,z),Vector3(.075,2.52,.122),"walnut")
	_box(wall,"Head",Vector3(9.154,2.589,0),Vector3(.086,.147,1.681),"walnut")
	_box(wall,"LintelBead",Vector3(9.166,2.667,0),Vector3(.119,.026,1.74),"oak")
