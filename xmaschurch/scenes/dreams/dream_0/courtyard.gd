@tool
extends Node3D
## Static street furniture in one batch. World metres, north along -Z.
const LAYOUT := preload("res://scenes/dreams/dream_0/v8_site_layout.gd")
const FINISH := preload("res://scenes/dreams/dream_0/handcrafted_finish.gdshader")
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
	# Exact layout: paths, garage apron and two courtyard gates are open. Distant
	# furniture preserves the original B4 textured meshes and batch groups.
	for at in [Vector3(21.9,0,44.2),Vector3(28.7,0,42.48),Vector3(16.05,0,61.98),Vector3(20.0,0,54.6),Vector3(8.82,0,64.2),Vector3(26.47,0,59.54)]:
		_tree(at,_rng.randf_range(4.1,6.5))
	_rail(Vector3(19.8,0,45.8),Vector3(27.7,0,45.8),5)
	_rail(Vector3(22.80,0,39.5),Vector3(22.80,0,34.2),4)
	_rail(Vector3(3.6,0,57.23),Vector3(3.8,0,53.92),3)
	_rail(Vector3(-.22,0,62.6),Vector3(1.35,0,62.6),2)
	# No service fence. The relocated real garage row meets the NearRow's
	# south end, not its doors. A proper utility building closes the far west.
	var service := Vector3(-6.12,0,34.53)
	_part(service+Vector3.UP*1.75,Vector3(5.4,3.5,4.1),Color("83786c"))
	_part(service+Vector3.UP*3.55,Vector3(5.58,.13,4.3),WHITE)
	# The access door and fittings face the working apron, not the garage side.
	_part(service+Vector3(0,1.32,2.09),Vector3(1.17,2.36,.11),IRON)
	for dx: float in [-1.15,1.15]:
		_part(service+Vector3(dx,1.83,2.12),Vector3(.47,.39,.09),RUST)
	_block(service+Vector3.UP*1.75,Vector3(5.4,3.5,4.1))
	# Existing authored pair leaves a ~0.47m sight slit. A small recessed
	# garage-divider pier occludes only that seam, within the existing row core.
	_part(Vector3(2.96,1.33,34.55),Vector3(.54,2.66,.30),Color("817b73"))
	for dz: float in [54.0,57.2]:
		_bar(Vector3(-5.65,0,dz),Vector3(-5.65,2.0,dz),.075,IRON)
	_bar(Vector3(-5.65,1.83,54.0),Vector3(-5.65,1.83,57.2),.045,IRON)
	for dz: float in [54.35,55.6,56.55]:
		_part(Vector3(-5.60,1.22,dz),Vector3(.06,.88,.84),Color("927363"))
	# The real imported double swing now lives in the centre in PlayCourt.
	# Two small laundry uprights and sagging sheets stay in the quiet west bay.
	var wash := LAYOUT.DRYING
	for x: float in [wash.x-2.5,wash.x+2.5]:
		for dz: float in [-.4,.55]:
			_bar(Vector3(x,0,wash.z+dz),Vector3(x,2.4,wash.z+dz),.085,IRON)
			_block(Vector3(x,1,wash.z+dz),Vector3(.12,2,.12))
	for dz: float in [-.4,.55]:
		for i in 8:
			var x := wash.x-2.5+i*.625
			var a := Vector3(x,2.3-.20*sin(PI*i/8.),wash.z+dz)
			var b := Vector3(x+.625,2.3-.20*sin(PI*(i+1)/8.),wash.z+dz)
			_bar(a,b,.015,WOOD)
			if i in [1,2,4,5,6]:
				var length := .73+.3*sin(i*4.)
				_part((a+b)*.5+Vector3(0,-length*.5,.04),Vector3(.56,length,.027),Color("847773") if i%2 else WHITE,Basis(Vector3.RIGHT,-.09))
	# Bins on the east service zone; no synthetic garage walls or gates.
	for i in 3:
		var bin := preload("res://assets/world_rework_art/dream_0/yard_modules/TrashContainer.glb").instantiate() as Node3D
		bin.name = "ServiceBin%d"%i
		bin.position = Vector3(23.4+i*1.14,.015,42.8+(i%2)*.07)
		bin.scale = Vector3.ONE*.83
		bin.rotation.y = [-.08,.035,-.035][i]
		add_child(bin)
	_block(Vector3(24.53,.46,42.8),Vector3(3.22,.92,.91))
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
	# Existing authored board/goal design, shortened and shifted east so its
	# actual collision cannot cut the path from porch to arch.
	var p := LAYOUT.RINK
	var left := p.x - 3.55
	var right := p.x + 3.55
	var south := p.z - 2.59
	var north := p.z + 2.59
	for z: float in [south, north]:
		_boards(Vector3(left,0,z),Vector3(right,0,z),6)
	for x: float in [left,right]:
		_boards(Vector3(x,0,south),Vector3(x,0,north),4)
		for dz: float in [-.84,.84]:
			_bar(Vector3(x,0,p.z+dz),Vector3(x,2.9,p.z+dz),.066,IRON)
		for i in 9:
			var h := 1.14+.18*i
			_bar(Vector3(x,h,south),Vector3(x,h,north),.018,IRON)
		for i in 19:
			var z := south + 5.18*i/18.0
			_bar(Vector3(x,1,z),Vector3(x,2.8,z),.016,IRON)
	for x: float in [left+.45,right-.45]:
		var rear := .48 if x>p.x else -.48
		for dz: float in [-.65,.65]:
			var z := p.z+dz
			_bar(Vector3(x,0,z),Vector3(x,1.16,z),.07,RUST)
			_bar(Vector3(x,1.16,z),Vector3(x+rear,.06,z),.057,RUST)
		_bar(Vector3(x,1.16,p.z-.65),Vector3(x,1.16,p.z+.65),.071,RUST)
	for q in [Vector3(2.85,0,94.75),Vector3(-4.4,0,92.85),Vector3(30.45,0,88.9),Vector3(30.1,0,95.64),Vector3(-2.9,0,84.82)]:
		_tree(q,_rng.randf_range(5.4,8.1))
	_rail(Vector3(8.85,0,94.2),Vector3(11.08,0,94.25),2)
	_rail(Vector3(19.25,0,97.1),Vector3(21.33,0,97.1),2)
	_lantern(Vector3(12.20,0,94.74),1.)
	_lantern(Vector3(13.18,0,57.2),-1.)
	# A single low sled, with two curved runners and a trailing cord.
	var sled := Vector3(4.6,0,92.3)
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
