extends RigidBody3D

## Подбираемый предмет в духе Chilla's Art: E — взять, удержание E в воздух — выкинуть.

@export var item_id: String = "toast"
@export var prompt_text: String = "Взять предмет"
@export var active_day: int = -1
## Church water is request-gated; the rectory glass is not part of that queue.
@export var requires_active_water_request := true

var is_held: bool = false
var _home_transform: Transform3D
var _home_parent: Node


func _ready() -> void:
	_home_transform = global_transform
	_home_parent = get_parent()


func get_prompt() -> String:
	if is_held:
		return ""
	if GameState.day == 1 and (item_id in ["toast", "toasted_toast"] \
			or (item_id == "water" and not requires_active_water_request and GameState.phase == GameState.Phase.DAY)):
		return ""
	if item_id == "water" and requires_active_water_request:
		if not is_instance_valid(_home_parent) or not _home_parent.has_method("is_request_active") or not _home_parent.is_request_active("water"):
			return ""
	return "[E] " + prompt_text


func interact(player: Node = null) -> void:
	if player == null or get_prompt().is_empty():
		return
	if player.has_method("hold_item"):
		player.hold_item(self)


func on_picked_up(slot: Node3D) -> void:
	is_held = true
	freeze = true
	collision_layer = 0
	collision_mask = 0
	if get_parent():
		get_parent().remove_child(self)
	slot.add_child(self)
	transform = Transform3D.IDENTITY


func on_dropped(drop_transform: Transform3D, impulse: Vector3) -> void:
	is_held = false
	var target_parent: Node = _home_parent if is_instance_valid(_home_parent) else get_tree().current_scene
	if get_parent():
		get_parent().remove_child(self)
	target_parent.add_child(self)
	if item_id == "water":
		global_transform = _home_transform
		collision_layer = 1
		collision_mask = 1
		freeze = true
		return
	global_transform = drop_transform
	collision_layer = 1
	collision_mask = 1
	freeze = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	apply_central_impulse(impulse)


func reset_to_home() -> void:
	is_held = false
	if get_parent() != _home_parent and is_instance_valid(_home_parent):
		if get_parent():
			get_parent().remove_child(self)
		_home_parent.add_child(self)
	global_transform = _home_transform
	collision_layer = 1
	collision_mask = 1
	freeze = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	visible = true
