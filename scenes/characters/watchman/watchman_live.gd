extends MeshInstance3D

const Profile = preload("res://addons/sprite_rig/live/profile.gd")

@export var motion_profile: Profile = preload("res://scenes/characters/profiles/watchman.tres")

var _time := 0.0
var _mat: ShaderMaterial


func _ready() -> void:
	_mat = material_override as ShaderMaterial
	if motion_profile and _mat:
		motion_profile.bind_paper(_mat)
		_mat.set_shader_parameter("relief_depth", motion_profile.relief)
		_mat.set_shader_parameter("live_bounce", motion_profile.bounce)
		_mat.set_shader_parameter("live_style", Vector4(
			motion_profile.rim,
			motion_profile.contact,
			motion_profile.highlights,
			motion_profile.cel
		))
		_mat.set_shader_parameter("live_zone", Vector4(
			motion_profile.center.x,
			motion_profile.center.y,
			motion_profile.radius.x,
			motion_profile.radius.y
		))


func _process(delta: float) -> void:
	if _mat == null or motion_profile == null:
		return
	_time += delta
	var sway_x := 0.0022 * sin(_time * 1.12) * motion_profile.inertia
	var sway_y := 0.0030 * sin(_time * 2.15 - 0.55) * motion_profile.breathing
	var line_amp := motion_profile.line * 0.45
	_mat.set_shader_parameter("live_motion", Vector4(sway_x, sway_y, _time, line_amp))
	var cam := get_viewport().get_camera_3d()
	if cam and motion_profile.follow:
		var local_cam := to_local(cam.global_position)
		var look_x := clampf(local_cam.x * 0.25, -1.0, 1.0) * motion_profile.parallax * 0.008
		_mat.set_shader_parameter("live_pose", Vector4(look_x, 0.0, look_x * 0.6, 0.0))
