extends Node3D
## An independent WRAD instance. The hand model and the other days' materials remain untouched.
const VIEW := preload("res://scenes/characters/wrad/wrad_arms.tscn")
const OFFERING_RING_SCALE := .62
var arms: Node3D
var eye: Camera3D
var lift := 0.
var wash := 0.
var soil := 0.
var _phase := 0.
var _placing := false
var _place_progress := 0.
var _place_mark := Vector3.ZERO


func _ready() -> void:
	arms = VIEW.instantiate()
	add_child(arms)
	arms.set_sleeve_tint(Color("33333a"))
	set_process(false)


func _prepare(camera: Camera3D, dirt: float) -> bool:
	if not is_instance_valid(camera) or not arms.is_bound():
		return false
	eye = camera
	# Keep skinned mesh bounds with the eye (including at the remote bath).
	global_transform = eye.global_transform
	reset_physics_interpolation()
	lift = 0.
	soil = dirt
	wash = 0.
	arms.set_skin_soil(soil)
	arms.set_skin_wetness(0.)
	_process(0.)
	arms.show_side(&"r", true)
	arms.show_side(&"l", not _placing)
	set_process(true)
	return true


func present(camera: Camera3D, dirt: float) -> void:
	_placing = false
	if not _prepare(camera, dirt):
		return
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self, "lift", 1., .55)
	await tween.finished


func place_ring(camera: Camera3D, mark: Vector3, place: Callable) -> void:
	_placing = true
	_place_mark = mark
	_place_progress = 0.
	if not _prepare(camera, .16):
		_placing = false
		place.call()
		return
	var gesture := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	gesture.tween_property(self, "lift", 1., .22)
	gesture.tween_property(self, "_place_progress", 1., .28)
	gesture.tween_callback(func():
		# Place the actual ring under the lowered fingers. No second ring,
		# throw animation or camera movement.
		_process(0.)
		place.call()
	)
	gesture.tween_property(self, "lift", 0., .25)
	await gesture.finished
	_hide()
	_placing = false


func cleanse() -> void:
	wash = 1.
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.tween_method(arms.set_skin_soil, soil, 0., 1.36)
	tween.tween_method(arms.set_skin_wetness, 0., .77, 1.14)
	await tween.finished
	soil = 0.
	wash = 0.


func lower() -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(self, "lift", 0., .34)
	await tween.finished
	_hide()


func _hide() -> void:
	arms.show_side(&"r", false)
	arms.show_side(&"l", false)
	set_process(false)


func _process(delta: float) -> void:
	if not is_instance_valid(eye) or not arms.is_bound():
		return
	global_transform = eye.global_transform
	_phase += delta
	if _placing:
		_pose_placement()
		return
	for entry in [[&"r", 1.], [&"l", -1.]]:
		var sign_x: float = entry[1]
		var start := Vector3(.184*sign_x, -.27, .04)
		var pole := Vector3(.34*sign_x, -.50, -.10)
		var point := Vector3(.122*sign_x, lerpf(-.34, -.055, lift), -.256+.007*sin(_phase*1.7+sign_x))
		point.x -= sign_x*.076*wash
		point.y += wash*.023*sin(_phase*5.+sign_x)
		var normal := Vector3(-.2*sign_x, .22, 1.).normalized()
		var fingers := Vector3(-.15*sign_x, 1., -.1).normalized()
		var wrist: Transform3D = arms.wrist_for_pad(entry[0], point, normal, fingers)
		arms.pose_camera(entry[0], eye, start, pole, wrist, .17+wash*.17)


func _pose_placement() -> void:
	# Stage the hand in the lower frame, in the direction of the grave's
	# actual ring position without moving the player or the camera.
	var stone := eye.to_local(_place_mark)
	var depth := .39
	var projection := depth / maxf(.22, -stone.z)
	var contact := Vector3(clampf(stone.x*projection, -.09, .24), clampf(stone.y*projection, -.25, -.12), -depth)
	var palm := contact + Vector3(0., .07, .024) * (1. - _place_progress)
	var point := Vector3(.18, -.45, -.31).lerp(palm, lift)
	var normal := Vector3(-.20, .50, .84).lerp(Vector3(-.18, -.49, .85), _place_progress).normalized()
	var fingers := Vector3(-.20, .66, -.72).normalized()
	var wrist: Transform3D = arms.wrist_for_pad(&"r", point, normal, fingers)
	arms.pose_camera(&"r", eye, Vector3(.196, -.294, .04), Vector3(.36, -.55, -.14), wrist, .29)
