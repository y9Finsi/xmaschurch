@tool
extends SpriteRig
## Seated Angelessa v4: breathing, shoulders/wings and one relaxed upper foot.
## Articulation is provided by the caller; the rig does not synthesize dialogue.
signal cheek_action_finished
const CHEEK_ACTION_SECONDS := .95
const MOUTH_WARP := preload("res://scenes/characters/angelessa/mouth_warp.gdshader")
const FOOT_SWAY := preload("res://scenes/characters/angelessa/foot_sway.gdshader")

var speech_open: float = 0.0
var _clock: float = 0.0
var cheek_action_progress := 1.0
var _open_amount: float = 0.0
var _mouth_material: ShaderMaterial
var _foot_material: ShaderMaterial


func start_cheek_action(phase: float) -> void:
	_clock = phase
	_time = phase * breath_speed
	cheek_action_progress = 0.0
	_apply_pose(0.0)


func rebuild() -> void:
	_mouth_material = null
	_foot_material = null
	super.rebuild()


func _apply_pose(delta: float) -> void:
	super._apply_pose(delta)
	if not _bones.has("torso"):
		return
	if playing:
		_clock += delta
	var wing_wave := sin(_clock * 1.8)
	(_bones["wing_l"] as Node2D).rotation = wing_wave * 0.009
	(_bones["wing_r"] as Node2D).rotation = -wing_wave * 0.007
	if _mouth_material == null:
		_mouth_material = _attach_shader("torso", MOUTH_WARP)
	if _foot_material == null:
		_foot_material = _attach_shader("legs", FOOT_SWAY)
	# Same v4 pose and timing; only the elevated boot/ankle in the legs atlas moves.
	var pulse := pow(maxf(0.0, sin(_clock * .86 - .55)), 1.45)
	var angle := deg_to_rad(2.7) * sin(_clock * 4.05) * pulse
	_foot_material.set_shader_parameter("sway_rad", angle)
	_open_amount = lerpf(_open_amount, speech_open, 1.0 - exp(-delta * 10.5))
	_mouth_material.set_shader_parameter("openness", _open_amount)
	var previous := cheek_action_progress
	if playing:
		cheek_action_progress = minf(1.0, cheek_action_progress + delta / CHEEK_ACTION_SECONDS)
	# Same incoming Thinking beat as DemonPuppet, but the cheek/hand is in
	# one atlas, so tilt the ink locally rather than separate the contact.
	var beat := pow(sin(cheek_action_progress * PI), 2.0)
	_mouth_material.set_shader_parameter("cheek_tilt", deg_to_rad(2.5) * beat)
	if previous < 1.0 and cheek_action_progress == 1.0:
		cheek_action_finished.emit()


func _attach_shader(layer: String, shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	(_bones[layer].get_node("Sprite") as Sprite2D).material = mat
	return mat


func _update_blink(_delta: float) -> float:
	# The bandage is part of the exact face atlas, not an animated layer.
	return 1.0
