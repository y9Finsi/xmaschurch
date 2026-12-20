extends StaticBody3D

## Интерактивная цель ступени света Дня 0 (подсвечники, свечи у колонн, паникадило).
## Сама ничего не зажигает: сообщает Day0Sequence о нажатии, а он решает,
## доступна ли ступень и что именно зажечь.

signal activated(step_key: String)

@export var step_key: String = "side"
@export var prompt: String = "[E] Зажечь свечу"
@export var available: bool = false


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
	activated.emit(step_key)
