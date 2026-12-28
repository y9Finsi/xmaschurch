extends "res://scenes/dreams/snow_road/tableau_actor.gd"
## A relaxed standing pose for the older daughter in the brief family vision.
var _gait_tween: Tween
func _ready() -> void:
	apartment_pose = "girl_vision_down"
	super._ready()
	scale = Vector3.ONE * 1.30

func set_walking(walking: bool) -> void:
	if _gait_tween and _gait_tween.is_running():
		_gait_tween.kill()
	_gait_tween = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	_gait_tween.tween_property(self,"gait_weight",1.0 if walking else 0.0,.22)
	_gait_tween.tween_property(self,"gesture_body",.025 if walking else 0.0,.22)

func greet() -> void:
	var tween := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(self, "look_beat", .045, .22)
	tween.tween_property(self, "look_beat", 0.0, .35)
