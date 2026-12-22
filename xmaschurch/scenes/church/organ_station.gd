extends StaticBody3D

## Только пульт принимает луч взаимодействия. В зале после настройки скрипит скамья.

const MINIGAME_SCENE = preload("res://scenes/ui/organ_minigame.tscn")

@export var task_id: String = "fix_organ"
@export var min_day: int = 2
@export var debug_ignore_day: bool = false

var _minigame: CanvasLayer = null
var _player: Node = null
var _previous_mouse := Input.MOUSE_MODE_CAPTURED
var _is_fixed: bool:
	get:
		return GameState.completed_repairs.has(task_id)


func _ready() -> void:
	_minigame = MINIGAME_SCENE.instantiate()
	_minigame.pipe_sound = $PipeSound
	add_child(_minigame)
	_minigame.completed.connect(_on_minigame_completed)
	_minigame.cancelled.connect(_on_minigame_cancelled)


func get_prompt() -> String:
	if GameState.day2_waiting_for_breakfast():
		return "Сначала нужно позавтракать"
	if _is_fixed:
		return "Орган настроен"
	if not debug_ignore_day and GameState.day < min_day:
		return "Орган пока звучит нормально"
	return "[E] Починить орган"


func interact(player: Node = null) -> void:
	if GameState.day2_waiting_for_breakfast():
		return
	if _is_fixed:
		return
	if not debug_ignore_day and GameState.day < min_day:
		if player and player.has_method("show_temp_hint"):
			player.show_temp_hint("Трубы ещё держат строй.", 2.4)
		return
	_player = player
	if _player and "can_move" in _player:
		_player.can_move = false
		_player.mask_world_hud(true)
	_previous_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_minigame.start_game()


func _on_minigame_cancelled() -> void:
	_unlock_player()


func _on_minigame_completed() -> void:
	_unlock_player()
	GameState.complete_task(task_id)
	await get_tree().create_timer(0.85).timeout
	$PewCreak.play()
	if is_instance_valid(_player) and _player.has_method("show_temp_hint"):
		_player.show_temp_hint("Будто кто-то ответил из нефа.", 1.8)
	var fade := create_tween()
	fade.tween_interval(0.52)
	fade.tween_property($PewCreak, "volume_db", -60.0, 0.24)
	fade.tween_callback($PewCreak.stop)


func _unlock_player() -> void:
	if _player and "can_move" in _player:
		_player.can_move = true
		_player.mask_world_hud(false)
	Input.mouse_mode = _previous_mouse
