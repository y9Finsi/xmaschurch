@tool
extends Node3D
## Static street furniture in one batch. World metres, north along -Z.
const FINISH := preload("res://scenes/dreams/dream_1/handcrafted_finish.gdshader")
const FINISH_MAPS := [
	[preload("res://assets/textures/finish_library/wood.png"), preload("res://assets/textures/final_world/dark_wood_n.png")],
	[preload("res://assets/textures/finish_library/iron.png"), preload("res://assets/textures/final_world/rusty_iron_n.png")],
	[preload("res://assets/textures/refboard_world/dream_cast_concrete_color.png"), preload("res://assets/textures/refboard_world/dream_cast_concrete_n.png")],
]
const IRON := Color("385355")
const RUST := Color("824935")
const WHITE := Color("bdc8d5")
const WOOD := Color("493c35")
var _parts: Array = []
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 7491
	for at in [Vector3(21.7,0,53.5),Vector3(25,0,47),Vector3(22,0,38),Vector3(23.2,0,33),Vector3(8,0,55.5),Vector3(5,0,43),Vector3(1,0,51),Vector3(7,0,62),Vector3(24,0,62)]:
		_tree(at,_rng.randf_range(4.1,6.5))
	_rail(Vector3(20,0,54.8),Vector3(20,0,45.1),6)
	_rail(Vector3(20,0,45.1),Vector3(28,0,45.1),5)
	_rail(Vector3(20.5,0,40),Vector3(20.5,0,33),4)
	_rail(Vector3(8,0,53.3),Vector3(8,0,43),6)
	_rail(Vector3(9.44,0,43),Vector3(-7,0,43),10)
	_swing(Vector3(22.7,0,49.3))
	_swing(Vector3(4,0,49.2))
	for i in 4:
		var root := Vector3(22.2+i*.93,0,57.4)
		_bar(root,root+Vector3.UP*(1.4+i*.28),.078,IRON)
		if i>0:
			_bar(root+Vector3.UP*(1.4+i*.28),root+Vector3(-.93,1.4+i*.28,0),.062,RUST)
	_block(Vector3(23.62,1.1,57.4),Vector3(3.02,2.2,.22))
	# Sagging laundry line, frozen linen and wooden pegs by the swings.
	for x in [2., 7.]:
		_bar(Vector3(x,0,58),Vector3(x,2.4,58),.085,IRON)
		_block(Vector3(x,1,58),Vector3(.12,2,.12))
	for i in 8:
		var x := 2.+i*.625
		var a := Vector3(x,2.3-.25*sin(PI*i/8.),58.)
		var b := Vector3(x+.625,2.3-.25*sin(PI*(i+1)/8.),58.)
		_bar(a,b,.015,WOOD)
		if i in [1,2,4,5,6]:
			var length := .73+.38*sin(i*4.)
			_part((a+b)*.5+Vector3(0,-length*.5,.04),Vector3(.56,length,.027),Color("847773") if i%2 else WHITE,Basis(Vector3.RIGHT,-.09))
			for pin in [.14,.86]:
				_part(a.lerp(b,pin),Vector3(.03,.105,.044),WOOD)
	# Split the walk around a snowy planting bed. The alley beyond
	# opens onto the garage lamps between two runs of district heating.
	var bed := Vector3(15.6, 0, 47.55)
	_tree(bed,5.6)
	_part(bed+Vector3.UP*.14, Vector3(3.5,.3,2.25), WHITE)
	_block(bed+Vector3.UP*.32,Vector3(3.58,.64,2.35))
	for side in [-1.,1.]:
		_part(bed+Vector3(0,.17,side*1.14),Vector3(3.6,.35,.1),IRON)
		_part(bed+Vector3(side*1.76,.17,0),Vector3(.1,.35,2.24),IRON)
	for x in [21.38]:
		for z in [37.,40.,43.]:
			_part(Vector3(x,.57,z),Vector3(.19,1.15,.18),RUST)
		for h in [.74,1.1]:
			_bar(Vector3(x,h,37),Vector3(x,h,43),.14,IRON)
			_bar(Vector3(x,h+.09,37),Vector3(x,h+.09,43),.055,WHITE)
		_block(Vector3(x,.6,40),Vector3(.22,1.2,6.1))
	for x in [22.7,23.81,24.92]:
		_part(Vector3(x,.44,41.4),Vector3(.97,.88,.86),IRON)
		_part(Vector3(x,.91,41.4),Vector3(1.02,.07,.94),WHITE)
		for dx in [-.35,.35]:
			_part(Vector3(x+dx,.43,41.85),Vector3(.052,.83,.04),RUST)
	_block(Vector3(23.8,.46,41.4),Vector3(3.22,.92,.91))
	_part(Vector3(11.72,.009,31),Vector3(4.56,.026,3.39),Color("474746"))
	for z in [32.78,29.22]:
		_part(Vector3(11.73,1.19,z),Vector3(4.48,2.4,.14),WOOD)
	# A short downpipe and a light over the gathering point.
	_part(Vector3(14.07,1.29,38.9),Vector3(.09,2.58,.09),IRON)
	_part(Vector3(14.25,2.52,35.15),Vector3(.55,.055,.055),IRON)
	_part(Vector3(14.51,2.47,35.15),Vector3(.26,.105,.32),Color("dbc9a7"))
	_first_yard()
	# Preserve GPU instancing: one batch each for bark, timber, worn paint and snow.
	var batches: Array[Array] = [[],[],[],[]]
	for part: Array in _parts:
		var color: Color = part[1]
		var group := 0 if color == WOOD else (1 if color == IRON or color == RUST else 2)
		var basis: Basis = part[0].basis
		if group == 0 and absf(basis.x.length() - basis.z.length()) < .004 and basis.y.length() > basis.x.length() * 2.4:
			group = 3
		batches[group].append(part)
	for group in batches.size():
		_emit_batch(batches[group], group)
	_parts.clear()


func _first_yard() -> void:
	# Boarded winter rink. Leave the front walk and both ends of the
	# passage free; the high wire catcher goes behind the goal.
	for z in [84.8,90.4]:
		_boards(Vector3(10,0,z),Vector3(25,0,z),10)
	for x in [10.,25.]:
		_boards(Vector3(x,0,84.8),Vector3(x,0,90.4),4)
		for z in [86.6,88.6]:
			_bar(Vector3(x,0,z),Vector3(x,3.4,z),.066,IRON)
		for i in 10:
			var h := 1.14+.24*i
			_bar(Vector3(x,h,84.8),Vector3(x,h,90.4),.018,IRON)
		for i in 20:
			var z := 84.8+.29*i
			_bar(Vector3(x,1,z),Vector3(x,3.3,z),.016,IRON)
	for x in [11.,24.]:
		var rear := .56 if x>16 else -.56
		for z in [86.7,88.5]:
			_bar(Vector3(x,0,z),Vector3(x,1.22,z),.07,RUST)
			_bar(Vector3(x,1.22,z),Vector3(x+rear,.06,z),.057,RUST)
		_bar(Vector3(x,1.22,86.7),Vector3(x,1.22,88.5),.071,RUST)
		_bar(Vector3(x+rear,.06,86.7),Vector3(x+rear,.06,88.5),.06,RUST)
	for p in [Vector3(0,0,87),Vector3(1,0,95),Vector3(21,0,94),Vector3(24,0,92),Vector3(9,0,85),Vector3(-3,0,70),Vector3(18,0,70),Vector3(23,0,67)]:
		_tree(p,_rng.randf_range(5.4,8.1))
	_rail(Vector3(1,0,88),Vector3(1,0,94),4)
	_rail(Vector3(16,0,69),Vector3(25,0,69),6)
	_rail(Vector3(0,0,65),Vector3(7,0,65),4)
	_lantern(Vector3(8,0,91),1.)
	_lantern(Vector3(14,0,69),-1.)
	# A single low sled, with two curved runners and a trailing cord.
	var sled := Vector3(8.53,0,89.6)
	for side in [-1.,1.]:
		var foot := sled+Vector3(side*.22,.04,0)
		_bar(foot+Vector3.BACK*.53,foot+Vector3.FORWARD*.5,.045,RUST)
		_bar(foot+Vector3.FORWARD*.5,foot+Vector3(0,.18,-.65),.04,RUST)
		for dz in [-.34,.34]:
			_bar(foot+Vector3.BACK*dz,foot+Vector3(0,.25,dz),.044,IRON)
	for i in 7:
		_part(sled+Vector3(0,.29,.132*(i-3)),Vector3(.58,.045,.115),WOOD)
	_bar(sled+Vector3(0,.28,-.43),sled+Vector3(-.42,.02,-1.1),.016,WOOD)
	_block(sled+Vector3.UP*.15,Vector3(.55,.3,1.1))


func _boards(a: Vector3,b: Vector3,count: int) -> void:
	var step := (b-a)/count
	for i in count:
		var mid := a+step*(i+.5)
		_part(mid+Vector3.UP*.51, step.abs()+Vector3(.07,1.02,.07), Color("929499"))
		_part(mid+Vector3.UP*.16, step.abs()+Vector3(.08,.14,.08),IRON)
		_part(mid+Vector3.UP*1.02,step.abs()+Vector3(.11,.09,.11),RUST)
		_part(mid+Vector3.UP*1.09,step.abs()+Vector3(.115,.055,.115),WHITE)
		_part(a+step*i+Vector3.UP*.52,Vector3(.13,1.04,.13),IRON)
	_block((a+b)*.5+Vector3.UP*.56,(b-a).abs()+Vector3(.12,1.12,.12))


func _lantern(at: Vector3, side: float) -> void:
	var head := at+Vector3(side*1.1,4.55,0)
	_bar(at,at+Vector3.UP*4.5,.15,IRON)
	_bar(at+Vector3.UP*4.5,head,.11,IRON)
	_bar(at+Vector3.UP*3.76,head,.063,IRON)
	_part(head,Vector3(.66,.16,.36),IRON)
	_part(head+Vector3.UP*.11,Vector3(.69,.09,.39),WHITE)
	_block(at+Vector3.UP*2.,Vector3(.18,4,.18))
	var light := OmniLight3D.new()
	light.position = head-Vector3.UP*.27
	light.light_color = Color("ffc385")
	light.omni_range = 9.
	light.light_energy = 3.4
	add_child(light)
	var bulb := MeshInstance3D.new()
	var material := StandardMaterial3D.new()
	material.emission_enabled = true
	material.emission = light.light_color
	material.emission_energy_multiplier = 2.
	var glass := BoxMesh.new()
	glass.size = Vector3(.56,.09,.29)
	glass.material = material
	bulb.mesh = glass
	bulb.position = head-Vector3.UP*.1
	add_child(bulb)


func _emit_batch(parts: Array, group: int) -> void:
	if parts.is_empty():
		return
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	if group == 3:
		var stem := CylinderMesh.new()
		stem.top_radius = 0.43
		stem.bottom_radius = 0.50
		stem.height = 1.0
		stem.radial_segments = 6
		stem.rings = 0
		mesh.mesh = stem
	else:
		mesh.mesh = BoxMesh.new()
	mesh.instance_count = parts.size()
	for i in parts.size():
		mesh.set_instance_transform(i,parts[i][0])
		mesh.set_instance_color(i,parts[i][1].srgb_to_linear())
	var geometry := MultiMeshInstance3D.new()
	var finish := ShaderMaterial.new()
	finish.shader = FINISH
	var finish_group := 0 if group == 3 else group
	finish.set_shader_parameter(&"finish_tex", FINISH_MAPS[finish_group][0])
	finish.set_shader_parameter(&"relief_tex", FINISH_MAPS[finish_group][1])
	finish.set_shader_parameter(&"use_instance_tint",true)
	finish.set_shader_parameter(&"long_grain",finish_group == 0)
	finish.set_shader_parameter(&"tiling",Vector2(1.3,3.6) if finish_group == 0 else Vector2(3.3,3.3))
	finish.set_shader_parameter(&"matte",.76 if group == 1 else .92)
	finish.set_shader_parameter(&"relief",.19 if finish_group < 2 else .095)
	finish.set_shader_parameter(&"metal",.13 if group == 1 else 0.0)
	finish.set_shader_parameter(&"grain",.96)
	geometry.material_override = finish
	geometry.multimesh = mesh
	add_child(geometry)


func _tree(at: Vector3,h: float) -> void:
	var lean := Vector3(_rng.randf_range(-.42,.42),h,.19)
	_bar(at,at+lean*.58,.16,WOOD)
	_bar(at+lean*.58,at+lean,.077,WOOD)
	_block(at+Vector3.UP*1.36,Vector3(.22,2.72,.22))
	for i in 12:
		var angle := i*2.4
		var outward := Vector3(cos(angle),0,sin(angle))
		var fork := at+lean*(.34+.048*i)
		var tip := fork+outward*_rng.randf_range(.62,1.37)+Vector3.UP*_rng.randf_range(.64,1.58)
		_bar(fork,tip,.051,WOOD)
		for j in 3:
			var bud := tip + outward.rotated(Vector3.UP,j-1.0)*.59 + Vector3.UP*_rng.randf_range(.31,.92)
			_bar(fork.lerp(tip,.62+.19*j),bud,.025,WOOD)
			_bar(bud,bud+Vector3.UP*.4-outward*.13,.016,WOOD)

func _rail(a: Vector3,b: Vector3,count: int) -> void:
	var up := Vector3.UP*(1.4 if a.z == b.z else .59)
	for i in count+1:
		var post := a.lerp(b,float(i)/count)
		_bar(post,post+up,.065,IRON)
		if i<count:
			var end := post+(b-a)/count
			_bar(post+up*.24,end+up,.029,IRON)
			_bar(post+up,end+up*.24,.029,IRON)
	_bar(a+up,b+up,.063,IRON)
	_bar(a+up*1.068,b+up*1.068,.033,WHITE)
	_block((a+b)*.5+up*.5,(b-a).abs()+Vector3(.1,up.y+.065,.1))

func _swing(at: Vector3) -> void:
	for side in [-1,1]:
		var foot: Vector3 = at+Vector3.RIGHT*side*1.18
		for z in [-.87,.87]:
			_bar(foot+Vector3.BACK*z,foot+Vector3.UP*2.32,.085,IRON)
		for dx in [-.31,.31]:
			var top := at+Vector3(side*.55+dx,2.3,0)
			_bar(top,top-Vector3.UP*1.91,.022,WOOD)
		_part(at+Vector3(side*.55,.39,0),Vector3(.69,.065,.34),RUST)
		_part(at+Vector3(side*.55,.44,0),Vector3(.68,.05,.33),WHITE)
	_bar(at+Vector3(-1.28,2.32,0),at+Vector3(1.28,2.32,0),.102,RUST)
	_block(at+Vector3.UP,Vector3(2.5,2,.6))

func _bar(a: Vector3,b: Vector3,width: float,tint: Color) -> void:
	_part((a+b)*.5,Vector3(width,a.distance_to(b),width),tint,Basis(Quaternion(Vector3.UP,a.direction_to(b))))

func _part(at: Vector3,size: Vector3,color: Color,orientation := Basis.IDENTITY) -> void:
	_parts.append([Transform3D(orientation*Basis.from_scale(size),at),color])

func _block(at: Vector3,size: Vector3) -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	body.add_child(col)
	body.position = at
	add_child(body)
