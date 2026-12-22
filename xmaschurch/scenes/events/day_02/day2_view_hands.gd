extends Node3D
## An independent WRAD instance. The hand model and the other days' materials remain untouched.
const VIEW := preload("res://scenes/characters/wrad/wrad_arms.tscn")
var arms: Node3D
var eye: Camera3D
var lift := 0.
var reach := 0.
var wash := 0.
var soil := 0.
var _phase := 0.

func _ready() -> void:
	arms = VIEW.instantiate()
	add_child(arms)
	arms.set_sleeve_tint(Color("33333a"))
	set_process(false)

func present(camera: Camera3D, dirt: float, ring := false) -> void:
	eye = camera
	# WRAD solves in world space, but the renderer tests the mesh's finite
	# local bounds. Keep that origin with the eye when a portal places the
	# whole bath 60 m beneath the courtyard; don't inflate shared rig bounds.
	global_transform = eye.global_transform
	reset_physics_interpolation()
	soil = dirt
	reach = 1. if ring else 0.
	wash = 0.
	arms.set_skin_soil(soil)
	arms.set_skin_wetness(0.)
	arms.show_side(&"r",true)
	arms.show_side(&"l",not ring)
	set_process(true)
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self,"lift",1.,.55)
	await tween.finished

func cleanse() -> void:
	wash = 1.
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	tween.tween_method(arms.set_skin_soil,soil,0.,1.36)
	tween.tween_method(arms.set_skin_wetness,0.,.77,1.14)
	await tween.finished
	soil = 0.
	wash = 0.

func lower() -> void:
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_property(self,"lift",0.,.34)
	await tween.finished
	arms.show_side(&"r",false)
	arms.show_side(&"l",false)
	set_process(false)

func _process(delta:float) -> void:
	if not is_instance_valid(eye) or not arms.is_bound(): return
	global_transform = eye.global_transform
	_phase += delta
	for entry in [[&"r",1.],[&"l",-1.]]:
		var sign_x:float = entry[1]
		var start := Vector3(.184*sign_x,-.27,.04)
		var pole := Vector3(.34*sign_x,-.50,-.10)
		var point := Vector3((.122+.023*reach)*sign_x,lerpf(-.34,-.055-.085*reach,lift),-.256-.095*reach+.007*sin(_phase*1.7+sign_x))
		point.x -= sign_x*.076*wash
		point.y += wash*.023*sin(_phase*5.+sign_x)
		var normal := Vector3(-.2*sign_x,.22,1.).normalized().lerp(Vector3.DOWN,.86*reach).normalized()
		var fingers := Vector3(-.15*sign_x,1.,-.1-.8*reach).normalized()
		var wrist:Transform3D = arms.wrist_for_pad(entry[0],point,normal,fingers)
		arms.pose_camera(entry[0],eye,start,pole,wrist,.17+wash*.17+reach*.26)
