extends RefCounted
## The structural EastWing partitions are also the substrate of the bedroom
## and kitchen. Face only their corridor side with the actual parish brick.
## Keep the timbers, door leaves and jamb returns, all collisions and shadows.
const STONE := preload("res://assets/materials/temple_structure/brick_infill.tres")
const FACE_X := 8.895 # 5 mm inward from the existing x=8.9 wall surface.
const FLOOR_Y := 0.008
const CEILING_Y := 3.382
const DOOR_TOP := 2.50
const READING_LAMP_SCALE := 1.03


static func apply(wing: Node3D) -> void:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Union of the five Part_X9 walls and the two large bedroom jamb fills.
	# Their 1.32 m openings are exactly [-6.26,-4.94] and [-.66,.66].
	for span: Vector2 in [Vector2(-8.87,-6.26),Vector2(-4.94,-.66),Vector2(.66,2.87)]:
		_wall_quad(strip,span.x,span.y,FLOOR_Y,CEILING_Y)
	for span: Vector2 in [Vector2(-6.26,-4.94),Vector2(-.66,.66)]:
		_wall_quad(strip,span.x,span.y,DOOR_TOP,CEILING_Y)
	strip.generate_tangents()
	strip.set_material(STONE)
	var facing := MeshInstance3D.new()
	facing.name = &"ParishStonePartitionFinish"
	facing.mesh = strip.commit()
	facing.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	wing.get_node("Коридор").add_child(facing)
	_reuse_bedroom_lamp(wing)


static func _wall_quad(st: SurfaceTool, start: float, finish: float, low: float, high: float) -> void:
	var a := Vector3(FACE_X,low,start)
	var b := Vector3(FACE_X,low,finish)
	var c := Vector3(FACE_X,high,finish)
	var d := Vector3(FACE_X,high,start)
	# Clockwise towards corridor (-X); the material uses metric world UV.
	for p: Vector3 in [a,c,b,a,d,c]:
		st.set_normal(Vector3.LEFT)
		st.set_uv(Vector2(p.z,-p.y)/6.0)
		st.add_vertex(p)


static func _reuse_bedroom_lamp(wing: Node3D) -> void:
	var reading := wing.get_node_or_null("Спальня/Обстановка/ReadingLamp") as MeshInstance3D
	var slot := wing.get_node_or_null("Кабинет/Письменный стол/Настольная лампа") as Node3D
	if not reading or not reading.mesh or not slot:
		push_error("Rectory reading lamp reference unavailable")
		return
	var desk := slot.find_child("Lamp",true,false) as MeshInstance3D
	if not desk:
		push_error("Rectory desktop lamp visual unavailable")
		return
	# The authored bedroom mesh is already in its room-space coordinates.
	# Make its footprint centre the desk anchor without modifying vertex data.
	# Its active finished surfaces are reused, including brass and shade.
	var bounds := reading.mesh.get_aabb()
	var foot := bounds.get_center()
	foot.y = bounds.position.y
	var scale := Vector3.ONE * READING_LAMP_SCALE / slot.scale.abs()
	desk.mesh = reading.mesh
	desk.material_override = null
	desk.material_overlay = null
	for i in reading.mesh.get_surface_count():
		desk.set_surface_override_material(i,reading.get_active_material(i))
	desk.transform = Transform3D(Basis.IDENTITY.scaled(scale),-foot*scale)
	# Preserve the existing x/z and yaw, seat on the old 778 mm desk top.
	slot.position.y = .778
