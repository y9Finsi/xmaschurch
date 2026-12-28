extends Node3D
## Four physical-looking pieces leave a specific fir bough when the axe hits.
## This is decoration, not a Rigidbody: no shape, camera, interaction, or
## timeline change. Every piece remains lit by the same lamp/rim as the tree.

const XZ := [
	Vector2(-.06,.014), Vector2(.026,.052), Vector2(.066,-.014), Vector2(-.016,-.046)
]
const SIZE := [
	Vector3(.118,.073,.087), Vector3(.172,.105,.132),
	Vector3(.101,.054,.073), Vector3(.078,.052,.064)
]
const FAN := [
	Vector3(1.09,-.07,.42), Vector3(.64,-.16,.72),
	Vector3(.21,-.06,.95), Vector3(-.25,-.24,.58)
]
const DELAYS := [.0,.027,.051,.076]
const DIE_S := .91
static var _chunk: ArrayMesh
var _bough: Node3D
var _branch_offset: Vector3
var _floor: float
var _age := 0.
var _arm := 1.
var _pieces: Array[MeshInstance3D] = []
var _starts: PackedVector3Array = []
var _rotations: PackedVector3Array = []

static func cast(parent: Node3D, bough: Node3D, chop: int, snow_contact: float) -> void:
	# These points are under two adjacent sections of the same visible
	# south-east bough. Sockets verified on the resized tree’s opaque
	# needles (measured alpha rather than the foliage card bounding box).
	var release := new()
	release.name = &"BoughSnowRelease"
	release._bough = bough
	release._branch_offset = Vector3(.60,2.034,.67) if chop == 1 else Vector3(.66,2.2805,.85)
	release._arm = 1.0 if chop == 1 else .79
	release._floor = snow_contact
	parent.add_child(release)

func _ready() -> void:
	if _chunk == null:
		_chunk = _crust()
	for i in FAN.size():
		var item := MeshInstance3D.new()
		item.name = "LooseSnow%d" % i
		item.mesh = _chunk
		item.layers = 33 # default, plus the very same PineRim mask as the fir
		item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		item.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		item.scale = SIZE[i] * .68
		item.visible = false
		_pieces.append(item)
		_starts.append(Vector3.INF)
		_rotations.append(Vector3(-.46+.27*i,.75*i,-.16+i*.21))
		add_child(item)
	_advance(0.)

func _process(delta: float) -> void:
	_advance(delta)

func _advance(delta: float) -> void:
	_age += delta
	for i in _pieces.size():
		var age: float = _age - DELAYS[i]
		if age < 0.:
			continue
		var piece := _pieces[i]
		if not _starts[i].is_finite():
			var on_branch := _branch_offset + Vector3(XZ[i].x, i*.018, XZ[i].y)
			_starts[i] = _bough.to_global(on_branch) if is_instance_valid(_bough) else global_position + on_branch
		var size: Vector3 = SIZE[i]
		var origin := _starts[i]
		var velocity: Vector3 = FAN[i] * _arm
		var half_height := size.y*.42
		var airtime := (velocity.y + sqrt(maxf(.01, velocity.y*velocity.y + 16.4 * (origin.y-_floor-half_height)))) / 8.2
		var t := minf(age,airtime)
		var drift := Vector3(0.,-4.1*t*t,0.)
		var sink := .082*smoothstep(0.,.14,maxf(0.,age-airtime))
		piece.global_position = origin + velocity*t + drift - Vector3.UP*sink
		piece.rotation = _rotations[i] + Vector3(2.8-i*.54,-1.57+i*.45,.67+i*.32)*t
		piece.scale = size * (.68 * (1.0-smoothstep(airtime,airtime+.14,age)))
		piece.visible = age < airtime+.14
	if _age >= DIE_S:
		queue_free()

static func _crust() -> ArrayMesh:
	# Fractured snow crust: asymmetrical slab with a torn granular underside.
	# No alpha billboard, flat white disc, spherical geometry, or emission.
	var points := PackedVector3Array([
		Vector3(-.52,-.04,-.20),Vector3(-.43,.30,.22),Vector3(-.15,.55,-.28),
		Vector3(.32,.48,-.38),Vector3(.49,.20,.23),Vector3(.18,.38,.47),
		Vector3(-.28,-.35,.33),Vector3(.12,-.49,.14),Vector3(.43,-.24,-.18),
		Vector3(-.23,-.31,-.39)
	])
	var faces := PackedInt32Array([
		0,2,1, 2,5,1, 2,3,5, 3,4,5, 3,8,4, 3,9,8, 3,2,9,
		2,0,9, 0,1,6, 0,6,9, 1,5,6, 5,4,6, 6,4,7, 4,8,7, 9,6,7, 9,7,8
	])
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = .99
	mat.metallic_specular = .12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	for i in range(0, faces.size(), 3):
		var a := points[faces[i]]
		var b := points[faces[i+1]]
		var c := points[faces[i+2]]
		var n := (c-a).cross(b-a).normalized()
		if n.dot(a + b + c) < 0.:
			var swap := b
			b = c
			c = swap
			n = -n
		var snow_tone := Color(.54,.63,.72).lerp(Color(.93,.95,.96),smoothstep(-.63,.59,n.y))
		for vertex: Vector3 in [a,b,c]:
			st.set_color(snow_tone.lerp(Color(.81,.88,.93),clampf(vertex.z*.21+.12,0.,.31)))
			st.set_normal(n)
			st.add_vertex(vertex)
	return st.commit()
