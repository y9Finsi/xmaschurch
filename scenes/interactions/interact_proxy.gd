extends StaticBody3D

## Проксирует RayCast-интерактив с дочернего StaticBody3D на указанный или ближайший родительский узел с interact().

@export var target_path: NodePath = NodePath("")


func _resolve_target() -> Node:
	if not target_path.is_empty():
		return get_node_or_null(target_path)
	var p := get_parent()
	while p != null:
		if p.has_method("interact"):
			return p
		p = p.get_parent()
	return null


func get_prompt() -> String:
	var target := _resolve_target()
	if target and target.has_method("get_prompt"):
		return target.get_prompt()
	return "[E] Взаимодействовать"


func interact() -> void:
	var target := _resolve_target()
	if target and target.has_method("interact"):
		target.interact()
