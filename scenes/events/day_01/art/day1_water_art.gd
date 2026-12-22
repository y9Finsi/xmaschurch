extends Node3D
## Presentation only: trigger, visibility checks, scare sound and delivery
## remain in the Day 1 yard/routine controller.
@onready var cook: Node3D = $Cook
@onready var sprite: Node3D = $Cook/Portrait
var _move: Tween
var _gesture: Tween
var _rest_pose := Transform3D.IDENTITY
var _step_lift := 0.0
var _gesture_offset := Vector3.ZERO
var _delivery_bucket: Node3D

func _ready() -> void:
	_rest_pose = sprite.transform
	cook.hide()


func set_water_visible(active: bool) -> void:
	if not active:
		reset_encounter()
	visible = active


func prepare_encounter() -> void:
	if cook.visible:
		return
	# The character starts on this mark before the player reaches the
	# threshold. Subsequent staging moves her, not the rig or doorway.
	cook.show()
	sprite.playing = true


func reset_encounter() -> void:
	if is_instance_valid(_delivery_bucket):
		_delivery_bucket.queue_free()
	_delivery_bucket = null
	_cancel_move()
	cook.hide()
	cook.global_position = $CookBehindJamb.global_position


func restore_waiting() -> void:
	_cancel_move()
	cook.global_position = $CookStepBack.global_position
	cook.show()
	sprite.playing = true


func peek_from_jamb() -> void:
	_cancel_move()
	_move_to($CookReveal.global_position, .28)


func recoil_and_retreat() -> void:
	_cancel_move()
	var recoil: Vector3 = $CookReveal.global_position + Vector3(.17, 0, -.13)
	_move = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_move.tween_property(cook, "global_position", recoil, .115)
	_move.parallel().tween_property(sprite, "scale", _rest_pose.basis.get_scale() * Vector3(.97, 1.045, 1.0), .115)
	_move.tween_interval(.09)
	_move.tween_property(cook, "global_position", $CookStepBack.global_position, .49).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move.parallel().tween_property(sprite, "scale", _rest_pose.basis.get_scale(), .32)
	_move.parallel().tween_method(_step, 0.0, TAU, .49)


func finish_water(bucket: Node3D) -> void:
	_delivery_bucket = bucket
	_cancel_move()
	sprite.play_greeting()
	var grip := cook.global_position + Vector3(-.29, .81, .13)
	var grasp := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	grasp.tween_property(bucket, "global_position", grip, .48)
	grasp.parallel().tween_property(bucket, "rotation", Vector3.ZERO, .48)
	await grasp.finished
	if not is_instance_valid(bucket) or not cook.visible:
		return
	# She carries the bucket out of the doorway before setting it down.
	bucket.reparent(cook, true)
	_move_to($StayClear.global_position, .65)
	await _move.finished
	if not is_instance_valid(bucket):
		return
	bucket.reparent(self, true)
	var set_down := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	set_down.tween_property(bucket, "global_position", $StayClear.global_position + Vector3(.22, .01, -.36), .44)
	await set_down.finished


func shrug() -> void:
	if _gesture and _gesture.is_valid():
		_gesture.kill()
	_gesture = create_tween().set_trans(Tween.TRANS_SINE)
	_gesture.tween_method(_set_gesture_offset, _gesture_offset, Vector3(.018,.042,0), .20)
	_gesture.tween_method(_set_gesture_offset, Vector3(.018,.042,0), Vector3.ZERO, .28)


func _set_gesture_offset(offset: Vector3) -> void:
	_gesture_offset = offset
	_sync_pose_offset()


func _sync_pose_offset() -> void:
	# The gesture and stride are independent, so neither tween repositions
	# the other's draw layer if a line advances while she is still moving.
	sprite.position = _rest_pose.origin + Vector3.UP * _step_lift + _gesture_offset


func resume_cooking() -> void:
	if cook.visible:
		_cancel_move()
		_move_to(Vector3(13.29, .022, -1.52), 1.45)


func _move_to(destination: Vector3, duration: float) -> void:
	_move = create_tween().set_parallel(true)
	_move.tween_property(cook, "global_position", destination, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move.tween_method(_step, 0.0, TAU, duration)


func _step(t: float) -> void:
	_step_lift = sin(t)*sin(t)*0.017
	_sync_pose_offset()


func _cancel_move() -> void:
	if _move and _move.is_valid():
		_move.kill()
	if _gesture and _gesture.is_valid():
		_gesture.kill()
	_move = null
	_gesture = null
	_step_lift = 0.0
	_gesture_offset = Vector3.ZERO
	# From a saved encounter or after setting the bucket down, the next
	# pose starts from the authored transform rather than an old recoil.
	sprite.transform = _rest_pose
