extends Node3D

## The watchman shuts the iron leaves on night zero. Snow accumulates overnight.
@export var snowdrift_path: NodePath = ^"Snowdrift"

var _snowdrift: Node3D
var _snowdrift_col: CollisionShape3D
var _settling:Tween
var _rest_y:=0.0


func _ready() -> void:
	_snowdrift = get_node_or_null(snowdrift_path) as Node3D
	if _snowdrift:
		_rest_y=_snowdrift.position.y
		_snowdrift_col = _snowdrift.get_node_or_null("Col") as CollisionShape3D
	GameState.state_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var drift:bool = GameState.day > 0 and not (GameState.day == 3 and GameState.day3_routine.get("gate_cleared",false))
	if _snowdrift and (not _settling or not _settling.is_running()):
		_snowdrift.position.y=_rest_y
		_snowdrift.visible=drift
	if _snowdrift_col:
		_snowdrift_col.set_deferred("disabled", not drift)


func clear_for_day3()->void:
	if not _snowdrift or not _snowdrift.visible or GameState.day!=3:return
	if _settling:_settling.kill()
	_settling=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_settling.tween_property(_snowdrift,"position:y",_rest_y-.78,.70)
	_settling.tween_callback(func():
		if GameState.day==3 and GameState.day3_routine.get("gate_cleared",false):_snowdrift.hide()
		_snowdrift.position.y=_rest_y)
