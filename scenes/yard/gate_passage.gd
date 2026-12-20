extends Node3D

## The watchman shuts the iron leaves on night zero. Snow accumulates overnight.
@export var snowdrift_path: NodePath = ^"Snowdrift"

var _snowdrift: Node3D
var _snowdrift_col: CollisionShape3D


func _ready() -> void:
	_snowdrift = get_node_or_null(snowdrift_path) as Node3D
	if _snowdrift:
		_snowdrift_col = _snowdrift.get_node_or_null("Col") as CollisionShape3D
	GameState.state_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var drift := GameState.day > 0
	if _snowdrift:
		_snowdrift.visible = drift
	if _snowdrift_col:
		_snowdrift_col.set_deferred("disabled", not drift)
