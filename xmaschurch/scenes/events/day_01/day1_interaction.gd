extends StaticBody3D
## Raycast-only fixture. The visible table/chair keeps its own physical shell.

var routine: Node
var action: StringName


func get_prompt() -> String:
	return routine.action_prompt(action) if is_instance_valid(routine) else ""


func interact(player: Node = null) -> void:
	if is_instance_valid(routine) and is_instance_valid(player):
		routine.take_action(action, player)


func requires_hold() -> bool:
	return action == &"eat"


func get_hold_duration() -> float:
	return 1.65


func requires_release_after_hold() -> bool:
	return true


func hold_interact() -> void:
	if is_instance_valid(routine) and action == &"eat":
		routine.finish_meal()
