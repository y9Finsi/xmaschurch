extends StaticBody3D

## Снежный занос в проёме ворот: при попытке пройти подсказывает, что выйти нельзя.

@export var hint_text: String = "Занесло... Не выйти."


func _ready() -> void:
	# Слой 1 — физическая преграда для игрока, слой 2 — интеракция (луч игрока).
	collision_layer = 3
	collision_mask = 0


func get_prompt() -> String:
	return hint_text if is_visible_in_tree() else ""


func interact() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if player and player.has_method("show_temp_hint"):
		player.show_temp_hint(hint_text, 2.4)
