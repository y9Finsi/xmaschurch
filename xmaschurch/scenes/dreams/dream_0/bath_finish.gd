
extends Node3D
## Dream 1 fitted bathroom details. The original ColTub body owns the route;
## there is no collision on the cast enamel, caulk or drain.
const OPAQUE_FINISH := preload("res://scenes/dreams/dream_opaque_finish.gd")
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")

func _ready() -> void:
	var porcelain: Material = $TubFront.get_active_material(0)
	var tin: Material = $Riser.get_active_material(0)
	for piece in [$TubFront, $TubBack, $TubBottom, $TubEnd0, $TubEnd1]:
		piece.hide()
	var vessel := MeshInstance3D.new()
	vessel.name = "CastEnamelTub"
	vessel.position = Vector3(1.66, 0.0, -5.319)
	vessel.mesh = _vessel()
	vessel.material_override = porcelain
	add_child(vessel)
	var caulk := OPAQUE_FINISH.aged_caulk()
	_box("AgedCaulk", Vector3(1.66, .557, -5.699), Vector3(1.665, .021, .030), .009, caulk)
	var plug := CylinderMesh.new()
	plug.top_radius = .027
	plug.bottom_radius = .031
	plug.height = .006
	plug.radial_segments = 12
	plug.rings = 0
	var drain := MeshInstance3D.new()
	drain.name = "TubDrain"
	drain.mesh = plug
	drain.material_override = tin
	drain.position = Vector3(2.155, .170, -5.319)
	add_child(drain)
	var bore := StandardMaterial3D.new()
	bore.albedo_color = Color("#253033")
	bore.roughness = .95
	_box("DrainSlotsH", Vector3(2.155, .174, -5.319), Vector3(.031, .001, .004), .0004, bore)
	_box("DrainSlotsV", Vector3(2.155, .175, -5.319), Vector3(.004, .001, .031), .0004, bore)


func _box(label: String, at: Vector3, size: Vector3, bevel: float, finish: Material) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.position = at
	part.mesh = FORM.bevel_box(size, bevel)
	part.material_override = finish
	add_child(part)


func _vessel() -> ArrayMesh:
	# Half-width, half-depth, corner radius, height, normal along the
	# rounded-rectangle spoke, vertical normal. Twenty-eight authored facets.
	var rings := [
		Vector4(.816, .341, .081, .027), Vector4(.861, .372, .089, .494),
		Vector4(.887, .385, .091, .541), Vector4(.878, .384, .089, .563),
		Vector4(.844, .364, .086, .574), Vector4(.792, .321, .099, .570),
		Vector4(.761, .283, .109, .546), Vector4(.734, .264, .131, .502),
		Vector4(.647, .209, .153, .228), Vector4(.615, .181, .155, .181),
		Vector4(.555, .145, .133, .165),
	]
	var profile := [
		Vector2(1, -.09), Vector2(1, -.075), Vector2(.94, .31),
		Vector2(.60, .8), Vector2(.10, 1), Vector2(-.41, .91),
		Vector2(-.85, .52), Vector2(-.94, .35), Vector2(-.85, .53),
		Vector2(-.48, .88), Vector2(0, 1),
	]
	var positions: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	for r in rings.size():
		var ring: Vector4 = rings[r]
		var section := PackedVector3Array()
		var directions := PackedVector3Array()
		for corner in 4:
			var sx := 1.0 if corner == 0 or corner == 3 else -1.0
			var sz := 1.0 if corner < 2 else -1.0
			for point in 7:
				var angle := (corner + point / 6.0) * PI * .5
				var ray := Vector2(cos(angle), sin(angle))
				section.append(Vector3(sx * (ring.x - ring.z) + ray.x * ring.z, ring.w,
					sz * (ring.y - ring.z) + ray.y * ring.z))
				var n: Vector2 = profile[r]
				directions.append(Vector3(ray.x * n.x, n.y, ray.y * n.x).normalized())
		positions.append(section)
		normals.append(directions)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in range(positions.size() - 1):
		for i in positions[r].size():
			var j := (i + 1) % positions[r].size()
			_face(st, positions[r][i], positions[r][j], positions[r+1][i], normals[r][i], normals[r][j], normals[r+1][i])
			_face(st, positions[r][j], positions[r+1][j], positions[r+1][i], normals[r][j], normals[r+1][j], normals[r+1][i])
	var base: PackedVector3Array = positions.back()
	for i in base.size():
		var j := (i + 1) % base.size()
		_face(st, Vector3(0, .165, 0), base[i], base[j], Vector3.UP, Vector3.UP, Vector3.UP)
	st.index()
	return st.commit()


func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3) -> void:
	_write(st, a, na)
	if (b-a).cross(c-a).dot(na+nb+nc) > 0.0:
		_write(st, c, nc)
		_write(st, b, nb)
	else:
		_write(st, b, nb)
		_write(st, c, nc)


func _write(st: SurfaceTool, p: Vector3, n: Vector3) -> void:
	st.set_normal(n)
	st.set_uv(Vector2(p.x, p.z))
	st.add_vertex(p)

