@tool
extends StaticBody3D

const POSES := [0., 1., -.62, .52]
var statue := MeshInstance3D.new()
var barrier := BoxShape3D.new()
var pose := 0
var seen := false

func setup(mesh: Mesh, model: Transform3D, yaw: float) -> void:
	statue.mesh = mesh
	statue.transform = Transform3D(Basis(Vector3.UP,-PI*.5).scaled(Vector3.ONE*.78),Vector3.ZERO)*model
	statue.extra_cull_margin = 1.
	add_child(statue)
	rotation.y = yaw
	var shape := CollisionShape3D.new()
	barrier.size = Vector3(1.84,4.,1.84)
	shape.shape = barrier
	shape.position.y = 2.
	add_child(shape)

# A conservative cylinder encloses every orientation, including the wing tips.
# Only move if one frustum plane excludes the entire cylinder.
func hidden_from(planes: Array[Plane], at: Vector3) -> bool:
	for plane in planes:
		var n := plane.normal
		var support := 2.25*absf(n.y)+2.*Vector2(n.x,n.z).length()
		if plane.distance_to(at+Vector3.UP*2.25)>support:
			return true
	return false

func watch(planes: Array[Plane], eye: Vector3) -> void:
	if not hidden_from(planes,global_position):
		seen = true
		return
	var offset := eye-global_position
	if offset.length_squared()>28.*28.:
		return
	rotation.y = atan2(offset.x,offset.z)
	if seen:
		seen = false
		pose = (pose+1)%POSES.size()
		statue.set_instance_shader_parameter("pose",POSES[pose])
	reset_physics_interpolation()

func seal(at: Vector3) -> void:
	global_position = at
	rotation.y = PI
	pose = 1
	statue.set_instance_shader_parameter("pose",POSES[pose])
	barrier.size = Vector3(4.25,4.,1.9)
	reset_physics_interpolation()
