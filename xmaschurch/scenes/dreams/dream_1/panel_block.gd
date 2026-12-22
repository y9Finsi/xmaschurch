@tool
extends Node3D
## A bay is 3.30 m wide. Local +Z faces the courtyard, zero is the facade.
@export var bays := 11
@export var floors := 5
@export var variant := 0
@export var distant := false
@export var window_court := false
## Optional open central bay into which a real stairwell is instanced.
@export var integrated_entry := false
@export var passage := false
const ENTRY_HALF_WIDTH := 1.57
const ENTRY_DEPTH := 6.52
const ENTRY_HEIGHT := 5.68
const PITCH := 2.9
const BAY := 3.3
const WALL_PHOTO := preload("res://assets/materials/panelka_pack/panel_wall.tres")
const PASSAGE_PHOTO := preload("res://assets/materials/panelka_pack/tunnel_bricks.tres")
enum Finish { PLAIN, LIT, PANELKA_WALL, PANELKA_BRICK, PANELKA_STEEL, CLOSE_CONCRETE, CLOSE_STEEL }
var _parts := {}
var _glass := Color("202d3c")
var _snow := Color("c8d4dc")
var _trim := Color("817c70")

func _ready() -> void:
	var width := bays * BAY
	var height := 0.72 + floors * PITCH
	var concrete := [Color("958f80"), Color("8c8d83"), Color("a39586")][variant % 3] as Color
	if passage:
		_passage_shell(width,height,concrete)
	elif integrated_entry:
		_entry_shell(width, height, concrete)
	else:
		_piece(Vector3(0,height*.5,-5.03),Vector3(width,height,9.94),concrete.darkened(.48), false, Finish.PANELKA_WALL)
		_piece(Vector3(0,.33,-5),Vector3(width+.08,.74,10.12),Color("57544e"), false, Finish.PANELKA_WALL)
	_piece(Vector3(0,height+.13,-5),Vector3(width+.21,.26,10.24),Color("5b5754"))
	_piece(Vector3(0,height+.32,-5),Vector3(width+.27,.14,10.3),_snow)
	for b in bays:
		var x := (b - (bays-1)*.5)*BAY
		var is_entry := (integrated_entry or passage) and b == int(bays * .5)
		if not distant and not is_entry:
			_piece(Vector3(x,.4,.07),Vector3(.58,.24,.03),Color("222733"))
		for level in floors:
			var y := level*PITCH + .72
			var pattern := (b*37 + level*17 + b*level*7 + variant*23) % 31
			if passage and is_entry and level == 0:
				continue
			if integrated_entry and is_entry and level < 2:
				_entry_facade_level(level, concrete.darkened(.023*(pattern%5)))
				continue
			_piece(Vector3(x,y+1.45,-.035),Vector3(BAY-.034,2.864,.074),concrete.darkened(.023*(pattern%5)), false, Finish.PANELKA_WALL)
			var stair := b == bays/2 and bays%2 == 1
			if stair and not distant and level < (2 if variant==0 else 1):
				continue
			var balcony := not stair and level>0 and b%4 in [1,2]
			var h := y + (1.02 if stair else 1.56)
			var w := 1.31 if stair else 1.87
			var lit := pattern in [0,2,5,11,14,18,22,27] or stair
			var pane := Color("d2995c") if pattern%3 else Color("84949c")
			if lit:
				pane = pane.lightened(.12) if pattern%2 else pane.darkened(.22)
			if not distant:
				_piece(Vector3(x,h,.04),Vector3(w+.16,1.59,.08),_trim, false, Finish.CLOSE_CONCRETE if level < 2 else Finish.PLAIN)
			_piece(Vector3(x,h,.09),Vector3(w,1.43,.035),pane if lit else _glass,lit)
			_piece(Vector3(x-.17,h,.12),Vector3(.072,1.46,.05),_trim)
			if distant and not window_court:
				continue
			_piece(Vector3(x+.45,h,.12),Vector3(.058,1.46,.05),_trim)
			_piece(Vector3(x,h+.4,.12),Vector3(w,.055,.055),_trim)
			_piece(Vector3(x,h-.76,.16),Vector3(w+.21,.07,.33),_snow)
			if lit and not stair:
				_piece(Vector3(x-w*.39,h,.113),Vector3(.32,1.43,.01),Color("6d5444"))
			if balcony:
				var cladding := Color("586566") if pattern%3 else Color("886254")
				_piece(Vector3(x,y+.06,.58),Vector3(2.92,.16,1.22),concrete,false,Finish.PANELKA_WALL)
				_piece(Vector3(x,y+.62,1.14),Vector3(2.86,.98,.08),cladding,false,Finish.PANELKA_STEEL)
				_piece(Vector3(x,y+1.15,1.14),Vector3(2.92,.07,.15),_snow)
				for side in [-1,1]:
					_piece(Vector3(x+side*1.4,y+.62,.56),Vector3(.07,.98,1.1),cladding,false,Finish.PANELKA_STEEL)
				for j in 5:
					_piece(Vector3(x+(j-2)*.54,y+.62,1.19),Vector3(.036,.98,.04),_trim)
	if not distant:
		for side in [-1,1]:
			_piece(Vector3(side*(width*.5-.24),height*.5,.2),Vector3(.15,height,.15),Color("535353"), false, Finish.CLOSE_STEEL)
			for level in floors:
				_piece(Vector3(side*(width*.5+.01),.72+level*PITCH,-5),Vector3(.04,.05,10),_trim)
		if variant != 0:
			_piece(Vector3(0,1.22,.19),Vector3(1.65,2.44,.22),Color("293937"))
			_piece(Vector3(0,2.54,.86),Vector3(3,.18,1.85),concrete, false, Finish.CLOSE_CONCRETE)
			_piece(Vector3(0,2.68,.86),Vector3(3,.105,1.85),_snow)
			_piece(Vector3(0,.08,.67),Vector3(2.1,.16,1.33),concrete, false, Finish.CLOSE_CONCRETE)
			_piece(Vector3(0,2.26,.32),Vector3(.54,.13,.09),Color("f6b875"),true)
		if not integrated_entry and not passage:
			var body := StaticBody3D.new()
			_add_solid(body, Vector3(0,height*.5,-4.94), Vector3(width,height,10.12))
			add_child(body)
	for key in _parts:
		_batch(key)
	_parts.clear()

func _passage_shell(width: float, height: float, concrete: Color) -> void:
	var walls := StaticBody3D.new()
	add_child(walls)
	var flank := (width-BAY)*.5
	for side in [-1.,1.]:
		var center := Vector3(side*(flank+BAY)*.5,height*.5,-5)
		var size := Vector3(flank,height,10)
		_piece(center,size,concrete.darkened(.35), false, Finish.PANELKA_WALL)
		_add_solid(walls,center,size)
		_piece(Vector3(side*1.625,.72,-5),Vector3(.06,1.44,10.04),Color("375256"), false, Finish.PANELKA_BRICK)
		_piece(Vector3(side*1.59,1.48,-5),Vector3(.07,.08,10.05),_trim, false, Finish.PLAIN if distant else Finish.CLOSE_CONCRETE)
		for z in [-.2,-3.3,-6.6,-9.8]:
			_piece(Vector3(side*1.54,1.76,z),Vector3(.18,3.52,.23),_trim, false, Finish.PLAIN if distant else Finish.CLOSE_CONCRETE)
		for h in [2.85,3.12]:
			_piece(Vector3(side*1.36,h,-5),Vector3(.14,.14,10),Color("503830"))
	var lid := Vector3(0, (height+3.58)*.5,-5)
	var slab := Vector3(BAY,height-3.58,10)
	_piece(lid,slab,concrete.darkened(.55), false, Finish.PANELKA_WALL)
	_add_solid(walls,lid,slab)
	for z in [.25,-5.,-9.6]:
		_piece(Vector3(0,3.47,z),Vector3(1.26,.18,.35),Color("393732"))
		_piece(Vector3(0,3.35,z),Vector3(1.13,.07,.29),Color("ffd692"),true)
		var glow := OmniLight3D.new()
		glow.name = "TunnelLamp" if z == -5. else "EntranceLight"
		glow.position = Vector3(0,2.91,z)
		glow.light_color = Color("ffbf74")
		glow.light_energy = 2.85
		glow.omni_range = 5.7
		add_child(glow)
	# Rear facade faces the old courtyard.
	for bay in bays:
		var x := (bay-(bays-1)*.5)*BAY
		for floor_index in floors:
			if floor_index == 0 and absf(x)<.1:
				continue
			var y := 2.1 + floor_index*PITCH
			var lit := (bay+floor_index*3)%5 == 0
			_piece(Vector3(x,y,-10.04),Vector3(1.6,1.42,.08),Color("eca66a") if lit else _glass,lit)
			_piece(Vector3(x,y,-10.1),Vector3(.085,1.42,.08),_trim)
			_piece(Vector3(x,y-.74,-10.15),Vector3(1.78,.09,.31),_snow)


func _entry_shell(width: float, height: float, concrete: Color) -> void:
	# Split both the geometry and collision around the occupied center bay.
	# The foyer/stair scene supplies the cavity's floors and side walls.
	var closed := StaticBody3D.new()
	closed.name = "PanelakShell"
	var dark := concrete.darkened(.48)
	var flank := (width - 2.0 * ENTRY_HALF_WIDTH) * .5
	for side in [-1.0, 1.0]:
		var x: float = side * (ENTRY_HALF_WIDTH + flank * .5)
		_piece(Vector3(x,height*.5,-5.03),Vector3(flank,height,9.94),dark, false, Finish.PANELKA_WALL)
		_add_solid(closed, Vector3(x,height*.5,-4.94), Vector3(flank,height,10.12))
		_piece(Vector3(x,.33,-5),Vector3(flank+.06,.74,10.12),Color("57544e"), false, Finish.PANELKA_WALL)
	var rear := 10.0 - ENTRY_DEPTH
	_piece(Vector3(0,height*.5,-ENTRY_DEPTH-rear*.5),Vector3(ENTRY_HALF_WIDTH*2.0,height,rear),dark, false, Finish.PANELKA_WALL)
	_add_solid(closed, Vector3(0,height*.5,-ENTRY_DEPTH-rear*.5),Vector3(ENTRY_HALF_WIDTH*2.0,height,rear))
	var over := height - ENTRY_HEIGHT
	_piece(Vector3(0,ENTRY_HEIGHT+over*.5,-ENTRY_DEPTH*.5),Vector3(ENTRY_HALF_WIDTH*2.0,over,ENTRY_DEPTH),dark, false, Finish.PANELKA_WALL)
	_add_solid(closed, Vector3(0,ENTRY_HEIGHT+over*.5,-ENTRY_DEPTH*.5),Vector3(ENTRY_HALF_WIDTH*2.0,over,ENTRY_DEPTH))
	# The upper sash is in the facade; roof, side skins and the old building
	# backing never cover the walkable ground opening.
	for side in [-1.0, 1.0]:
		_add_solid(closed, Vector3(side*1.14,1.39,.025),Vector3(.86,2.78,.24))
	_add_solid(closed, Vector3(0,4.23,.025),Vector3(3.30,2.90,.20))
	add_child(closed)

func _entry_facade_level(level: int, concrete: Color) -> void:
	var edge := BAY*.5-.017
	if level == 0:
		for side in [-1.0, 1.0]:
			var pier := edge-.707
			_piece(Vector3(side*(.707+pier*.5),1.58,-.035),Vector3(pier,2.02,.074),concrete, false, Finish.PANELKA_WALL)
			_piece(Vector3(side*(.707+pier*.5),.287,-.035),Vector3(pier,.57,.074),Color("57544e"), false, Finish.PANELKA_WALL)
		_piece(Vector3(0,3.109,-.035),Vector3(edge*2.,1.012,.074),concrete, false, Finish.PANELKA_WALL)
	else:
		# The jambs match the inherited landing window at (0,4.49).
		var pier := edge-.63
		for side in [-1.0, 1.0]:
			_piece(Vector3(side*(.63+pier*.5),4.49,-.035),Vector3(pier,1.38,.074),concrete, false, Finish.PANELKA_WALL)
		_piece(Vector3(0,3.709,-.035),Vector3(edge*2.,.16,.074),concrete, false, Finish.PANELKA_WALL)
		_piece(Vector3(0,5.84,-.035),Vector3(edge*2.,1.306,.074),concrete, false, Finish.PANELKA_WALL)

func _add_solid(body: StaticBody3D, at: Vector3, dimensions: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	shape.position = at
	body.add_child(shape)

func _piece(at: Vector3, dimensions: Vector3, color: Color, lit := false, finish := Finish.PLAIN) -> void:
	var group := Finish.LIT if lit else finish
	if not _parts.has(group):
		_parts[group] = []
	_parts[group].append([Transform3D(Basis.from_scale(dimensions),at),color])

func _batch(finish: Finish) -> void:
	var lit := finish == Finish.LIT
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = BoxMesh.new()
	batch.instance_count = _parts[finish].size()
	for i in batch.instance_count:
		batch.set_instance_transform(i,_parts[finish][i][0])
		batch.set_instance_color(i,_parts[finish][i][1].srgb_to_linear())
	var mat: ShaderMaterial
	if finish == Finish.PANELKA_WALL:
		mat = WALL_PHOTO
	elif finish == Finish.PANELKA_BRICK:
		mat = PASSAGE_PHOTO
	elif finish == Finish.PANELKA_STEEL:
		mat = preload("res://assets/materials/panelka_pack/balcony_steel.tres")
	else:
		mat = ShaderMaterial.new()
		mat.shader = preload("res://scenes/dreams/dream_1/panel_finish.gdshader")
		mat.set_shader_parameter("lit_window",lit)
		if not lit:
			mat.set_shader_parameter(&"concrete_panel", true)
			mat.set_shader_parameter(&"powdered_paint", preload("res://assets/textures/refboard_world/dream_cast_concrete_color.png"))
		if finish == Finish.CLOSE_CONCRETE:
			mat.set_shader_parameter("detail_kind", 1)
			mat.set_shader_parameter("detail_relief", preload("res://assets/textures/refboard_world/dream_cast_concrete_n.png"))
			mat.set_shader_parameter("detail_roughness", preload("res://assets/textures/refboard_world/dream_landing_concrete_roughness.png"))
		elif finish == Finish.CLOSE_STEEL:
			mat.set_shader_parameter("detail_kind", 2)
			mat.set_shader_parameter("detail_relief", preload("res://assets/textures/panelka_pack/steel_n.png"))
	var group := MultiMeshInstance3D.new()
	group.multimesh = batch
	group.material_override = mat
	var labels := ["Panels", "Windows", "FacadePhotoPanels", "PassagePhotoBricks", "BalconySteel", "CloseConcreteDetails", "CloseSteelDetails"]
	group.name = labels[finish]
	if distant or lit:
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(group)
