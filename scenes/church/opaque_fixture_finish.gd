@tool
extends Node3D
## Local palettes for exactly the known, formerly flat church prop surfaces.
## Never walks the level: callers pass one specific fixture or attach the
## script to an imported fixture instance. Imported materials are not changed.
const METRIC := preload("res://assets/materials/finish_library/metric_finish_relief.gdshader")
const CHURCH := preload("res://scenes/church/church_finish_catalog.gd")
const IRON := preload("res://assets/textures/psx_chapel_finish/iron.png")
const IRON_N := preload("res://assets/textures/psx_chapel_finish/iron_n.png")
const BRASS := preload("res://assets/textures/psx_chapel_finish/brass.png")
const BRASS_N := preload("res://assets/textures/psx_chapel_finish/brass_n.png")
const OAK := preload("res://assets/textures/psx_chapel_finish/oak.png")
const OAK_N := preload("res://assets/textures/psx_chapel_finish/oak_n.png")
const PARISH_OAK := preload("res://assets/textures/parish_detail_2026/parish_oak_color_rough.png")
const PARISH_OAK_N := preload("res://assets/textures/parish_detail_2026/parish_oak_normal.png")
const LINEN := preload("res://assets/textures/psx_chapel_finish/linen.png")
const LINEN_N := preload("res://assets/textures/psx_chapel_finish/linen_n.png")

const CHANDELIER := {&"iron": &"wrought", &"gold": &"brass"}
const LANTERN := {&"iron": &"weathered_iron", &"dark": &"weathered_iron", &"snow": &"frost"}
const STAND := {&"iron": &"wrought", &"linen": &"wax"}
const BENCH := {&"oak": &"parish_pew"}
const VOTIVE := {&"ashlar": &"stone", &"linen": &"flax", &"madder": &"madder"}
const FRAME := {&"surface": &"carved_oak", &"carcass": &"frame_back", &"accent": &"brass", &"dark": &"wrought"}
const ALTAR := {&"gold": &"altar_brass"}
const BELL := {&"oak": &"handled_oak"}

@export_enum("Candle stand","Bench","Votive table") var profile := 0
static var _finish_cache: Dictionary = {}


func _ready() -> void:
	match profile:
		0: apply_local(self,STAND)
		1: apply_local(self,BENCH)
		2: apply_local(self,VOTIVE)


static func apply_local(fixture: Node3D, roles: Dictionary) -> void:
	if not is_instance_valid(fixture):
		return
	var views := fixture.find_children("*","MeshInstance3D",true,false)
	if fixture is MeshInstance3D:
		views.push_front(fixture)
	for view: MeshInstance3D in views:
		if view.name == &"CandleFlames":
			continue
		for slot in view.mesh.get_surface_count() if view.mesh else 0:
			var source := view.get_active_material(slot) as BaseMaterial3D
			if source and eligible(source) and roles.has(source.resource_name):
				view.set_surface_override_material(slot, finish(roles[source.resource_name]))


static func eligible(src: BaseMaterial3D) -> bool:
	return not src.albedo_texture and not src.emission_enabled and src.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED


static func finish(role: StringName) -> Material:
	if _finish_cache.has(role):
		return _finish_cache[role]
	if role == &"frost":
		return CHURCH.frost()
	if role == &"wax":
		return CHURCH.wax()
	if role == &"stone":
		var stone := CHURCH.mineral().duplicate() as StandardMaterial3D
		stone.resource_name = "Sifted local limestone"
		stone.vertex_color_use_as_albedo = false
		stone.albedo_color = Color("#cabd9e")
		stone.uv1_scale = Vector3.ONE * 1.6
		stone.normal_scale = .19
		_finish_cache[role] = stone
		return stone
	var opt: Array
	match role:
		&"wrought": opt = [IRON,IRON_N,Color("#aaa19b"),Vector2(2.6,2.6),.84,.31,.16,false]
		&"weathered_iron": opt = [IRON,IRON_N,Color("#8a939b"),Vector2(3.2,3.2),.83,.34,.15,false]
		&"brass": opt = [BRASS,BRASS_N,Color("#bba584"),Vector2(3.4,3.4),.79,.43,.12,false]
		&"altar_brass": opt = [BRASS,BRASS_N,Color("#bd9f69"),Vector2(2.3,2.3),.76,.42,.13,false]
		&"stop_plate": opt = [BRASS,BRASS_N,Color("#7b7161"),Vector2(6.8,6.8),.92,.22,.06,false]
		&"parish_pew": opt = [PARISH_OAK,PARISH_OAK_N,Color(1.08,1.05,1.0),Vector2(.85,2.50),.61,.0,.22,true]
		&"carved_oak": opt = [PARISH_OAK,PARISH_OAK_N,Color(1.06,1.02,.96),Vector2(1.12,2.28),.66,.0,.19,true]
		&"frame_back": opt = [PARISH_OAK,PARISH_OAK_N,Color(.91,.91,.89),Vector2(.92,2.50),.93,.0,.17,true]
		&"handled_oak": opt = [PARISH_OAK,PARISH_OAK_N,Color(1.02,.94,.88),Vector2(1.8,4.0),.75,.0,.19,true]
		&"flax": opt = [LINEN,LINEN_N,Color(1.65,1.57,1.47),Vector2(5.0,5.0),.97,.0,.16,false]
		&"madder": opt = [LINEN,LINEN_N,Color(1.10,.55,.47),Vector2(4.6,4.6),.95,.0,.18,false]
		_: return CHURCH.mineral()
	var mat := ShaderMaterial.new()
	mat.resource_name = "Local PSX finish / %s" % role
	mat.shader = METRIC
	mat.set_shader_parameter(&"finish_map",opt[0])
	mat.set_shader_parameter(&"relief_map",opt[1])
	mat.set_shader_parameter(&"tint",opt[2])
	mat.set_shader_parameter(&"repeats_per_metre",opt[3])
	mat.set_shader_parameter(&"roughness_floor",opt[4])
	mat.set_shader_parameter(&"finish_metallic",opt[5])
	mat.set_shader_parameter(&"relief_strength",opt[6])
	mat.set_shader_parameter(&"wood_grain",opt[7])
	mat.set_shader_parameter(&"finish_specular", .31 if role == &"parish_pew" else (.38 if role == &"carved_oak" else (.33 if role == &"weathered_iron" else .20)))
	# The downloaded Wood058 runs vertically; this aligns it with the body's
	# panel axis on wooden frames, benches and small turned grips.
	if opt[7]:
		mat.set_shader_parameter(&"grain_axis",1)
	_finish_cache[role] = mat
	return mat

