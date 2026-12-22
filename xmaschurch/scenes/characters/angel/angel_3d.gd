@tool
extends SpriteRig3D
## Standing blindfolded angel rig (4 authored poses) with live lighting, wings sway and dream glow.

const FINISH := preload("res://scenes/characters/angel/angel_finish.gdshader")
const POSES := {
	"idle": preload("res://assets/characters/angel/rig/idle/angel_idle.rig.tres"),
	"crossed": preload("res://assets/characters/angel/rig/crossed/angel_crossed.rig.tres"),
	"thinking": preload("res://assets/characters/angel/rig/thinking/angel_thinking.rig.tres"),
	"hair_touch": preload("res://assets/characters/angel/rig/hair_touch/angel_hair_touch.rig.tres"),
}

@export_enum("idle", "crossed", "thinking", "hair_touch") var current_pose := "idle":
	set(v):
		if current_pose == v:
			return
		current_pose = v
		if is_inside_tree():
			set_pose(v)

@export_range(0.0, 3.0, 0.01) var glow_strength := 0.0:
	set(v):
		glow_strength = v
		_apply_glow()

@export_range(0.0, 1.0, 0.01) var scene_opacity := 1.0:
	set(v):
		scene_opacity = v
		if _finish_material != null:
			_finish_material.set_shader_parameter("scene_opacity", scene_opacity)

var _sway_time := 0.0
var _finish_material: ShaderMaterial


func _ready() -> void:
	if rig_def == null:
		rig_def = POSES.get(current_pose, POSES["idle"])
	if motion_profile == null:
		motion_profile = preload("res://scenes/characters/angel/angel_live.tres")
	super._ready()
	visibility_changed.connect(_sync_render_activity)
	_sync_render_activity()
	_apply_glow()


func set_pose(pose_name: String) -> void:
	var target: SpriteRigDef = POSES.get(pose_name)
	if target == null:
		return
	current_pose = pose_name
	rig_def = target
	rebuild()
	_sync_render_activity()
	if has_method("bind_live_layers"):
		call("bind_live_layers")
	var mult := 0.28 if pose_name == "crossed" else 1.0
	motion_cue(0.45, mult)
	_apply_glow()


func set_glow_strength(val: float) -> void:
	glow_strength = val


func _apply_material() -> void:
	super._apply_material()
	if _mesh == null or _viewport == null:
		return
	if _finish_material == null:
		_finish_material = ShaderMaterial.new()
		_finish_material.shader = FINISH
	_finish_material.render_priority = render_priority
	_finish_material.set_shader_parameter("live_albedo", _viewport.get_texture())
	if _material != null and _material.normal_texture != null:
		_finish_material.set_shader_parameter("relief_map", _material.normal_texture)
	_finish_material.set_shader_parameter("relief_depth", clampf(normal_strength * 0.55, 0.1, 0.75))
	_finish_material.set_shader_parameter("readable_fill", self_illumination)
	_finish_material.set_shader_parameter("scene_opacity", scene_opacity)
	_finish_material.set_shader_parameter("facing_mode", billboard_mode)
	if motion_profile != null:
		_finish_material.set_shader_parameter("live_bounce", motion_profile.bounce)
		_finish_material.set_shader_parameter("live_style", Vector4(
			motion_profile.rim,
			motion_profile.contact,
			motion_profile.highlights,
			motion_profile.cel
		))
		_finish_material.set_shader_parameter("live_zone", Vector4(
			motion_profile.center.x,
			motion_profile.center.y,
			motion_profile.radius.x,
			motion_profile.radius.y
		))
	_mesh.material_override = _finish_material
	_apply_glow()


func _sync_render_activity() -> void:
	if _viewport == null or get_rig() == null:
		return
	var active := is_visible_in_tree()
	_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if active else SubViewport.UPDATE_DISABLED
	get_rig().set_process(active)


func _apply_glow() -> void:
	if _finish_material != null:
		_finish_material.set_shader_parameter("glow_strength", glow_strength)
		_finish_material.set_shader_parameter("scene_opacity", scene_opacity)
	elif _material != null:
		_material.emission_enabled = glow_strength > 0.01
		_material.emission = Color(1.0, 0.94, 0.80)
		_material.emission_energy_multiplier = glow_strength * 0.45


func _process(delta: float) -> void:
	super._process(delta)
	if Engine.is_editor_hint() or not is_visible_in_tree():
		return
	_sway_time += delta
	if _finish_material != null and motion_profile != null:
		var mult := 0.28 if current_pose == "crossed" else 1.0
		var sway_x := 0.0018 * sin(_sway_time * 1.1) * motion_profile.inertia * mult
		var sway_y := 0.0022 * sin(_sway_time * 1.9 - 0.4) * motion_profile.breathing * mult
		_finish_material.set_shader_parameter("live_motion", Vector4(sway_x, sway_y, _sway_time, motion_profile.line * 0.4))
	var puppet := get_rig()
	if puppet == null:
		return
	var wl := puppet.get_node_or_null("wing_l") as Node2D
	var wr := puppet.get_node_or_null("wing_r") as Node2D
	if wl:
		wl.rotation = sin(_sway_time * 0.92 - 0.4) * 0.024
	if wr:
		wr.rotation = -sin(_sway_time * 0.92 - 0.55) * 0.024
	var head := puppet.get_node_or_null("head") as Node2D
	if head:
		head.rotation = sin(_sway_time * 0.65) * 0.016
	var torso := puppet.get_node_or_null("torso") as Node2D
	if torso:
		torso.position.y = sin(_sway_time * 1.45) * 2.2
