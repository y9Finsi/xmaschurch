extends StaticBody3D

## Записка на алтаре (День 0). По E открывает полноэкранный лист.

signal opened

@export var prompt: String = "[E] Открыть записку"
@export var available: bool = true


func _ready() -> void:
	collision_mask = 0
	set_available(available)


func set_available(on: bool) -> void:
	available = on
	collision_layer = 2 if on else 0


func get_prompt() -> String:
	return prompt if available else ""


func interact() -> void:
	if not available:
		return
	opened.emit()
