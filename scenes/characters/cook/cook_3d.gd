@tool
extends SpriteRig3D
## Drop-in visual asset. No collision, NPC, dialogue, or placement is implied.
const CookPose := preload("res://scenes/characters/cook/cook_pose.gd")
const MASKS := "res://assets/textures/characters/cook/sliced/rig_v2/finish_surface.res"
const MASKS_FALLBACK := "res://assets/textures/characters/cook/sliced/rig_v2/surface_masks.png"

@export_group("Cook Gesture")
## 0 = only breathe until play_greeting() is called.
@export_range(0.0, 60.0, 0.1) var greeting_interval := 12.0:
	set(v):
		greeting_interval = v
		if get_rig() is CookPose:
			(get_rig() as CookPose).greeting_interval = v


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
	puppet.process_priority = -1
	return puppet


func play_greeting() -> void:
	motion_cue(0.65)
	var puppet := get_rig() as CookPose
	if puppet:
		puppet.play_greeting()


func _authored_live_orientation() -> bool:
	# The kitchen sequence sets fixed orientation for the staged shoulder turn.
	return true


func _surface_masks_texture() -> Texture2D:
	var path := MASKS if ResourceLoader.exists(MASKS) else MASKS_FALLBACK
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _configure_finish() -> void:
	super._configure_finish()
	if _live_material and _mesh.material_override == _live_material:
		_live_material.set_shader_parameter("articulated_accessory", 1)
		_live_material.set_shader_parameter("accessory_metallic", 0.23)
		_sync_cross_mask()


func _process(delta: float) -> void:
	super._process(delta)
	if is_visible_in_tree() and _live_material:
		_sync_cross_mask()


func _sync_cross_mask() -> void:
	if not _rig or not is_instance_valid(_rig._bones.get("upper")) or not _live_material:
		return
	var bone: Node2D = _rig._bones["upper"]
	var canvas := Vector2(rig_def.canvas_size)
	var rest := Transform2D(0.0, rig_def.get_layer("upper").pivot)
	var pose := Transform2D(0.0, rig_def.feet_pivot) * _rig.global_transform.affine_inverse() * bone.global_transform
	var inverse := rest * pose.affine_inverse()
	_live_material.set_shader_parameter("accessory_inverse_x",
		Vector3(inverse.x.x, inverse.y.x * canvas.y / canvas.x, inverse.origin.x / canvas.x))
	_live_material.set_shader_parameter("accessory_inverse_y",
		Vector3(inverse.x.y * canvas.x / canvas.y, inverse.y.y, inverse.origin.y / canvas.y))


func _sync_render_activity() -> void:
	if _viewport == null or get_rig() == null:
		return
	var active := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
	if _layers:
		_layers.render_target_update_mode = SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
		if active:
			_layers.request_update()
	get_rig().set_process(active)
