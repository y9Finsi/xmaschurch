extends RefCounted
## Only the inward wall surfaces of the bedroom. Its original wooden
## ceiling slab is intentionally retained, as are the shared wall bodies.
## The existing bedroom GLB has the north/east window openings and two paint
## bands. Reuse its active (already finished) materials, not a substitute tint.
const X_WEST := 9.11
const X_EAST := 14.856
const Z_NORTH := -8.858
const Z_SOUTH := -3.105
const BASE := .019
const DADO := 1.04
const TOP := 3.38
# Exact collision/door opening from Part_X9_* and the two filled jamb walls.
const DOOR_NORTH := -6.26
const DOOR_SOUTH := -4.94
const DOOR_TOP := 2.50
# The author UV in the north/east mesh advances .72 cycles/m on horizontal
# and -.72 cycles/m in height. Preserve that scale and height phase; the
# opposite walls start from the matching corners rather than a new UV island.
const UV_RATE := .72
const WEST_PHASE := 12.937
const SOUTH_PHASE := 4.142


static func apply(room: Node3D) -> void:
	var north := room.get_node_or_null("Обстановка/NorthWallFinish") as MeshInstance3D
	var east := room.get_node_or_null("Обстановка/EastWallFinish") as MeshInstance3D
	if not north or not east or north.mesh.get_surface_count() != 2 or east.mesh.get_surface_count() != 2:
		push_error("Bedroom surface reference is unavailable")
		return
	var finishes: Array[Material] = [north.get_active_material(0), north.get_active_material(1)]
	if not finishes[0] or not finishes[1]:
		push_error("Bedroom window-wall materials are unavailable")
		return
	for i in 2:
		east.set_surface_override_material(i, finishes[i])
	var west := ArrayMesh.new()
	var south := ArrayMesh.new()
	for i in 2:
		var low := BASE if i == 0 else DADO
		var high := DADO if i == 0 else TOP
		var strip := SurfaceTool.new()
		strip.begin(Mesh.PRIMITIVE_TRIANGLES)
		# The old structural infill on either side of the door occupies these
		# exact intervals. No cover is made over the functional 1.32 m opening.
		_west_quad(strip,Z_NORTH,DOOR_NORTH,low,high)
		_west_quad(strip,DOOR_SOUTH,Z_SOUTH,low,high)
		if i == 1:
			_west_quad(strip,DOOR_NORTH,DOOR_SOUTH,DOOR_TOP,TOP)
		strip.generate_tangents()
		strip.set_material(finishes[i])
		strip.commit(west)
		var panel := SurfaceTool.new()
		panel.begin(Mesh.PRIMITIVE_TRIANGLES)
		_quad(panel,Vector3(X_WEST,low,Z_SOUTH),Vector3(X_EAST,low,Z_SOUTH),
			Vector3(X_EAST,high,Z_SOUTH),Vector3(X_WEST,high,Z_SOUTH),Vector3.FORWARD,SOUTH_PHASE,false)
		panel.generate_tangents()
		panel.set_material(finishes[i])
		panel.commit(south)
	_add_finish(room,&"WestWallFinish",west)
	_add_finish(room,&"SouthWallFinish",south)


static func _west_quad(st: SurfaceTool, start: float, finish: float, low: float, high: float) -> void:
	_quad(st,Vector3(X_WEST,low,start),Vector3(X_WEST,low,finish),
		Vector3(X_WEST,high,finish),Vector3(X_WEST,high,start),Vector3.RIGHT,WEST_PHASE,true)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3,
		normal: Vector3, phase: float, west: bool) -> void:
	# Winding follows the desired inward normal, not the outdoor side.
	var order := [a,b,c,a,c,d] if (b-a).cross(c-a).dot(normal) < 0.0 else [a,c,b,a,d,c]
	for point: Vector3 in order:
		st.set_normal(normal)
		st.set_uv(Vector2((point.z if west else point.x)*UV_RATE+phase,-point.y*UV_RATE))
		st.add_vertex(point)


static func _add_finish(room: Node3D, label: StringName, mesh: ArrayMesh) -> void:
	var surface := MeshInstance3D.new()
	surface.name = label
	surface.mesh = mesh
	# The original physical walls already cast their existing shadows.
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(surface)
