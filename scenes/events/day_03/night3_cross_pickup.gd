extends StaticBody3D

## Крест на алтаре в Ночь 3: забирается на E и запускает выход во двор.

signal taken(player: Node)

var _available: bool = false


func set_available(on: bool) -> void:
	_available = on
	visible = on
	collision_layer = 1 if on else 0
	collision_mask = 1 if on else 0


func get_prompt() -> String:
	return "[E] Взять крест с алтаря"


func interact(player: Node = null) -> void:
	if not _available:
		return
	_available = false
	visible = false
	collision_layer = 0
	collision_mask = 0
	taken.emit(player)
