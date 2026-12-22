extends Node3D
## Two strings from the corner stones to the outer fence. The dark sockets
## stay in place when the parish lights go out.
var glass := StandardMaterial3D.new()
var pools: Array[SpotLight3D] = []
var _wire: Array[Transform3D] = []
var _bulbs: Array[Transform3D] = []

func _ready() -> void:
	for side in [-1, 1]:
		var start := Vector3(side * 4.4, 5.65, 12.4)
		var end := Vector3(side * 5.1, 3.65, 28.0)
		_segment(end + Vector3.UP*.12, Vector3(end.x,-.3,end.z),.064)
		var last := start
		for i in range(1, 29):
			var t := i / 28.0
			var point := start.lerp(end, t) - Vector3.UP * (4.6*t*(1.0-t))
			_segment(last, point, .014)
			last = point
			if i % 2 == 1:
				var socket := point - Vector3.UP * (.09 + .04*sin(i*5.0))
				_segment(point, socket, .024)
				_segment(socket, socket - Vector3.UP*.084, .046)
				if i + side != 14:
					_bulbs.append(Transform3D(Basis.IDENTITY, socket - Vector3.UP*.141))
				if i in [9, 21]:
					var pool := SpotLight3D.new()
					pool.name = "StringPool%s%d" % ["West" if side < 0 else "East",i]
					pool.position = socket - Vector3.UP*.141
					pool.light_color = Color("ffc080")
					pool.spot_range = 5.5
					pool.spot_angle = 42.
					pool.spot_angle_attenuation = 1.34
					pool.spot_attenuation = 1.17
					pool.light_size = .13
					pool.light_volumetric_fog_energy = .36
					add_child(pool)
					pool.look_at(to_global(Vector3(pool.position.x - side*.93,.06,pool.position.z+.30)))
					pools.append(pool)
	var rubber := StandardMaterial3D.new()
	rubber.albedo_color = Color("211f1a")
	var cylinder := CylinderMesh.new()
	cylinder.radial_segments = 6
	cylinder.height = 1

	_batch(cylinder, _wire, rubber)
	var bulb := SphereMesh.new()
	bulb.radius = .061
	bulb.height = .158
	bulb.radial_segments = 8
	bulb.rings = 4
	glass.albedo_color = Color("c4ae8e")
	glass.emission_enabled = true
	glass.emission = Color("ffb56b")

	_batch(bulb, _bulbs, glass)

func _segment(a: Vector3, b: Vector3, radius: float) -> void:
	var basis := Basis(Quaternion(Vector3.UP,(b-a).normalized()))
	_wire.append(Transform3D(basis.scaled_local(Vector3(radius*2,a.distance_to(b),radius*2)),(a+b)*.5))

func _batch(mesh: Mesh, poses: Array[Transform3D], material: Material) -> void:
	var batch := MultiMeshInstance3D.new()
	var data := MultiMesh.new()
	data.transform_format = MultiMesh.TRANSFORM_3D
	data.mesh = mesh
	data.instance_count = poses.size()
	for i in poses.size():
		data.set_instance_transform(i, poses[i])
	batch.multimesh = data
	batch.material_override = material
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(batch)
