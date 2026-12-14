extends CSGBox3D

@export var task_id: String = "tidy"
@export var prompt_text: String = "Выполнить дело"
@export var active_day: int = -1
@export var hide_on_interact: bool = true

func _ready() -> void:
	GameState.state_changed.connect(_refresh_visibility)
	_refresh_visibility()

func _refresh_visibility() -> void:
	var day_ok := active_day == -1 or active_day == GameState.day
	var already_done: bool = GameState.current_tasks.get(task_id, false)
	var active := day_ok and not (hide_on_interact and already_done)
	visible = active
	use_collision = active

func get_prompt() -> String:
	return "[E] " + prompt_text

func interact() -> void:
	GameState.complete_task(task_id)
