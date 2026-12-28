@tool
extends Node3D

# Visual furniture batches anchored to the unchanged collision shapes.
const FINISH := preload("res://scenes/church/church_finish_catalog.gd")
const LOCAL_FILL := preload("res://scenes/church/opaque_fixture_finish.gd")
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const OAK := preload("res://assets/materials/temple_structure/parish_organ_oak.tres")
const EDGE := preload("res://assets/materials/temple_structure/parish_organ_edge.tres")
const EBONY_WOOD := preload("res://assets/materials/finish_library/cabinet_ebonized.tres")
const BRASS := preload("res://assets/materials/finish_library/patinated_bronze.tres")
const PIPE_FINISH := preload("res://assets/shaders/organ_pipe_finish.gdshader")
const PIPE_TIN := preload("res://assets/textures/finish_library/tin.png")
const PIPE_RELIEF := preload("res://assets/textures/final_world/tin_n.png")
const LABEL_TYPE := preload("res://assets/ui/fonts/Inter.ttf")
const PIPE_TONES := [Color("#bfb6a4"), Color("#aeb1aa"), Color("#89958f")]
const STOP_ROWS := ["8′    4′    2′", "8′    4′    2′", "16′   8′   4′"]
const PAPER := preload("res://assets/materials/finish_library/aged_paper.tres")

var ebony := FINISH.blackened_liner()
var ivory := FINISH.keys(false)
var ivory_shade := FINISH.keys(true)
var blackwood := FINISH.black_keys()
var fire := _finish("fff0a3", 0.68)
var _parts: Dictionary = {}
var _pipe_finishes: Array[ShaderMaterial] = []
var _plate := LOCAL_FILL.finish(&"stop_plate")
@export_enum("Трубы", "Пульт", "Скамья", "Стол") var piece := 0


func _finish(html: String, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(html)
	mat.roughness = roughness
	return mat


func _ready() -> void:
	fire.emission_enabled = true
	fire.emission = Color(1, 0.52, 0.1)
	fire.emission_energy_multiplier = 5.0
	position.y = -(get_parent() as CollisionShape3D).shape.size.y * 0.5
	match piece:
		0:
			for family in PIPE_TONES.size():
				_pipe_finishes.append(_pipe_surface(family))
			_facade()
		1: _console()
		2: _bench()
		3: _table()
	_flush()


func _part(mat: Material, pos: Vector3, size: Vector3, profile := "edge", angle := Vector3.ZERO) -> void:
	var key := [mat, profile]
	if not _parts.has(key):
		_parts[key] = []
	var matrix := Basis.from_euler(angle) * Basis.from_scale(size)
	_parts[key].append(Transform3D(matrix, pos))


func _flush() -> void:
	var forms: Dictionary = {}
	for key in _parts:
		var kind: String = key[1]
		if not forms.has(kind):
			if kind.begins_with("pipe"):
				forms[kind] = FORM.organ_pipe(int(kind.right(1)))
			elif kind == "disc" or kind == "knob":
				var lathe := CylinderMesh.new()
				lathe.radial_segments = 12
				lathe.rings = 0
				lathe.height = 1.0
				lathe.top_radius = .50
				lathe.bottom_radius = .41 if kind == "knob" else .50
				forms[kind] = lathe
			elif kind == "plain":
				forms[kind] = BoxMesh.new()
			else:
				forms[kind] = FORM.bevel_box(Vector3.ONE, .08 if kind == "edge" else .12)
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = forms[kind]
		batch.instance_count = _parts[key].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i, _parts[key][i])
		var model := MultiMeshInstance3D.new()
		model.multimesh = batch
		model.material_override = key[0]
		add_child(model)
	_parts.clear()


func _pipe_surface(family: int) -> ShaderMaterial:
	var surface := ShaderMaterial.new()
	surface.shader = PIPE_FINISH
	surface.set_shader_parameter(&"pigment", PIPE_TIN)
	surface.set_shader_parameter(&"relief_map", PIPE_RELIEF)
	surface.set_shader_parameter(&"tone", PIPE_TONES[family])
	surface.set_shader_parameter(&"oxidation", [.34,.54,.72][family])
	surface.set_shader_parameter(&"mouth", [.21,.15,.11][family])
	return surface


func _tube(x: float, bottom: float, z: float, h: float, d: float, family: int) -> void:
	var k := 0 if h < 1.5 else (1 if h < 4.3 else 2)
	_part(_pipe_finishes[family], Vector3(x,bottom+h*.5,z), Vector3(d,h,d), "pipe"+str(k))
	_part(BRASS, Vector3(x,bottom+.05,z), Vector3(d*1.06,.046,d*1.06), "disc")
	# The cavity gets a blackened liner recessed behind the opening.
	var opening := .21 if k == 0 else (.15 if k == 1 else .11)
	_part(ebony, Vector3(x,bottom+h*opening,z+d*.27),Vector3(d*.34,h*.15,d*.06),"plain")


func _facade() -> void:
	_part(EBONY_WOOD, Vector3(0,.68,-.03),Vector3(8.08,1.29,.40),"plain")
	for y in [.10,1.28]:
		_part(EDGE,Vector3(0,y,0),Vector3(8.24,.15,.54))
	for i in range(-8,9):
		var x := i*.47
		_part(OAK,Vector3(x,.68,.226),Vector3(.419,.99,.045))
		_part(EDGE,Vector3(x,.68,.253),Vector3(.361,.819,.042))
	for i in range(-12,13):
		var h := .69 + .008*i*i
		_tube(.13*i,1.36,0.0,h,.114,0)
	for side: float in [-1.0,1.0]:
		var x := side*2.88
		_part(OAK,Vector3(x,1.51,-.13),Vector3(2.38,.34,.37))
		_part(EDGE,Vector3(x,1.69,0),Vector3(2.45,.14,.55))
		for i in 12:
			var px := side*(1.835 + i*.19)
			var h := 2.57+i*.385
			var d := .129+i*.0042
			_part(EBONY_WOOD,Vector3(px,1.72+h*.5,-.116),Vector3(.198,h,.142),"plain")
			_tube(px,1.74,.06,h,d,1 if i < 6 else 2)
			_part(EDGE,Vector3(px,1.85+h,-.005),Vector3(.206,.16,.47))
		for edge: float in [-1.0,1.0]:
			var height := 4.55 if edge < 0 else 8.75
			var post := x+side*edge*1.19
			_part(OAK,Vector3(post,height*.5,-.02),Vector3(.14,height,.45))
			_part(EDGE,Vector3(post,height,.015),Vector3(.25,.146,.54))
			_part(EDGE,Vector3(post,height*.53,.209),Vector3(.05,height*.86,.027))


func _console() -> void:
	# Side cheeks, raised upper fallboard, sloping stop rails and visible knee opening.
	_part(OAK,Vector3(0,.755,-.315),Vector3(2.28,1.33,.218))
	_part(EDGE,Vector3(0,1.413,-.243),Vector3(2.37,.089,.382))
	_part(OAK,Vector3(0,1.286,-.244),Vector3(1.56,.238,.079))
	_part(EDGE,Vector3(0,.634,.052),Vector3(1.414,.073,.40))
	for side: float in [-1.0,1.0]:
		var x := side*.992
		_part(OAK,Vector3(x,.685,-.050),Vector3(.382,1.33,.566))
		_part(EDGE,Vector3(x,.087,.06),Vector3(.400,.143,.665))
		_part(EBONY_WOOD,Vector3(x,.366,.238),Vector3(.271,.417,.031))
		_part(EDGE,Vector3(x,1.038,.208),Vector3(.366,.56,.096),"edge",Vector3(-.16,0.0,side*.09))
		for j in 9:
			var p := Vector3(x+.091*(j%3-1),.866+floorf(j/3.0)*.139,.269+floorf(j/3.0)*.018)
			_part(BRASS,p,Vector3(.056,.028,.056),"disc",Vector3(PI/2,0,0))
			_part(blackwood,p+Vector3.BACK*.033,Vector3(.046,.051,.046),"knob",Vector3(-PI/2,0,0))
			var cap := ivory if ((j + (1 if side > 0 else 0)) % 3) != 0 else ivory_shade
			_part(cap,p+Vector3.BACK*.061,Vector3(.032,.011,.032),"disc",Vector3(PI/2,0,0))
		for row in 3:
			var tilt := .050 if side > 0.0 else -.050
			var label_pos := Vector3(x,.919+row*.139,.307+row*.021)
			_part(_plate,label_pos,Vector3(.262,.038,.009),"plain",Vector3(0,0,tilt))
			var engraving := Label3D.new()
			engraving.name = "Engraved stop register %d" % row
			engraving.position = label_pos + Vector3.BACK*.005
			engraving.rotation.z = tilt
			engraving.text = STOP_ROWS[(row+1)%3] if side>0.0 else STOP_ROWS[row]
			engraving.font = LABEL_TYPE
			engraving.font_size = 20
			engraving.pixel_size = .0014
			engraving.outline_size = 0
			engraving.modulate = Color("#bea879")
			engraving.shaded = true
			engraving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			engraving.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
			engraving.visibility_range_end = 4.2
			add_child(engraving)
	for row in 3:
		var y := .758+row*.114
		var z := .267-row*.133
		_part(EBONY_WOOD,Vector3(0,y-.035,z-.068),Vector3(1.56,.052,.352))
		for i in 35:
			var x := (i-17.0)*.0381
			_part(ivory_shade if (i+row*3)%11==0 else ivory,Vector3(x,y,z),Vector3(.035,.028,.224),"key")
			if i%7 in [0,1,3,4,5] and i<34:
				_part(blackwood,Vector3(x+.0189,y+.026,z-.04),Vector3(.019,.026,.126),"key")
	_part(OAK,Vector3(0,1.266,.026),Vector3(.49,.044,.227),"edge",Vector3(-.38,0,0))
	_part(EDGE,Vector3(0,1.192,.115),Vector3(.525,.044,.048))
	for side: float in [-1.0,1.0]:
		_part(PAPER,Vector3(side*.113,1.298,.067),Vector3(.216,.016,.175),"plain",Vector3(-.38,0,0))
	for i in range(-12,13):
		var x := i*.054
		var y := .07+absf(x)*.045
		var depth := .52-absf(x)*.14
		_part(EDGE,Vector3(x,y,.094),Vector3(.043,.048,depth),"edge",Vector3(-.068,0,x*.029))
		if (i+12)%7 in [0,1,3,4,5]:
			_part(EBONY_WOOD,Vector3(x+.027,y+.039,-.035),Vector3(.037,.043,.286))


func _bench() -> void:
	_part(OAK,Vector3(0,.448,0),Vector3(1.47,.095,.388),"edge")
	_part(EDGE,Vector3(0,.366,0),Vector3(1.344,.075,.286))
	_part(EDGE,Vector3(0,.183,0),Vector3(1.25,.058,.062))
	for side: float in [-1.0,1.0]:
		_part(OAK,Vector3(side*.647,.204,0),Vector3(.105,.393,.268),"edge",Vector3(0,0,-side*.052))
		for z: float in [-.105,.105]:
			_part(EDGE,Vector3(side*.664,.031,z),Vector3(.183,.062,.145))


func _table() -> void:
	# Auxiliary votive fixture retains its previous outline and candle points.
	_part(EDGE,Vector3(0,.85,0),Vector3(1.74,.08,.75))
	_part(OAK,Vector3(0,.735,0),Vector3(1.56,.15,.57))
	for x: float in [-.73,.73]:
		for z: float in [-.23,.23]:
			_part(OAK,Vector3(x,.33,z),Vector3(.1,.66,.1))
	_part(OAK,Vector3(0,.175,.05),Vector3(1.4,.09,.52))
	_part(EDGE,Vector3(0,.26,.33),Vector3(1.36,.24,.05))
	_part(BRASS,Vector3(0,.26,.37),Vector3(.18,.035,.03))
	for i in 12:
		_part(ivory,Vector3(-.54+i*.084,.34,.22),Vector3(.062,.26,.062),"disc")
	for i in 5:
		var x := (i-2)*.23
		var h := .12+(i*3%5)*.034
		_part(BRASS,Vector3(x,.906,-.17),Vector3(.15,.032,.15),"disc")
		_part(ivory,Vector3(x,.922+h*.5,-.17),Vector3(.073,h,.073),"disc")
		_part(fire,Vector3(x,.96+h,-.17),Vector3(.026,.067,.026),"disc")
