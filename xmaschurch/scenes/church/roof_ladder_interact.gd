extends StaticBody3D

@export var descent := false
@onready var route := get_parent() as Node3D


func get_prompt() -> String:
	if descent:
		return "[E] Спуститься по лестнице"
	if not route.is_open():
		return "Сначала закончу дела во дворе и на кухне."
	return "[E] Подняться по лестнице"


func interact(actor: Node = null) -> void:
	route.use_ladder(actor, descent)
