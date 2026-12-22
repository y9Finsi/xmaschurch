extends Node3D
## A view-only continuation of the estate under the apartment set. It reuses
## the real courtyard panel-block modules (distant mode, no collision).
## The two facades are offset both in depth and laterally, not one photo card.
const VIEW_LIGHT_LAYER := 1 << 8


func _ready() -> void:
	_dress_court()
	for visual in find_children("*", "GeometryInstance3D", true, false):
		var mesh := visual as GeometryInstance3D
		mesh.set_layer_mask_value(9, true)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	$CourtyardMoon.light_cull_mask = VIEW_LIGHT_LAYER

var _parts: Array[Transform3D] = []
var _colors: Array[Color] = []

func _piece(at: Vector3, size: Vector3, color: Color, basis := Basis.IDENTITY) -> void:
	_parts.append(Transform3D(basis.scaled_local(size), at))
	_colors.append(color)

func _line(a: Vector3, b: Vector3, diameter: float) -> void:
	_piece((a+b)*.5,Vector3(diameter,a.distance_to(b),diameter),Color("292931"),
		Basis(Quaternion(Vector3.UP,(b-a).normalized())))

func _lamp(at: Vector3, tint: Color) -> void:
	_line(at,at+Vector3.UP*5.3,.104)
	var head := at+Vector3(1.1,5.12,0)
	_line(at+Vector3.UP*4.82,head,.063)
	_piece(head,Vector3(.68,.15,.29),Color("42474e"))
	var bulb := MeshInstance3D.new()
	var lens := BoxMesh.new()
	lens.size = Vector3(.54,.07,.23)
	var glass := StandardMaterial3D.new()
	glass.emission_enabled = true
	glass.emission = tint
	glass.emission_energy_multiplier = 7.0
	lens.material = glass
	bulb.mesh = lens
	bulb.position = head-Vector3.UP*.099
	add_child(bulb)
	var pool := SpotLight3D.new()
	pool.position = head-Vector3.UP*.22
	pool.light_color = tint
	pool.light_energy = 2.45
	pool.spot_angle = 49.
	pool.spot_range = 9.8
	pool.rotation.x = -1.37
	pool.light_cull_mask = VIEW_LIGHT_LAYER
	add_child(pool)

func _dress_court() -> void:
	var first := Vector3(-11,-2.88,2.8)
	var last := Vector3(-17,-2.88,-10.2)
	_lamp(first,Color("ffd197"))
	_lamp(last,Color("cedfff"))
	for h: float in [5.17,4.97]:
		var prev := first+Vector3.UP*h
		for i in range(1,13):
			var t := i/12.0
			var point := first.lerp(last,t)+Vector3.UP*(h-2.15*t*(1.-t))
			_line(prev,point,.026)
			prev = point
	var iron := Color("394049")
	var snow := Color("bccee3")
	for z: float in [-5.5,1.1,6.5]:
		var seat := Vector3(-9.45,-2.45,z)
		for side: float in [-.85,.85]:
			_piece(seat+Vector3(.0,-.22,side),Vector3(.37,.45,.09),iron)
			_piece(seat+Vector3(-.23,.23,side),Vector3(.08,.51,.08),iron)
		_piece(seat,Vector3(.51,.1,2.25),Color("644634"))
		_piece(seat+Vector3(0,.08,0),Vector3(.52,.075,2.27),snow)
		_piece(seat+Vector3(-.24,.4,0),Vector3(.08,.21,2.25),Color("674533"))
	for z: float in [-1.5, 6.8, -9.2]:
		var tree := $CourtyardTree.duplicate() as Node3D
		tree.position = Vector3(-20.8+z*.35,-2.9,z)
		tree.scale *= 1.36+z*.035
		add_child(tree)
	# Two compacted tracks along the access road, broken by the footpath.
	for z: float in [-12., 6.]:
		for x: float in [-15.4,-13.9]:
			_piece(Vector3(x,-2.861,z),Vector3(.29,.031,15.),Color("8895aa"))
	# Thin leafless branches break up the skyline without hiding lit windows.
	for origin in [Vector3(-10,-2.89,-6.35),Vector3(-15,-2.89,6.0)]:
		var trunk: Vector3 = origin
		for i in 7:
			var tip := trunk+Vector3(.09*sin(i),1.29,.17*cos(i))
			_line(trunk,tip,.19-.022*i)
			for sign_z: float in [-1.,1.]:
				var branch := tip
				for j in 3:
					var fork := branch+Vector3(.32*sin(i*2+j),.42+j*.19,sign_z*(.83-.075*i))
					_line(branch,fork,.068-.024*j)
					_line(fork,fork+Vector3(.2,.63,sign_z*.08),.019)
					branch = fork
			trunk = tip
	var mesh := BoxMesh.new()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = .84
	mesh.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = mesh
	batch.instance_count = _parts.size()
	for i in _parts.size():
		batch.set_instance_transform(i,_parts[i])
		batch.set_instance_color(i,_colors[i])
	var court := MultiMeshInstance3D.new()
	court.multimesh = batch
	add_child(court)
