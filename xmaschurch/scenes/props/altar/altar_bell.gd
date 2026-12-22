extends StaticBody3D

## Колокольчик у алтаря: E — позвать следующего прихожанина.
## Доступен только когда ConfessionQueue ждёт звонка (WAIT_CALL / PAUSE).

@export var queue_path: NodePath = ^".."
@export var mesh_path: NodePath = ^"Mesh"

var _queue: Node = null
var _mesh: Node3D = null
var _swing_tween: Tween = null


func _ready() -> void:
	_queue = get_node_or_null(queue_path)
	if _queue == null:
		_queue = get_parent()
	_mesh = get_node_or_null(mesh_path) as Node3D
	collision_layer = 2
	collision_mask = 0


func get_prompt() -> String:
	if _queue and _queue.has_method("can_ring") and _queue.can_ring():
		return "[E] Позвонить в колокольчик"
	return ""


func interact() -> void:
	if _queue and _queue.has_method("ring_bell"):
		_queue.ring_bell()
		_swing()


func _swing() -> void:
	if _mesh == null:
		return
	if _swing_tween and _swing_tween.is_valid():
		_swing_tween.kill()
	_mesh.rotation = Vector3.ZERO
	_swing_tween = create_tween()
	_swing_tween.tween_property(_mesh, "rotation:z", 0.35, 0.08)
	_swing_tween.tween_property(_mesh, "rotation:z", -0.25, 0.1)
	_swing_tween.tween_property(_mesh, "rotation:z", 0.12, 0.1)
	_swing_tween.tween_property(_mesh, "rotation:z", 0.0, 0.12)
