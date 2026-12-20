@tool
extends SpriteRig
const BODY := preload("res://scenes/characters/angelessa/pose2_body.gdshader")
const WING := preload("res://scenes/characters/angelessa/pose2_wing.gdshader")
var speech_open := 0.0
var _clock := 0.0
var _lips := 0.0
var _body: ShaderMaterial
var _left: ShaderMaterial
var _right: ShaderMaterial


func animation_clock() -> float:
	return _clock


func rebuild() -> void:
	_body = null
	_left = null
	_right = null
	super.rebuild()


func _apply_pose(delta: float) -> void:
	if not _bones.has("core"):
		return
	if _body == null:
		_body = _material("core", BODY)
		_left = _material("wing_l", WING)
		_right = _material("wing_r", WING)
		_left.set_shader_parameter("shoulder_source_px", Vector2(718, 528))
		_right.set_shader_parameter("shoulder_source_px", Vector2(1162, 530))
	if playing:
		_clock += delta
	var inhale := .5 - .5 * cos(_clock * 1.52)
	var boot_pulse := pow(maxf(0.0, sin(_clock * .97 - .45)), 1.36)
	_lips = lerpf(_lips, clampf(speech_open, 0.0, 1.0), 1.0 - exp(-delta * 10.5))
	_body.set_shader_parameter("breath_source_px", inhale * 7.4)
	_body.set_shader_parameter("foot_angle", deg_to_rad(2.3) * sin(_clock * 3.9) * boot_pulse)
	_body.set_shader_parameter("lip_open", _lips)
	_left.set_shader_parameter("sway_rad", sin(_clock * 1.52 - .25) * .012)
	_right.set_shader_parameter("sway_rad", sin(_clock * 1.52 - .48) * -.010)


func _material(key: String, shader: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	(_bones[key].get_node("Sprite") as Sprite2D).material = m
	return m
