extends Node3D
## Hand-fit Bakelite desk set. The real receiver moves from the cradle to
## the ear; the lazy coil stretches from the stationary strain relief.
const REST := Vector3(0, .157, -.058)

var receiver: Node3D
var rested := true
var _cord: MeshInstance3D
var _cord_mesh := ImmediateMesh.new()
var _rubber: StandardMaterial3D
var _black: StandardMaterial3D
var _metal: StandardMaterial3D
var _ivory: StandardMaterial3D
var _last_socket := Vector3.INF
var _cord_end := Vector3(-.177, -.018, .007)


func _ready() -> void:
	_black = _material(Color("#161519"), .27, .03)
	_rubber = _material(Color("#181619"), .62, .0)
	_metal = _material(Color("#7c7772"), .31, .72)
	_ivory = _material(Color("#a59979"), .68, .0)
	_shell(self, "BakeliteCase", Vector3(0,-.001,.001), Vector2(.389,.291), Vector2(.293,.216), .144, _black)
	_shell(self, "RubberGasket", Vector3(0,-.003,0), Vector2(.393,.294), Vector2(.390,.291), .012, _rubber)
	for side: float in [-1.,1.]:
		for reach in [-1.,1.]:
			round_part(self,"RubberFoot",Vector3(side*.141,.003,reach*.101),.026,.013,_rubber)
		_shell(self,"Cradle",Vector3(side*.131,.119,-.066),Vector2(.079,.060),Vector2(.068,.044),.043,_black)
		var pin := round_part(self,"Plunger",Vector3(side*.123,.159,-.056),.006,.013,_metal)
		pin.rotation.x = -.2

	var dial := Node3D.new()
	dial.name = "RotaryDial"
	dial.position = Vector3(.006,.142,.036)
	dial.rotation.x = .28
	add_child(dial)
	round_part(dial,"NickelTrim",Vector3(0,0,0),.093,.012,_metal)
	round_part(dial,"BlackDialPlate",Vector3(0,.008,0),.089,.007,_black)
	round_part(dial,"BrushedHub",Vector3(0,.013,0),.038,.004,_metal)
	round_part(dial,"ExchangeCard",Vector3(0,.016,0),.028,.004,_ivory)
	for digit in range(10):
		var angle := TAU * float(digit) / 11.0 - .49
		var p := Vector3(cos(angle)*.065,.010,sin(angle)*.065)
		round_part(dial,"FingerWell",p,.014,.004,_ivory)
		var mark := Label3D.new()
		mark.text = str((digit+1)%10)
		mark.font_size = 34
		mark.outline_size = 0
		mark.pixel_size = .00038
		mark.modulate = Color("#2c2524")
		mark.shaded = true
		mark.double_sided = false
		mark.position = p + Vector3.UP*.0026
		mark.rotation.x = -PI/2.0
		dial.add_child(mark)
	var stopper := _box(dial,"FingerStop",Vector3(.076,.024,.042),Vector3(.009,.022,.037),_metal)
	stopper.rotation.y = -.55

	receiver = Node3D.new()
	receiver.name = "Receiver"
	receiver.position = REST
	add_child(receiver)
	_box(receiver,"Grip",Vector3(0,.034,0),Vector3(.229,.036,.050),_black)
	for side in [-1., 1.]:
		var bend := _box(receiver,"Shoulder",Vector3(side*.111,.025,0),Vector3(.077,.050,.050),_black)
		bend.rotation.z = -side*.34
		var end := Vector3(side*.145,-.003,0)
		var cup := round_part(receiver,"MoldedCup",end,.052,.039,_black)
		cup.rotation.z = side*.15
		round_part(receiver,"ReceiverInset",end-Vector3.UP*.021,.041,.007,_rubber)
		for i in range(6):
			var a := TAU * float(i)/6.0
			round_part(receiver,"ReceiverPort",end+Vector3(cos(a)*.013,-.025,sin(a)*.013),.0023,.002,_black)
	round_part(receiver,"FlexSleeve",Vector3(-.178,-.017,.004),.012,.022,_rubber).rotation.z = PI/2.0
	_cord = MeshInstance3D.new()
	_cord.name = "ExtendedCoil"
	_cord.mesh = _cord_mesh
	_cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cord)
	_draw_cord()


func lift_to(ear: Node3D, hold: Transform3D) -> void:
	rested = false
	var cradle := receiver.global_transform
	var over_cradle := cradle.translated(Vector3.UP*.19)
	# Lift above the cradle first. Then track the moving look anchor while
	# swinging toward the ear, rather than finishing at a stale point in space.
	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(receiver,"global_transform",over_cradle,.13)
	t.tween_method(func(weight: float):
		var pose := over_cradle.interpolate_with(ear.global_transform*hold,weight)
		pose.origin.y += sin(PI*weight)*.11
		receiver.global_transform = pose
	,0.,1.,.30)
	await t.finished
	receiver.reparent(ear,true)
	receiver.transform = hold


func put_down() -> void:
	var home := global_transform * Transform3D(Basis.IDENTITY,REST)
	var t := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(receiver,"global_transform",home.translated(Vector3.UP*.19),.33)
	t.tween_property(receiver,"global_transform",home,.15)
	await t.finished
	receiver.transform = Transform3D(Basis.IDENTITY,REST)
	rested = true
	_draw_cord()

func _process(_delta: float) -> void:
	if not rested:
		_draw_cord()


func _draw_cord() -> void:
	var from := Vector3(-.184,.032,-.081)
	var to := to_local(receiver.to_global(_cord_end))
	if to.distance_squared_to(_last_socket) < .000004:
		return
	_last_socket = to
	_cord_mesh.clear_surfaces()
	var distance := from.distance_to(to)
	var n := (to-from).normalized()
	var a := n.cross(Vector3.FORWARD).normalized()
	if a.length_squared() < .02:
		a = n.cross(Vector3.UP).normalized()
	var b := n.cross(a)
	var points: Array[Vector3] = []
	for i in range(145):
		var w := float(i)/144.
		var phase := w*TAU*11.0
		var pinch := smoothstep(0.,.11,w) * (1.-smoothstep(.88,1.,w))
		var rad := lerpf(.013,.006,smoothstep(.13,1.3,distance))
		var sag := minf(distance*.19,.26)
		if rested:
			sag = .019
		var point := from.lerp(to,w) + (a*cos(phase)+b*sin(phase))*rad*pinch
		point.y -= sin(PI*w)*sag
		points.append(point)
	_cord_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _rubber)
	for i in range(points.size()-1):
		var p := points[i]
		var q := points[i+1]
		for side in range(4):
			var s := float(side)*PI*.5
			var v := (a*cos(s)+b*sin(s))*.0030
			var u := (a*cos(s+PI*.5)+b*sin(s+PI*.5))*.0030
			for vertex in [p+v,q+v,p+u,p+u,q+v,q+u]:
				_cord_mesh.surface_set_normal((u+v).normalized())
				_cord_mesh.surface_add_vertex(vertex)
	_cord_mesh.surface_end()


func _material(color: Color, rough: float, metal: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	return mat


func _new_part(parent: Node3D, label: String, at: Vector3, mesh: Mesh, material: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	part.name = label
	part.mesh = mesh
	part.material_override = material
	part.position = at
	parent.add_child(part,true)
	return part


func _box(parent: Node3D,label: String, at: Vector3, dimensions: Vector3, material: Material) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = dimensions
	return _new_part(parent,label,at,box,material)


func round_part(parent: Node3D,label: String,at: Vector3,radius: float,height: float,material: Material) -> MeshInstance3D:
	var round_mesh := CylinderMesh.new()
	round_mesh.top_radius = radius
	round_mesh.bottom_radius = radius*1.035
	round_mesh.height = height
	round_mesh.radial_segments = 28 if radius > .019 else 12
	round_mesh.rings = 1
	return _new_part(parent,label,at,round_mesh,material)


func _shell(parent: Node3D,label: String,at: Vector3,base: Vector2,top: Vector2,height: float,material: Material) -> void:
	var ctx := SurfaceTool.new()
	ctx.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array[PackedVector3Array] = []
	for output in [[base*.93,0.], [base,.013], [top*1.09,height*.86], [top,height]]:
		var size: Vector2 = output[0]
		var y: float = output[1]
		var ring := PackedVector3Array()
		for i in range(24):
			var a := TAU*float(i)/24.
			var x := cos(a)
			var z := sin(a)
			ring.append(Vector3(signf(x)*pow(absf(x),.44)*size.x*.5,y,signf(z)*pow(absf(z),.44)*size.y*.5))
		rings.append(ring)
	for k in range(3):
		for i in range(24):
			var j := (i+1)%24
			for vertex in [rings[k][i],rings[k][j],rings[k+1][i],rings[k][j],rings[k+1][j],rings[k+1][i]]:
				ctx.add_vertex(vertex)
	for i in range(24):
		var last := rings[3]
		for vertex in [Vector3.UP*height,last[i],last[(i+1)%24]]:
			ctx.add_vertex(vertex)
	ctx.generate_normals()
	_new_part(parent,label,at,ctx.commit(),material)
