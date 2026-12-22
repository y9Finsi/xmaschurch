extends Node3D

## 360-градусное кольцо дальних гор вокруг игрока.

@export_group("Camera Binding")
@export var camera_path: NodePath
@export var follow_camera_xz: bool = true

@export_group("Ambient Drift")
@export var drift_speed: float = 0.0

var _camera: Camera3D
var _ring: MeshInstance3D
var _base_y: float = 0.0


func _ready() -> void:
	_base_y = global_position.y
	_ring = get_node_or_null("MountainRing360") as MeshInstance3D
	_resolve_camera()


func _process(delta: float) -> void:
	if not is_instance_valid(_camera):
		_resolve_camera()
	if follow_camera_xz and is_instance_valid(_camera):
		global_position = Vector3(_camera.global_position.x, _base_y, _camera.global_position.z)
	if is_instance_valid(_ring) and absf(drift_speed) > 0.0001:
		_ring.rotate_y(drift_speed * delta)


func _resolve_camera() -> void:
	if not camera_path.is_empty():
		_camera = get_node_or_null(camera_path) as Camera3D
	if not is_instance_valid(_camera):
		_camera = get_viewport().get_camera_3d()
