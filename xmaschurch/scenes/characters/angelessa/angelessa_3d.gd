@tool
extends SpriteRig3D
## Both seated cels use the same anchored layered puppet and the same color
## and normal viewports. The chair and the scripted dialogue clock never move.
signal posture_shift_started
signal posture_shift_finished

@export var start_with_hands_on_lap := false

const Surface := preload("res://scenes/characters/angel/angel_surface.gd")
const PILOT_FINISH := preload("res://scenes/characters/angel/angel_pilot_finish.gdshader")
const OPENING_DEF := preload("res://assets/characters/angelessa_direct/opening/angelessa_pose2.rig.tres")
const CHEEK_DEF := preload("res://assets/characters/angelessa_direct/cheek/angelessa.rig.tres")
const OPENING_MASKS := preload("res://assets/textures/characters/angelessa/authored_v3/opening/materials.png")
const CHEEK_MASKS := preload("res://assets/textures/characters/angelessa/authored_v3/cheek/materials.png")
const SeatedRig := preload("res://scenes/characters/angelessa/angelessa_rig.gd")

var _speech_open := 0.0
var _changing_pose := false
var _arrival := 1.0
var is_opening_pose: bool:
	get:
		return rig_def == OPENING_DEF


func _ready() -> void:
	rig_def = OPENING_DEF if start_with_hands_on_lap else CHEEK_DEF
	super._ready()
	visibility_changed.connect(_sync_render_activity)
	if not Engine.is_editor_hint():
		RenderingServer.frame_pre_draw.connect(_sync_head_finish)
	_sync_render_activity()
	if is_opening_pose and not Engine.is_editor_hint():
		warm_rig_def(CHEEK_DEF, PackedStringArray([CHEEK_MASKS.resource_path]))


func _create_rig() -> SpriteRig:
	var seated := SeatedRig.new()
	seated.speech_open = _speech_open
	if motion_profile:
		seated.gesture_gain = minf(1.22,motion_profile.gesture)
		seated.transition_gain = motion_profile.transition
	seated.cheek_action_finished.connect(posture_shift_finished.emit)
	return seated


func _authored_live_orientation() -> bool:
	return true


func _surface_masks_texture() -> Texture2D:
	return OPENING_MASKS if is_opening_pose else CHEEK_MASKS


func _bind_surface_layers() -> void:
	super._bind_surface_layers()
	if not Engine.is_editor_hint():
		Surface.bind_hair(self)


func _live_finish_shader() -> Shader:
	return PILOT_FINISH


func _configure_finish() -> void:
	super._configure_finish()
	_sync_head_finish(true)
	if _live_material:
		_live_material.set_shader_parameter("seated_arrival", _arrival)
		_live_material.set_shader_parameter("seated_feathers", true)


func relax_to_cheek() -> void:
	if not is_opening_pose or _changing_pose:
		return
	_changing_pose = true
	motion_cue(.40)
	posture_shift_started.emit()
	var seated := get_rig() as SeatedRig
	# Animate a real anticipatory shoulder/head shift while the opening
	# painting is still visible. The two hand drawings cannot be interpolated
	# as one shape without inventing art; cut once, then settle the destination.
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(seated,"anticipation",1.,.21)
	await tw.finished
	if not is_instance_valid(seated):
		return
	if reuse_rig_def(CHEEK_DEF):
		seated.anticipation=0.
		seated.start_cheek_action()
		_sync_render_activity()
	_changing_pose=false


func set_mouth_open(value: float) -> void:
	_speech_open = clampf(value, 0.0, 1.0)
	var seated := get_rig() as SeatedRig
	if seated != null:
		seated.speech_open = _speech_open


func _sync_head_finish(force: bool = false) -> void:
	if Engine.is_editor_hint() or not _viewport or not _live_material or not _layers:
		return
	if not force and (not is_visible_in_tree() or _viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED):
		return
	Surface.apply_head_material_uv(self)


func _sync_render_activity() -> void:
	if _viewport == null or _rig == null:
		return
	var active := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
	_rig.set_process(active)
	if _layers:
		if active:
			_layers.request_update()
		else:
			_layers.render_target_update_mode = SubViewport.UPDATE_DISABLED


func set_arrival(value: float) -> void:
	_arrival = clampf(value,0.0,1.0)
	if _live_material:
		_live_material.set_shader_parameter("seated_arrival", _arrival)
