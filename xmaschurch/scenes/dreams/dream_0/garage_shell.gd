extends RefCounted

const METAL := preload("res://assets/materials/panelka_pack/balcony_steel.tres")
const FRAME_STEEL := preload("res://assets/materials/panelka_pack/garage_frame_steel.tres")
const WALL := preload("res://assets/materials/panelka_pack/tunnel_bricks.tres")
const BOARD := preload("res://assets/materials/panelka_pack/window_timber.tres")
const SLAB := preload("res://assets/materials/panelka_pack/porch_poured.tres")
const SNOW := preload("res://assets/materials/grounds/snow.tres")

# All dimensions in the open bay's frame. Linings overlap the original
# jambs. The camera travels down the unobstructed central strip.
static func dress(bay: Node3D) -> void:
	var steel := METAL.duplicate() as ShaderMaterial
	steel.set_shader_parameter("color_multiplier", Vector3(.31,.28,.24))
	# Keep authored painted walls and graffiti; only the raw frame and
	# hardware inside the playable bay use the measured metallic response.
	var dark := FRAME_STEEL
	var snow := SNOW.duplicate() as ShaderMaterial
	snow.set_shader_parameter(&"tint",Color(.78,.84,.93))
	_box(bay,"Ceiling", Vector3(0,2.39,-2.18),Vector3(3.51,.16,4.94),steel)
	_box(bay,"SnowCap", Vector3(0,2.61,-2.22),Vector3(3.57,.18,4.94),snow)
	_box(bay,"Lintel",Vector3(0,2.38,.09),Vector3(3.54,.36,.22),steel)
	_box(bay,"BackLining",Vector3(0,1.19,-4.34),Vector3(3.28,2.47,.18),WALL)
	_box(bay,"Floor",Vector3(0,-.03,-3.11),Vector3(3.15,.09,2.63),SLAB)
	for side: float in [-1.,1.]:
		_box(bay,"SideLining",Vector3(side*1.53,1.23,-2.19),Vector3(.18,2.48,4.59),steel)
		_box(bay,"DoorPost",Vector3(side*1.5,1.17,.08),Vector3(.18,2.39,.22),dark)
		_box(bay,"RackPost",Vector3(side*.92,1.,-3.83),Vector3(.06,2.,.06),dark)
	for z: float in [-.35,-1.55,-2.75,-3.95]:
		_box(bay,"RoofJoist",Vector3(0,2.24,z),Vector3(3.03,.17,.095),dark)
	_box(bay,"LampMount",Vector3(.10,2.19,-.77),Vector3(.16,.22,.11),dark)
	_box(bay,"Conduit",Vector3(.10,2.293,-2.48),Vector3(.032,.035,3.6),dark)
	for h: float in [.43,.95,1.49]:
		_box(bay,"WorkshopShelf",Vector3(0,h,-4.01),Vector3(1.96,.072,.48),BOARD)
	_box(bay,"ToolChest",Vector3(.18,.195,-3.55),Vector3(1.18,.39,.64),steel)
	_box(bay,"ChestLid",Vector3(.18,.413,-3.55),Vector3(1.21,.065,.68),dark)
	for x: float in [-.22,.58]:
		_box(bay,"Catch",Vector3(x,.34,-3.221),Vector3(.063,.11,.032),dark)
	for i in 6:
		var can := CylinderMesh.new()
		can.top_radius = .088
		can.bottom_radius = .088
		can.height = .17 + .09*(i%2)
		can.radial_segments = 10
		var item := MeshInstance3D.new()
		item.mesh = can
		item.material_override = steel if i%3 else dark
		item.position = Vector3(-.76+i*.249,1.53+can.height*.5-.54*(i%3),-3.98)
		bay.add_child(item)
	# A work bench used as a table: the lopsided three cups tell us who
	# was here before the hard cut, rather than a luminous empty doorway.
	var table_at:=Vector3(-.69,.75,-1.85)
	_box(bay,"DrinkingBench",table_at,Vector3(1.11,.075,.63),BOARD)
	for x:float in [-.45,.45]:
		for z:float in [-.23,.23]:
			_box(bay,"BenchFoot",table_at+Vector3(x,-.37,z),Vector3(.06,.68,.06),FRAME_STEEL)
	var bottle:=preload("res://assets/world_rework_art/dream_1/stay_retro_vodka.glb").instantiate() as Node3D
	bottle.name="BottleOnBench";bay.add_child(bottle);bottle.scale=Vector3.ONE*1.52
	var a:=AABB();var first:=true
	for item:MeshInstance3D in bottle.find_children("*","MeshInstance3D",true,false):
		var bounds: AABB=(bottle.global_transform.affine_inverse()*item.global_transform)*item.get_aabb()
		a=bounds if first else a.merge(bounds);first=false
	bottle.position=table_at+Vector3(.11,.039-a.position.y*1.52,-.095)
	for j in 3:
		var mug:=CylinderMesh.new();mug.radial_segments=12;mug.rings=0;mug.top_radius=.042;mug.bottom_radius=.030;mug.height=.081
		var m:=MeshInstance3D.new();m.mesh=mug;m.material_override=FRAME_STEEL;m.position=table_at+Vector3(-.27+.21*j,.080,.12 if j%2==0 else -.04);bay.add_child(m)
	var mark:=Marker3D.new();mark.name="DrinkingInsert";mark.position=table_at+Vector3(.10,.19,.00);bay.add_child(mark)
	var bounce := OmniLight3D.new()
	bounce.name = "BenchBounce"
	bounce.position = Vector3(-.82,1.73,-3.19)
	bounce.light_color = Color("ffbc80")
	bounce.light_energy = .56
	bounce.omni_range = 2.65
	bounce.light_size = .27
	bay.add_child(bounce)

static func _box(parent: Node3D, label: String, pos: Vector3, size: Vector3, mat: Material) -> void:
	var box := BoxMesh.new()
	box.size = size
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = box
	part.material_override = mat
	part.position = pos
	parent.add_child(part)
