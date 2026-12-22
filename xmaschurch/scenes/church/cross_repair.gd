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
var _tilt:Tween
var _tilt_target := -99.0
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
	if cross:
		var angle:float=deg_to_rad(18.0) if (debug_ignore_day or GameState.day3_routine.get("metal_cued",false)) and not (_is_fixed or GameState.day3_routine.get("cross_straight",false)) else 0.0
		if angle!=_tilt_target:
			if _tilt:_tilt.kill()
			if _tilt_target < -90.:cross.rotation.z=angle
			else:
				_tilt=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
				_tilt.tween_property(cross,"rotation:z",angle,.55)
			_tilt_target=angle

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
		return ""
	if GameState.day==3 and GameState.day3_routine.get("cross_straight",false):
		return "[E] Оглянуться"
	return "[E] Починить крест"


func interact(player: Node = null) -> void:
	if _is_fixed or _choice_ui or _staging_choice:
		return
	if player:
		_player = player
	if not debug_ignore_day and not GameState.roof_work_open():
		return

	# A rebuilt church after the last hit keeps the fixed geometry. The
	# missing conversation can be resumed without repeating three strikes.
	if GameState.day==3 and GameState.day3_routine.get("cross_straight",false) and not GameState.day3_routine.get("roof_answer",""):
		_finish_repair()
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
	if is_instance_valid(_player):
		_player.update_toast_bar(0., SWEET_MIN, SWEET_MAX, false, "cross")
	GameState.day3_routine["cross_straight"]=true
	_refresh_tilt()
	var story:=get_tree().get_first_node_in_group("day3_director")
	if story and is_instance_valid(story.visit):
		await story.visit.roof()
	_staging_choice = false
