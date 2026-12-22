extends Area3D

## Невидимая зона для одноразовых мыслей ГГ в стиле Chilla's Art.

@export var thought_text: String = ""
@export var min_day: int = 0
@export var duration: float = 3.2
@export var once: bool = true
## Если задано — мысль срабатывает только на днях <= max_day (-1 — без ограничения).
@export var max_day: int = -1
## Если задано — мысль срабатывает, пока задача дня не выполнена.
@export var condition_task: String = ""
## -1: any phase. Set on the third morning’s porch thought so it never speaks over the silent visit.
@export var only_phase: int = -1

var _triggered_days: Dictionary = {}


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func _on_body_entered(body: Node) -> void:
	if not body.is_in_group("player"):
		return
	if only_phase>=0 and int(GameState.phase)!=only_phase:
		return
	if GameState.day < min_day:
		return
	if max_day >= 0 and GameState.day > max_day:
		return
	if not condition_task.is_empty() and bool(GameState.current_tasks.get(condition_task, false)):
		return
	if once and _triggered_days.has(GameState.day):
		return
	if thought_text.is_empty():
		return
	_triggered_days[GameState.day] = true
	if body.has_method("show_temp_hint"):
		body.show_temp_hint(thought_text, duration)
