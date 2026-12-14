extends CSGBox3D

## Тестовый переключатель PhantomCamera3D на исповедальне.
@onready var pcam: Node = $PhantomCamera3D

var _active: bool = false


func get_prompt() -> String:
	return "[E] Вернуться" if _active else "[E] Осмотреть исповедальню"


func interact() -> void:
	_active = not _active
	if pcam:
		pcam.priority = 20 if _active else 0
