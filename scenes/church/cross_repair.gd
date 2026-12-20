extends StaticBody3D

const UI := preload("res://scenes/ui/tape_ui.gd")

## Баланс на ветру и выбор перед спуском с крыши.

@export var task_id: String = "fix_cross"
@export var debug_ignore_day: bool = false
@export var cross_visual_path: NodePath

const SWEET_MIN := 0.36
const SWEET_MAX := 0.64
const REQUIRED_HITS := 3

var _is_fixed: bool = false
var _playing: bool = false
var _hits: int = 0
var _progress: float = 0.5
var _dir: float = 1.0
var _player: Node = null
var _choice_ui: CanvasLayer = null
var _choice_mouse_before := Input.MOUSE_MODE_CAPTURED
var _sweep := 0
var _attempt_sweep := -1
var _staging_choice := false


func _ready() -> void:
	_is_fixed = GameState.completed_repairs.has(task_id)
	GameState.state_changed.connect(_refresh_tilt)
	_refresh_tilt()
	set_process(false)


func _refresh_tilt() -> void:
	_is_fixed = GameState.completed_repairs.has(task_id)
	var cross := get_node_or_null(cross_visual_path) as Node3D
	if cross and not _choice_ui:
		cross.rotation.z = 0.0 if _is_fixed else deg_to_rad(18.0)

func _process(delta: float) -> void:
	if not _playing:
		return
	if not is_instance_valid(_player) or _player.global_position.distance_to(global_position) > 3.5:
		_playing = false
		set_process(false)
		if is_instance_valid(_player):
			_player.update_toast_bar(0.0, SWEET_MIN, SWEET_MAX, false, "cross")
		return
	var speed := 1.05 + float(_hits) * 0.25
	_progress += _dir * speed * delta
	if _progress >= 1.0:
		_progress = 1.0
		_dir = -1.0
		_sweep += 1
	elif _progress <= 0.0:
		_progress = 0.0
		_dir = 1.0
		_sweep += 1
	if _player and _player.has_method("update_toast_bar"):
		_player.update_toast_bar(_progress, SWEET_MIN, SWEET_MAX, true, "cross")


func get_prompt() -> String:
	if _is_fixed:
		return "Крест закреплён"
	if _staging_choice or _choice_ui:
		return ""
	if _playing:
		return "[E] Удержать крест (%d/%d)" % [_hits, REQUIRED_HITS]
	if not debug_ignore_day and not GameState.roof_work_open():
		return "Сначала нужно закончить дела во дворе и на кухне"
	return "[E] Починить крест"


func interact(player: Node = null) -> void:
	if _is_fixed or _choice_ui or _staging_choice:
		return
	if player:
		_player = player
	if not debug_ignore_day and not GameState.roof_work_open():
		if _player and _player.has_method("show_temp_hint"):
			_player.show_temp_hint("Сначала закончу дела во дворе и на кухне.", 2.5)
		return

	if not _playing:
		_playing = true
		set_process(true)
		_hits = 0
		_sweep = 0
		_attempt_sweep = -1
		_progress = 0.1
		_dir = 1.0
		if _player and _player.has_method("show_temp_hint"):
			_player.show_temp_hint("Ветер рвёт из рук... лови середину!", 2.5)
		return

	if _attempt_sweep == _sweep:
		return
	_attempt_sweep = _sweep
	if _progress >= SWEET_MIN and _progress <= SWEET_MAX:
		_hits += 1
		if _hits >= REQUIRED_HITS:
			_finish_repair()
		elif _player and _player.has_method("show_temp_hint"):
			_player.show_temp_hint("Держи... ещё чуть-чуть (%d/%d)" % [_hits, REQUIRED_HITS], 1.5, false, "")
	else:
		_hits = maxi(_hits - 1, 0)
		if _player and _player.has_method("show_temp_hint"):
			_player.show_temp_hint("Порыв ветра! Сбило...", 1.5)


func _finish_repair() -> void:
	_playing = false
	set_process(false)
	_staging_choice = true
	var beats := get_tree().current_scene.find_child("События двора", true, false) if get_tree().current_scene else null
	if is_instance_valid(beats) and beats.has_method("play_cross_cue"):
		beats.play_cross_cue()
	const LINE := "Снизу, со стороны бани, раздался её голос."
	if is_instance_valid(_player):
		_player.update_toast_bar(0.0, SWEET_MIN, SWEET_MAX, false, "cross")
		_player.can_move = false
		_player.set_interaction_hidden(true)
		_player.show_temp_hint(LINE, .85, false, "")
	await get_tree().create_timer(float(LINE.length()) / 38.0 + .70, false).timeout
	_show_temptation_choice()


func _show_temptation_choice() -> void:
	_choice_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(_player):
		_player.hint_label.hide()
		_player.mask_world_hud(true)
	_choice_ui = UI.choices(self, "«Брось её наставления. Прими меня.»", [
		["Я закончу начатое", _choose.bind(false)], ["Хватит держаться за её обещание", _choose.bind(true)],
	], true, "Демоница")


func _choose(accepted: bool) -> void:
	if not _choice_ui:
		return
	_choice_ui.queue_free()
	_choice_ui = null
	_staging_choice = false
	if is_instance_valid(_player):
		_player.can_move = true
		_player.set_interaction_hidden(false)
		_player.mask_world_hud(false)
		_player.show_temp_hint("Крест закреплён. Спущусь по лестнице и вернусь в храм.", 4.5)
	Input.mouse_mode = _choice_mouse_before
	if not GameState.completed_repairs.has(task_id):
		GameState.apply_deltas(int(accepted), int(not accepted))
		GameState.complete_task(task_id)
