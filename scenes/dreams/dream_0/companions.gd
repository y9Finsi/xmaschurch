extends Node3D

var _invitation: Tween

func play_invitation() -> void:
	var friend := $Vasya
	if is_instance_valid(_invitation):
		_invitation.kill()
	# Keep the old invitation beat, but animate the shared rig's real shoulder
	# and body pivots; the soles and scene blocking stay at rest.
	_invitation = create_tween()
	_invitation.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_invitation.tween_property(friend, "gesture_arm", -0.63, 0.40)
	_invitation.parallel().tween_property(friend, "gesture_body", -0.075, 0.37)
	_invitation.tween_property(friend, "gesture_arm", -0.45, 0.21)
	_invitation.tween_property(friend, "gesture_arm", -0.62, 0.24)
	_invitation.tween_interval(0.71)
	_invitation.tween_property(friend, "gesture_arm", 0.0, 0.69)
	_invitation.parallel().tween_property(friend, "gesture_body", 0.0, 0.64)
