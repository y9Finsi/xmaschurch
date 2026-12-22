@tool
extends StaticBody3D
## This instance always remains locked. Only its appearance is replaced.
const FITTINGS := preload("res://scenes/dreams/dream_1/door_fittings.gd")
@export var weather_tint := Color.WHITE:
	set(value):
		weather_tint = value
		if is_node_ready():
			_apply()


func _ready() -> void:
	_apply()
	if Engine.is_editor_hint():
		return
	FITTINGS.leaf($Leaf,.009)
	$Plate.hide()
	$Pull.hide()
	$Keyhole.hide()
	FITTINGS.lever(self,Vector3(.323,1.017,.050),0.0,true,weather_tint.r>.91)


func _apply() -> void:
	$Leaf.set_instance_shader_parameter(&"door_tint", weather_tint)
