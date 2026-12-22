@tool
extends SpriteRig3D
## Both seated cels share one viewport, quad, feet anchor and chair. As in
## DemonPuppet's pose swap, only one cel is ever visible; no alpha blend.
signal posture_shift_started
signal posture_shift_finished

@export var start_with_hands_on_lap := false

const OpeningRig := preload("res://scenes/characters/angelessa/angelessa_pose2.gd")
const OPENING_DEF := preload("res://scenes/characters/angelessa/angelessa_pose2.rig.tres")
const OPENING_NORMAL := preload("res://assets/textures/characters/angelessa/pose2/relief_n.png")
const OPENING_MASKS := preload("res://assets/textures/characters/angelessa/pose2/surface_masks.png")
const SeatedRig := preload("res://scenes/characters/angelessa/angelessa_rig.gd")
const FINISH := preload("res://scenes/characters/angelessa/angelessa_finish.gdshader")
const SURFACE_ZONES := preload("res://assets/textures/characters/angelessa/angelessa_surface_masks.png")

var _finish_material: ShaderMaterial
var _opening: OpeningRig
var _speech_open := 0.0
var is_opening_pose: bool:
	get:
		return is_instance_valid(_opening)


func _ready() -> void:
	super._ready()
	visibility_changed.connect(_sync_render_activity)
	_sync_render_activity()


func rebuild() -> void:
	_opening = null
	super.rebuild()
	if start_with_hands_on_lap and _viewport != null:
		_build_opening()
	_sync_render_activity()


func _build_opening() -> void:
	assert(OPENING_DEF.canvas_size == rig_def.canvas_size and OPENING_DEF.feet_pivot == rig_def.feet_pivot)
	_opening = OpeningRig.new()
	_opening.name = "OpeningRig"
	_opening.rig_def = OPENING_DEF
	_opening.ground_shadow = false
	_opening.mode_3d = false
	_opening.speech_open = _speech_open
	_viewport.add_child(_opening)
	_opening.set_rig_transform(OPENING_DEF.feet_pivot * render_scale, render_scale)
	_rig.hide()
	_apply_material()


func _create_rig() -> SpriteRig:
	var seated := SeatedRig.new()
	seated.cheek_action_finished.connect(posture_shift_finished.emit)
	return seated


func relax_to_cheek() -> void:
	motion_cue(0.65)
	if not is_opening_pose:
		return
	var phase := _opening.animation_clock()
	_viewport.remove_child(_opening)
	_opening.queue_free()
	_opening = null
	_rig.show()
	var seated := get_rig() as SeatedRig
	seated.speech_open = _speech_open
	seated.start_cheek_action(phase)
	_apply_material()
	_sync_render_activity()
	posture_shift_started.emit()


func _apply_material() -> void:
	super._apply_material()
	if _mesh == null or _material == null or _viewport == null:
		return
	var normal := OPENING_NORMAL if is_opening_pose else _material.normal_texture
	if is_opening_pose and lit:
		_material.normal_enabled = true
		_material.normal_texture = OPENING_NORMAL
	if not lit or billboard_mode != 2 or normal == null:
		_mesh.material_override = _material
		return
	if _finish_material == null:
		_finish_material = ShaderMaterial.new()
		_finish_material.shader = FINISH
	_finish_material.render_priority = render_priority
	_finish_material.set_shader_parameter("live_albedo", _viewport.get_texture())
	_finish_material.set_shader_parameter("relief_map", normal)
	_finish_material.set_shader_parameter("surface_masks", OPENING_MASKS if is_opening_pose else SURFACE_ZONES)
	_finish_material.set_shader_parameter("relief_depth", normal_strength * (motion_profile.relief if motion_profile else 1.0))
	_finish_material.set_shader_parameter("use_stack", _layers != null)
	if _layers:
		_layers.bind(_opening if is_opening_pose else _rig, motion_profile, normal)
		_finish_material.set_shader_parameter("stack",_layers.get_texture())
	_finish_material.set_shader_parameter("readable_fill", self_illumination)
	_mesh.material_override = _finish_material


func set_mouth_open(value: float) -> void:
	_speech_open = clampf(value, 0.0, 1.0)
	var seated := get_rig() as SeatedRig
	if seated != null:
		seated.speech_open = _speech_open
	if is_opening_pose:
		_opening.speech_open = _speech_open


func _sync_render_activity() -> void:
	if _viewport == null or _rig == null:
		return
	var active := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_DISABLED
	_rig.set_process(active and not is_opening_pose)
	if is_opening_pose:
		_opening.set_process(active)


func set_arrival(value: float) -> void:
	if _finish_material:
		_finish_material.set_shader_parameter("arrival",value)
