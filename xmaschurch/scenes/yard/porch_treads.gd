@tool
extends Node3D
## Round only the walking corners of the visible porch stock. The original
## treads, approach prompts and physics stay at exactly the authored heights.
const WOOD := preload("res://assets/materials/finish_library/porch_timber.tres")

func _ready() -> void:
	# Recess the leaf behind a continuous jamb and cap. The player ray
	# passes between the posts to the portal at the face of the leaf.
	for side in [-1.,1.]:
		_frame(Vector3(.226+side*.551,1.43,-.103), Vector3(.132,2.14,.24),WOOD)
		_frame(Vector3(.226+side*.484,1.43,-.075), Vector3(.026,2.01,.085),IRON)
	_frame(Vector3(.226,2.48,-.092),Vector3(1.32,.16,.24),WOOD)
	var material := WOOD.duplicate() as ShaderMaterial
	material.set_shader_parameter("grain_axis", 1)
	material.set_shader_parameter("varied_instances", true)
	material.set_shader_parameter("repeats_per_metre", Vector2(.98,1.33))
	material.set_shader_parameter("tint", Color(.89,.87,.81))
	for part: String in ["Ступень 1","Ступень 2","Ступень 3"]:
		var tread := get_node(part) as MeshInstance3D
		var source := tread.mesh as BoxMesh
		if source:
			tread.mesh = _chamfered(source.size, material)

func _chamfered(size: Vector3, material: Material) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(material)
	var half := size*.5
	# The narrow iron stops are only .026m wide. A fixed .014m
	# bevel inverts their top polygon (past the actual half-width).
	var bevel := minf(.014, minf(half.x, minf(half.y, half.z)) * .48)
	var corners := [
		Vector3(-half.x,-half.y,-half.z), Vector3(-half.x,-half.y,half.z),
		Vector3(half.x,-half.y,half.z), Vector3(half.x,-half.y,-half.z),
	]
	var shoulders: Array[Vector3] = []
	var tops: Array[Vector3] = []
	for c: Vector3 in corners:
		shoulders.append(Vector3(c.x,half.y-bevel,c.z))
		tops.append(Vector3(c.x-signf(c.x)*bevel,half.y,c.z-signf(c.z)*bevel))
	for i in 4:
		var j := (i+1)%4
		_face(st, corners[i], shoulders[i], shoulders[j], corners[j])
		_face(st, shoulders[i], tops[i], tops[j], shoulders[j])
	_face(st,tops[0],tops[3],tops[2],tops[1])
	_face(st,corners[0],corners[1],corners[2],corners[3])
	return st.commit()

func _face(st: SurfaceTool,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	var n := (c-a).cross(b-a).normalized()
	for p in [a,b,c,a,c,d]:
		st.set_normal(n)
		st.add_vertex(p)

const IRON := preload("res://assets/materials/finish_library/forged_iron.tres")

func _frame(at: Vector3, size: Vector3, finish: Material) -> void:
	var part := MeshInstance3D.new()
	part.mesh = _chamfered(size,finish)
	part.position = at
	add_child(part)
