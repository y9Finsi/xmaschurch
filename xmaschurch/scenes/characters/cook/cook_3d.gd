@tool
extends SpriteRig3D
## Drop-in visual asset. No collision, NPC, dialogue, or placement is implied.
const CookPose := preload("res://scenes/characters/cook/cook_pose.gd")
const FINISH := preload("res://scenes/characters/cook/cook_finish.gdshader")
const MASKS := preload("res://assets/textures/characters/cook/cook_material_rgba.png")

@export_group("Cook Gesture")
## 0 = only breathe until play_greeting() is called.
@export_range(0.0, 60.0, 0.1) var greeting_interval := 12.0:
	set(v):
		greeting_interval = v
		if get_rig() is CookPose:
			(get_rig() as CookPose).greeting_interval = v

var _finish_material: ShaderMaterial


func _ready() -> void:
	super._ready()
	visibility_changed.connect(_sync_render_activity)
	_sync_render_activity()


func rebuild() -> void:
	super.rebuild()
	_sync_render_activity()


func _create_rig() -> SpriteRig:
	var puppet := CookPose.new()
	puppet.greeting_interval = greeting_interval
	return puppet


func play_greeting() -> void:
	motion_cue(0.65)
	var puppet := get_rig() as CookPose
	if puppet:
		puppet.play_greeting()


func _apply_material() -> void:
	super._apply_material()
	if _mesh == null or _material == null or _viewport == null:
		return
	var puppet := get_rig() as CookPose
	if not lit or _material.normal_texture == null:
		_mesh.material_override = _material
		if puppet:
			puppet.bind_surface(null)
		return
	if _finish_material == null:
		_finish_material = ShaderMaterial.new()
		_finish_material.shader = FINISH
	_finish_material.render_priority = render_priority
	_finish_material.set_shader_parameter("live_albedo", _viewport.get_texture())
	_finish_material.set_shader_parameter("relief_map", _material.normal_texture)
	_finish_material.set_shader_parameter("surface_masks", MASKS)
	_finish_material.set_shader_parameter("relief_depth", normal_strength * (motion_profile.relief if motion_profile else 1.0))
	_finish_material.set_shader_parameter("readable_fill", self_illumination)
	_finish_material.set_shader_parameter("facing_mode", billboard_mode)
	_mesh.material_override = _finish_material
	if puppet:
		puppet.bind_surface(_finish_material)


func _sync_render_activity() -> void:
	if _viewport == null or get_rig() == null:
		return
	var active := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_DISABLED
	get_rig().set_process(active)
