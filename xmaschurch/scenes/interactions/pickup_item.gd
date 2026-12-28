extends RigidBody3D

## Подбираемый предмет в духе Chilla's Art: E — взять, удержание E в воздух — выкинуть.

const Breakfast := preload("res://scenes/living_wing/breakfast_rules.gd")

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
	if is_held or (active_day >= 0 and GameState.day != active_day):
		return ""
	if item_id in ["toast", "toasted_toast"] and not Breakfast.is_open():
		return ""
	if item_id == "water" and not requires_active_water_request and GameState.day == 1 and GameState.phase == GameState.Phase.DAY:
		return ""
	if item_id == "water" and requires_active_water_request:
		if not is_instance_valid(_home_parent) or not _home_parent.has_method("is_request_active") or not _home_parent.is_request_active("water"):
			return ""
	var actor := get_tree().get_first_node_in_group(&"player") if is_inside_tree() else null
	if is_instance_valid(actor) and actor.has_scripted_hands():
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
	if get_parent() == null:
		slot.add_child(self)
	elif get_parent() != slot:
		# Preserve scene ownership and unique names for cross-room quest props.
		reparent(slot, false)
	transform = Transform3D.IDENTITY


func on_dropped(drop_transform: Transform3D, impulse: Vector3) -> void:
	is_held = false
	var target_parent: Node = _home_parent if is_instance_valid(_home_parent) else get_tree().current_scene
	if get_parent() != target_parent:
		reparent(target_parent, false)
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
		if get_parent() == null:
			_home_parent.add_child(self)
		else:
			reparent(_home_parent, false)
	global_transform = _home_transform
	collision_layer = 1
	collision_mask = 1
	freeze = false
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	visible = true
