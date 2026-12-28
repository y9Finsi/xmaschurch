@tool
extends SpriteRig3D

const Puppet := preload("res://scenes/characters/watchman/watchman_pose.gd")
const MASKS := "res://assets/textures/characters/watchman/sliced/rig_v2/finish_surface.res"
const MASKS_FALLBACK := "res://assets/textures/characters/watchman/sliced/rig_v2/surface_masks.png"
const CONTACT_DETAIL := "res://assets/characters/watchman_rig_v2_opt/watchman/contact_relief.res"
const GLASS_UV := Vector2(.315, .397)

# Keep the SceneTree contract used by Day0Sequence._meet_watchman():
# the caller obtains the material from Figure and tweens the nod uniform.
var material_override: Material:
	get:
		return _mesh.material_override if is_instance_valid(_mesh) else null

var _lamp: OmniLight3D
var _lamp_authored_energy := 1.95
var _lamp_authored_depth := -.29
var _lantern_clock := 0.0


func _ready() -> void:
	super._ready()
	if not Engine.is_editor_hint():
		_lamp = get_parent().get_node_or_null("Lantern") as OmniLight3D
		if _lamp:
			_lamp_authored_energy = _lamp.light_energy
			_lamp_authored_depth = _lamp.position.z
	visibility_changed.connect(_sync_render_activity)
	_sync_render_activity()


func rebuild() -> void:
	super.rebuild()
	_sync_render_activity()


func _create_rig() -> SpriteRig:
	var puppet := Puppet.new()
	puppet.process_priority = -1
	return puppet


func _bind_surface_layers() -> void:
	super._bind_surface_layers()
	if not _layers or not ResourceLoader.exists(CONTACT_DETAIL):
		return
	var data := load(CONTACT_DETAIL)
	for key in ["torso","arm_left"]:
		var proxy := _layers._proxy_by_key.get(key) as Sprite2D
		if not proxy:
			continue
		var mat := proxy.material as ShaderMaterial
		mat.set_shader_parameter("slope",data.get_meta(key+"_slope"))
		mat.set_shader_parameter("field",data.get_meta(key+"_field"))
		# Keep the original cut crop/field mapping and canonical join
		# normal. The mask, wood, lantern frame and source alpha don't move
		# into the seam edit; the lantern's existing bone UV is unchanged.

func _surface_masks_texture() -> Texture2D:
	var path := MASKS if ResourceLoader.exists(MASKS) else MASKS_FALLBACK
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func _configure_finish() -> void:
	super._configure_finish()
	if _live_material and _mesh.material_override == _live_material:
		_live_material.set_shader_parameter("articulated_accessory", 2)
		_live_material.set_shader_parameter("lantern_split_accent", ResourceLoader.exists(MASKS))
		_live_material.set_shader_parameter("accessory_metallic", 0.18)
		var puppet := get_rig() as Puppet
		if puppet:
			puppet.event_material = _live_material
		_sync_lantern(0.0)


func _process(delta: float) -> void:
	super._process(delta)
	if is_visible_in_tree() and _live_material:
		_sync_lantern(delta)


func _sync_lantern(delta: float) -> void:
	if not _rig or not is_instance_valid(_rig._bones.get("arm_left")) or not _live_material:
		return
	if playing:
		_lantern_clock += delta
	var bone: Node2D = _rig._bones["arm_left"]
	var canvas := Vector2(rig_def.canvas_size)
	var rest := Transform2D(0.0, rig_def.get_layer("arm_left").pivot)
	var pose := Transform2D(0.0, rig_def.feet_pivot) * _rig.global_transform.affine_inverse() * bone.global_transform
	var inverse := rest * pose.affine_inverse()
	_live_material.set_shader_parameter("accessory_inverse_x",
		Vector3(inverse.x.x, inverse.y.x * canvas.y / canvas.x, inverse.origin.x / canvas.x))
	_live_material.set_shader_parameter("accessory_inverse_y",
		Vector3(inverse.x.y * canvas.x / canvas.y, inverse.y.y, inverse.origin.y / canvas.y))
	var flicker := 1.0 + .07 * sin(_lantern_clock * 8.3) + .03 * sin(_lantern_clock * 19.1)
	_live_material.set_shader_parameter("lantern_pulse", flicker)
	if not _lamp:
		return
	_lamp.light_energy = _lamp_authored_energy * flicker
	var glass := pose * (rest.affine_inverse() * (GLASS_UV * canvas))
	var sheet := (_mesh.mesh as QuadMesh).size
	var y := (rig_def.feet_pivot.y - glass.y) * sheet.y / canvas.y
	var x := (glass.x - rig_def.feet_pivot.x) * sheet.x / canvas.x
	var live_pose: Variant = _live_material.get_shader_parameter("live_pose")
	var yaw: float = live_pose.x if live_pose is Vector4 else 0.0
	_lamp.position = position + Vector3(x, y, _lamp_authored_depth).rotated(Vector3.UP, yaw)


func _sync_render_activity() -> void:
	if not _viewport or not _rig:
		return
	var active := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
	if _layers:
		_layers.render_target_update_mode = SubViewport.UPDATE_ONCE if active else SubViewport.UPDATE_DISABLED
		if active:
			_layers.request_update()
	_rig.set_process(active)
