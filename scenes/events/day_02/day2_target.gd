extends StaticBody3D

var prompt: Callable
var action: Callable


func get_prompt() -> String:
	return str(prompt.call()) if prompt.is_valid() else ""


func interact() -> void:
	if action.is_valid() and not get_prompt().is_empty():
		action.call()
