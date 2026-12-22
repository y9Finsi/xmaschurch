extends StaticBody3D

## В Дне 1 храмовая ограда целая; старый узел оставлен для переиспользования.

@export var task_id: String = "fix_fence"
@export var min_day: int = 1
@export var hold_duration: float = 2.2
@export var broken_node_path: NodePath
@export var fixed_node_path: NodePath
@export var thought_on_fix: String = "Закрепил сорванную секцию. Теперь не болтается."

var is_fixed: bool:
	get:
		return GameState.yard_fence_is_intact() if task_id == "fix_fence" else GameState.completed_repairs.has(task_id)


func _ready() -> void:
	GameState.state_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var active := GameState.day >= min_day and GameState.current_tasks.has(task_id) and not is_fixed
	collision_layer = 2 if active else 0
	collision_mask = 0
	var broken := get_node_or_null(broken_node_path)
	var fixed := get_node_or_null(fixed_node_path)
	if broken:
		broken.visible = not is_fixed
	if fixed:
		fixed.visible = is_fixed


func get_prompt() -> String:
	return "[Удерживать E] Починить ограду" if not is_fixed and GameState.current_tasks.has(task_id) else ""


func get_hold_duration() -> float:
	return hold_duration


func hold_interact() -> void:
	if is_fixed or not GameState.current_tasks.has(task_id):
		return
	GameState.complete_task(task_id)
	_play_repair_sound()
	var player := get_tree().get_first_node_in_group("player")
	if player and player.has_method("show_temp_hint") and not thought_on_fix.is_empty():
		player.show_temp_hint(thought_on_fix, 3.0)


func _play_repair_sound() -> void:
	var stream := load("res://assets/audio/foley_b/fence_hammer.ogg")
	var p := AudioStreamPlayer3D.new()
	p.unit_size = 2.0
	p.max_distance = 12.0
	p.stream = stream
	p.volume_db = -5.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
