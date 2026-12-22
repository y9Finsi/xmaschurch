extends MeshInstance3D
## Fitted coat sewn from the returned WRAD wrist/forearm/upper arm joints.
## This volume is independent of the hand atlas; it isn't skin painted gray.

const Fabric := preload("res://scenes/dreams/snow_road/glass_coat_fabric.gdshader")
const SIDES := 14
const PATCH := [Vector2i(0,0),Vector2i(1,0),Vector2i(1,1),Vector2i(0,0),Vector2i(1,1),Vector2i(0,1)]
const RADII := [ .028, .032, .033, .036, .044, .048, .055, .058, .061, .066, .061 ]
const RELIEF := [ .025, .018, .020, .032, .042, .052, .059, .064, .052, .049, .021 ]
var _tube := ImmediateMesh.new()
var _finish := ShaderMaterial.new()


func _ready() -> void:
	name = "WinterCoatSleeveAndCuff"
	mesh = _tube
	_finish.shader = Fabric
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	top_level = true
	hide()


func drape(wrist: Transform3D, elbow: Vector3, shoulder: Vector3, fold: float) -> void:
	var palm := wrist.origin
	var toward_hand := elbow.direction_to(palm)
	var toward_elbow := shoulder.direction_to(elbow)
	if toward_hand.length_squared() < .1 or toward_elbow.length_squared() < .1:
		return
	global_transform = Transform3D(Basis.IDENTITY,palm)
	var bow := elbow-palm
	var upper := shoulder-palm
	var before := bow+toward_hand*.054
	var after := bow-toward_elbow*.066
	var centers: Array[Vector3] = [
		toward_hand*.002, -toward_hand*.008, -toward_hand*.019, -toward_hand*.041,
		bow+toward_hand*.129, bow+toward_hand*.085, before,
		(before+2.*bow+after)*.25, after, upper+toward_elbow*.057, upper-toward_elbow*.042,
	]
	var rings: Array[PackedVector3Array] = []
	var normals: Array[PackedVector3Array] = []
	var seam := PackedFloat32Array([0.,.012,.023,.044,.095,.138,.17,.214,.266,.368,.49])
	var fold_bias := clampf(fold,0.,1.)
	# Transport the rib direction from wrist to elbow: the seam stays sewn
	# to the same side on pronation, rather than jumping across the garment.
	var carried := wrist.basis.z.slide(toward_hand).normalized()
	if carried.length_squared() < .6:
		carried = Vector3.UP.slide(toward_hand).normalized()
	for i in centers.size():
		var axis := (centers[mini(i+1,centers.size()-1)]-centers[maxi(0,i-1)]).normalized()
		carried = carried.slide(axis).normalized()
		if carried.length_squared() < .6:
			var fallback := Vector3.RIGHT if absf(axis.x)<.83 else Vector3.UP
			carried = fallback.slide(axis).normalized()
		var across := axis.cross(carried).normalized()
		var ring := PackedVector3Array()
		var out := PackedVector3Array()
		var radius := float(RADII[i])
		for j in range(SIDES+1):
			var angle := float(j%SIDES)/SIDES*TAU
			var wave := 1.+float(RELIEF[i])*(sin(3.*angle+.73*i)+.37*cos(5.*angle-.67*i))*(1.+fold_bias*.21)
			var edge := carried*cos(angle)+across*(.83*sin(angle))
			ring.append(centers[i]+edge*radius*wave)
			out.append((carried*cos(angle)+across*(sin(angle)/.83)).normalized())
		rings.append(ring)
		normals.append(out)
	_tube.clear_surfaces()
	_tube.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_finish)
	for i in rings.size()-1:
		for j in SIDES:
			for corner: Vector2i in PATCH:
				var ii: int = i+corner.x
				var jj: int = j+corner.y
				_tube.surface_set_uv(Vector2(float(jj)/SIDES,seam[ii]))
				_tube.surface_set_normal(normals[ii][jj])
				_tube.surface_add_vertex(rings[ii][jj])
	_tube.surface_end()
