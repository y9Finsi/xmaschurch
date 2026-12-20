extends Node3D
## Presentation only: trigger, visibility checks, scare sound and delivery
## remain in the Day 1 yard/routine controller.
@onready var cook: Node3D = $Cook
@onready var sprite: Node3D = $Cook/Portrait
var _move: Tween
var _return: Tween
var _returned := false

func _ready() -> void:
	cook.hide()


func set_water_visible(active: bool) -> void:
	if not active:
		reset_encounter()
	visible = active


func return_through_side_door() -> void:
	if _returned:
		return
	_returned = true
	cook.global_position = Vector3(7.55, .02, 3.92)
	cook.show()
	var east := get_node_or_null("%Здание/Structure/Doors/EastExitDoor")
	if east and not east.is_open:
		east.set_ajar(80.0, .55)
	_return = create_tween().set_trans(Tween.TRANS_SINE)
	_return.tween_property(cook, "global_position", Vector3(7.55,.022,2.14), .83)
	if east:
		_return.tween_callback(func() -> void:
			if east.is_open:
				east.set_ajar(0.0,.42))
	_return.tween_property(cook, "global_position", Vector3(8.4,.022,.02), 1.06)
	_return.tween_property(cook, "global_position", $CookReveal.global_position, .74)
	_return.tween_callback(cook.hide)


func prepare_encounter() -> void:
	if _return and _return.is_running():
		_return.kill()
	_cancel_move()
	cook.global_position = $CookReveal.global_position
	cook.show()
	sprite.playing = true


func reset_encounter() -> void:
	if _return and _return.is_running():
		_return.kill()
	_cancel_move()
	cook.hide()


func restore_waiting() -> void:
	_cancel_move()
	cook.global_position = $CookStepBack.global_position
	cook.show()
	sprite.playing = true


func step_back_cook() -> void:
	if not cook.visible:
		return
	_cancel_move()
	_move_to($CookStepBack.global_position, 0.64)
	await _move.finished
	sprite.play_greeting()


func finish_water() -> void:
	if not cook.visible:
		return
	_cancel_move()
	sprite.play_greeting()
	# Clear the water-access lane; the person remains in view, there is no
	# disappearing actor on the frame the player's hands are released.
	_move_to($StayClear.global_position, 0.84)
	await _move.finished


func shrug() -> void:
	var base := sprite.position
	var move := create_tween().set_trans(Tween.TRANS_SINE)
	move.tween_property(sprite, "position", base+Vector3(.018,.042,0), .20)
	move.tween_property(sprite, "position", base, .28)


func resume_cooking() -> void:
	if cook.visible:
		_cancel_move()
		_move_to(Vector3(13.29, .022, -1.52), 1.45)


func _move_to(destination: Vector3, duration: float) -> void:
	_move = create_tween().set_parallel(true)
	_move.tween_property(cook, "global_position", destination, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_move.tween_method(_step, 0.0, TAU, duration)


func _step(t: float) -> void:
	sprite.position.y = sin(t)*sin(t)*0.017


func _cancel_move() -> void:
	if _move and _move.is_running():
		_move.kill()
	sprite.position.y = 0.0
