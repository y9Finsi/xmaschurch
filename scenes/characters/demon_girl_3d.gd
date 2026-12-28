@tool
extends SpriteRig3D

const Identity := preload("res://scenes/characters/demon_identity.gd")

enum Emotion { SURPRISED, THINKING, ANGRY, GRIN }
const POSES := [
	preload("res://assets/characters/demon_girl/demon_girl.rig.tres"),
	preload("res://assets/characters/demon_girl/thinking/thinking.rig.tres"),
	preload("res://assets/characters/demon_girl/angry/angry.rig.tres"),
	preload("res://assets/characters/demon_girl/grin/grin.rig.tres"),
]

@export var cinematic_blink := false

# Snow Road records only the honest, visible ink from this layer, including
# horns and hair. Contact shadows and all world lighting are separate.
const FINALE_INK_LAYER := 1 << 19
const FINALE_EYES := preload("res://scenes/characters/demon_finale_eyes.gdshader")
const FINALE_CONTACT := preload("res://scenes/characters/demon_finale_contact.gdshader")
const BOOT_PINS := [Vector2(505.,2941.),Vector2(773.,2935.)]
const SURFACE_MASKS := [
	"res://assets/characters/demon_girl_opt/masks/surprised_surface_masks.png",
	"res://assets/characters/demon_girl_opt/masks/thinking_surface_masks.png",
	"res://assets/characters/demon_girl_opt/masks/angry_surface_masks.png",
	"res://assets/characters/demon_girl_opt/masks/grin_surface_masks.png",
]
const INK_EYES := [
	[Vector2(.427,.115),Vector2(.550,.108)], # surprised
	[Vector2(.427,.115),Vector2(.550,.108)], # thinking, same painted eye atlas
	[Vector2(.424,.114),Vector2(.553,.108)], # angry
	[Vector2(.426,.114),Vector2(.550,.107)], # grin
]
const STAGED_EYE_RADIUS := Vector2(.046,.013)
# This actor's per-piece maps and SDF were authored together for this response.
const AUTHORED_CUT_RELIEF := 1
var _window_scare_primed := false

var _staged_finale := false
var _window_stage_layer := 0
var _target_body_point := Vector3.ZERO
var _follow_camera_position := false
var _eye_look := Vector2.ZERO
var _neck_look := Vector2.ZERO
var _eye_slope: ShaderMaterial
var _stage_contact: Array[MeshInstance3D] = []
var _boot_left := Vector3.ZERO
var _boot_right := Vector3.ZERO

@export_group("Expression")
@export var emotion: Emotion = Emotion.SURPRISED:
	set(value):
		emotion = value
		if is_node_ready():
			_select_pose()


## Before tree entry: keep the fixed world-plane normal basis and load the
## same live PBR finish as the billboards. Existing altar/Red Room actors
## keep their exact prior setup (including their original eye shader).
func prepare_finale_staging() -> void:
	_staged_finale = true
	billboard_mode = 2
	camera_parallax = false
	render_scale = .48
	cinematic_blink = true
	parallax_depth = .48
	sway_amount = .42
	normal_strength = .78
	self_illumination = .34
	if motion_profile:
		var own := motion_profile.duplicate(false) as LiveProfile
		# Neither refracted background nor tinted echoes belong to the
		# separate coloured pass. Keep breathing, line, bounce and relief.
		own.echo = 0.
		own.heat = 0.
		own.line = 1.02
		own.rim = 1.10
		motion_profile = own


## Set the distant stance and preserve the canonical rig and its normals.
## This sequence fixes the card to world geometry and disables echoes.
func prepare_window_staging(actor_layer: int) -> void:
	_window_stage_layer = actor_layer
	emotion = Emotion.ANGRY
	billboard_mode = 2
	camera_parallax = false
	render_scale = .36
	parallax_depth = .22
	sway_amount = .24
	breath_depth = .63
	self_illumination = .055
	if motion_profile:
		var local := motion_profile.duplicate(false) as LiveProfile
		local.echo = 0.
		local.moving_normals = true
		local.glow = 0.
		local.heat = 0.
		local.curvature *= .36
		local.approach = 0.
		local.rim *= .52
		motion_profile = local


func prepare_window_scare_pose() -> void:
	if _window_stage_layer == 0:
		return
	if emotion != Emotion.GRIN:
		emotion = Emotion.GRIN
	if _viewport and not is_visible_in_tree():
		# Warm the existing viewport while the pane is empty: no frame from
		# the previous expression should appear with the sound cue.
		_window_scare_primed = true
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_window_ink(close: bool) -> void:
	if _window_stage_layer == 0 or not _material:
		return
	self_illumination = .16 if close else .040
	_material.albedo_color = Color(.78,.83,.94) if close else Color(.36,.38,.45)
	if _live_material:
		_live_material.set_shader_parameter("tint",_material.albedo_color)


func window_feature_world(feature: StringName) -> Vector3:
	if not _mesh or not _viewport or not _rig or not _rig._bones.has(feature):
		return to_global(Vector3(0.,world_height*(.86 if feature == &"eyes" else .83),0.))
	var joint := _rig._bones[feature] as Node2D
	var uv := joint.global_position / Vector2(_viewport.size)
	var size := (_mesh.mesh as QuadMesh).size
	return _mesh.to_global(Vector3((uv.x-.5)*size.x,(.5-uv.y)*size.y,0.))


func _authored_live_orientation() -> bool:
	return _staged_finale or _window_stage_layer != 0


func _live_gaze_vector() -> Vector2:
	return _eye_look if _staged_finale else super._live_gaze_vector()


func _configure_finish() -> void:
	super._configure_finish()
	if _live_material and _mesh.material_override == _live_material:
		var relief := normal_strength * motion_profile.relief if _material.normal_enabled or _layers else 0.0
		_live_material.set_shader_parameter("relief_depth", relief)
		_live_material.set_shader_parameter("live_style", _authored_light_style())
	if _staged_finale and _mesh:
		_mesh.layers = FINALE_INK_LAYER
		# Keep one shader and the same original card, not duplicate draws.
		_update_staged_boot_shader()
	elif _window_stage_layer != 0 and _mesh:
		_mesh.layers = _window_stage_layer


func _authored_light_style() -> Vector4:
	var profile := motion_profile
	return Vector4(profile.rim, profile.contact, profile.highlights, profile.cel)


func _update_live(delta: float) -> void:
	super._update_live(delta)
	if not _live_material or not motion_profile or _mesh.material_override != _live_material:
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	var distance := (global_transform.affine_inverse() * camera.global_position).length()
	var detail := 1.0 - smoothstep(4.0, 12.0, distance) if motion_profile.lod else 1.0
	_live_material.set_shader_parameter("live_style", _authored_light_style() * detail)
	var paper_motion: Vector4 = _live_material.get_shader_parameter("live_motion")
	paper_motion.w = (motion_profile.line + motion_profile.mood * _accent * 0.45) * detail
	_live_material.set_shader_parameter("live_motion", paper_motion)


func _process(delta: float) -> void:
	if _staged_finale and is_visible_in_tree() and is_instance_valid(_rig):
		_measure_finale_gaze(delta)
	super._process(delta)
	if not _staged_finale or not is_visible_in_tree():
		return
	_sync_staged_lid_parameters()
	_sync_stage_contacts()


func set_finale_attention(world_point: Vector3, follow_camera := false, immediate := false) -> void:
	_target_body_point = world_point
	_follow_camera_position = follow_camera
	if immediate:
		_measure_finale_gaze(1.)


func _measure_finale_gaze(delta: float) -> void:
	var focus := _target_body_point
	var camera := get_viewport().get_camera_3d()
	if _follow_camera_position and camera:
		focus = camera.global_position
	# Monitor actual head height but do not track camera ROTATION/cursor.
	# Use a stable eye origin so subtle 2D neck motion cannot feed back.
	var local := to_local(focus) - Vector3(0.,world_height*.862,0.)
	var reach := maxf(.22,Vector2(local.x,local.z).length())
	var lateral := atan2(local.x,maxf(.25,absf(local.z)))
	var vertical := atan2(-local.y,reach) # +Y in the texture points DOWN
	var desired := Vector2(clampf(lateral/.56,-.78,.78),clampf(vertical/.45,-.68,.68))
	_eye_look = _eye_look.lerp(desired,1.-exp(-17.0*delta))
	_neck_look = _neck_look.lerp(_eye_look,1.-exp(-5.1*delta))


func _update_pointer() -> void:
	if not _staged_finale or Engine.is_editor_hint():
		super._update_pointer()
		return
	if _rig is DemonPuppet:
		_rig.pointer_active = true
		_rig.pointer_look = _neck_look * .61
		_rig.neck_cue = _neck_look


func _live_eye_shader() -> Shader:
	return FINALE_EYES if _staged_finale else super._live_eye_shader()


func _surface_masks_texture() -> Texture2D:
	var path: String = SURFACE_MASKS[clampi(int(emotion), 0, SURFACE_MASKS.size() - 1)]
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


func bind_live_layers() -> void:
	super.bind_live_layers()
	if _layers:
		for proxy in _layers.proxies:
			(proxy.material as ShaderMaterial).set_shader_parameter("legacy_cut_relief", AUTHORED_CUT_RELIEF)
	if _live_material:
		var masks_tex := _surface_masks_texture()
		_live_material.set_shader_parameter("use_surface_masks", masks_tex != null)
		if masks_tex:
			_live_material.set_shader_parameter("surface_masks", masks_tex)
	if not _staged_finale or not _eyes or not (_rig is DemonPuppet):
		return
	_bind_staged_eyes(_eyes)
	_eye_slope = null
	if _layers:
		var ink: Sprite2D = _rig._bones.eyes.get_node("Sprite")
		var at := _layers.originals.find(ink)
		if at >= 0:
			_eye_slope = _layers.proxies[at].material as ShaderMaterial
			_eye_slope.set_shader_parameter("staged_eye_layer",true)
			_bind_staged_eyes(_eye_slope)
	_sync_staged_lid_parameters()


func _bind_staged_eyes(material: ShaderMaterial) -> void:
	var marks: Array = INK_EYES[emotion]
	var seam: float = (marks[0].x + marks[1].x) * 0.5
	material.set_shader_parameter("eye_left", marks[0])
	material.set_shader_parameter("eye_right", marks[1])
	material.set_shader_parameter("eye_radius", STAGED_EYE_RADIUS)
	material.set_shader_parameter("eye_seam", seam)
	material.set_shader_parameter("uv_rect", _eye_uv_rect())
	material.set_shader_parameter("glance", _eye_look)
	material.set_shader_parameter("lid_open", _rig.lid_open)


func _sync_staged_lid_parameters() -> void:
	if not _eyes or not (_rig is DemonPuppet):
		return
	_eyes.set_shader_parameter("lid_open",_rig.lid_open)
	if _eye_slope:
		_eye_slope.set_shader_parameter("lid_open",_rig.lid_open)
		_eye_slope.set_shader_parameter("glance",_eyes.get_shader_parameter("glance"))


func _make_contact() -> void:
	if not _staged_finale:
		super._make_contact()
		return
	_stage_contact.clear()
	for index in 2:
		var shadow := MeshInstance3D.new()
		shadow.name = "StageBootContact%d" % index
		shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var decal := PlaneMesh.new()
		decal.size = Vector2(.22,.28)
		shadow.mesh = decal
		var material := ShaderMaterial.new()
		material.shader = FINALE_CONTACT
		material.render_priority = -2
		shadow.material_override = material
		add_child(shadow)
		_stage_contact.append(shadow)
	_sync_stage_contacts()


func _clear_built() -> void:
	for shadow in _stage_contact:
		if is_instance_valid(shadow):
			remove_child(shadow)
			shadow.queue_free()
	_stage_contact.clear()
	_eye_slope = null
	super._clear_built()


func set_finale_boot_offsets(left: Vector3, right: Vector3) -> void:
	_boot_left = left
	_boot_right = right
	_update_staged_boot_shader()
	_sync_stage_contacts()


func _update_staged_boot_shader() -> void:
	if _live_material:
		_live_material.set_shader_parameter("stage_boot_left",_boot_left)
		_live_material.set_shader_parameter("stage_boot_right",_boot_right)


func finale_boot_local(index: int) -> Vector3:
	var mark: Vector2 = BOOT_PINS[index]
	var canvas := Vector2(rig_def.canvas_size)
	var size := (_mesh.mesh as QuadMesh).size
	return Vector3((mark.x-rig_def.feet_pivot.x)/canvas.x*size.x,0.,0.)+(_boot_left if index==0 else _boot_right)


func _sync_stage_contacts() -> void:
	if not _mesh:
		return
	for i in _stage_contact.size():
		var boot := finale_boot_local(i)
		var shadow := _stage_contact[i]
		shadow.position = Vector3(boot.x,.009,boot.z)
		shadow.material_override.set_shader_parameter("weight",(1.-smoothstep(.008,.084,boot.y))*finale_ink_opacity())


func finale_ink_mesh() -> MeshInstance3D:
	return _mesh


func finale_ink_opacity() -> float:
	return _material.albedo_color.a if _material else 0.


func set_finale_ink_opacity(opacity: float) -> void:
	if not _material:
		return
	var ink := _material.albedo_color
	ink.a = clampf(opacity,0.,1.)
	_material.albedo_color = ink
	if _live_material:
		_live_material.set_shader_parameter("tint",ink)
	_sync_stage_contacts()


## Project the two current authored eye centres through the live 2D joint
## and the actual world card, instead of guessing the sprite's eye height.
func finale_world_eyes() -> Vector3:
	if not _mesh or not _viewport or not _rig:
		return global_position + Vector3.UP * (world_height * .862)
	var eyes: Node2D = _rig._bones.get("eyes")
	if not eyes:
		return global_position + Vector3.UP * (world_height * .862)
	var marks: Array = INK_EYES[emotion]
	var placement: Vector2 = (marks[0]+marks[1])*.5*Vector2(rig_def.canvas_size)
	if _eyes and _staged_finale:
		var gaze: Variant = _eyes.get_shader_parameter("glance")
		if gaze is Vector2:
			placement += gaze*Vector2(.00874,.00182)*Vector2(rig_def.canvas_size)
	var in_sheet := eyes.to_global(placement-rig_def.get_layer("eyes").pivot)
	var uv := in_sheet / Vector2(_viewport.size)
	var size := (_mesh.mesh as QuadMesh).size
	var local := Vector3((uv.x-.5)*size.x,(.5-uv.y)*size.y,0.)
	if _staged_finale and _live_material:
		var raw_shape: Variant = _live_material.get_shader_parameter("live_pose")
		var raw_body: Variant = _live_material.get_shader_parameter("live_body")
		var shape: Vector4 = raw_shape if raw_shape is Vector4 else Vector4.ZERO
		var body: Vector4 = raw_body if raw_body is Vector4 else Vector4.ZERO
		var dome := 1./(1.+12.*pow(absf(uv.x-motion_profile.head_pivot.x),2.))
		local.x += size.x*body.x*(1.-smoothstep(.44,.93,uv.y))
		local.z += size.y*(body.y*.026*(1.-smoothstep(.22,.65,uv.y))+shape.w*(dome-.60)*(1.-smoothstep(.51,.94,uv.y)))
	return _mesh.to_global(local)


func _ready() -> void:
	set_meta(&"character_id", Identity.ID)
	rig_def = POSES[emotion]
	super._ready()
	motion_cue(0.0, [1.0, 0.73, 0.18, 0.95][emotion])
	visibility_changed.connect(_sync_activity)
	_sync_activity()


func _sync_activity() -> void:
	if _rig:
		_rig.set_process(is_visible_in_tree())
		_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if is_visible_in_tree() else SubViewport.UPDATE_DISABLED


func _create_rig() -> SpriteRig:
	var puppet := DemonPuppet.new()
	puppet.expression = emotion
	puppet.use_short_lids = cinematic_blink
	puppet.use_staged_lids = _staged_finale
	if motion_profile:
		puppet.gesture_gain = minf(1.22, motion_profile.gesture)
		puppet.transition_gain = motion_profile.transition
	if puppet.use_staged_lids:
		puppet.lid_aperture_changed.connect(_sync_staged_lid_parameters)
	# The moving normal pass reads the same bones as this unlit colour viewport.
	puppet.use_normal_maps = false
	return puppet


func _select_pose() -> void:
	if rig_def != POSES[emotion]:
		rig_def = POSES[emotion]
	play_action()


func rebuild() -> void:
	# Все четыре позы откалиброваны по тому же холсту и точке стоп.
	# Сохраняем живую ViewportTexture, а не меняем квад на неподготовленный viewport.
	if _rig is DemonPuppet and rig_def != null and _rig.rig_def != rig_def:
		var canvas := rig_def.canvas_size
		# The adaptive buffer size does not define whether two authored
		# cels can share bones and viewports; their source canvas does.
		if _rig.rig_def.canvas_size == canvas \
				and _rig.rig_def.feet_pivot == rig_def.feet_pivot:
			_eyes = null
			_eye_slope = null
			_rig.swap_pose(rig_def, emotion)
			bind_live_layers()
			_apply_world_size()
			_apply_material()
			if not _window_scare_primed:
				_sync_activity()
			_window_scare_primed = false
			return
	super.rebuild()
	if _viewport and not Engine.is_editor_hint():
		_sync_activity()


static func pose_texture_paths(index: int) -> PackedStringArray:
	var unique := {}
	var pose = POSES[index]
	for layer in pose.layers:
		var diff_path: String = layer.effective_texture_path()
		if not diff_path.is_empty():
			unique[diff_path] = true
		var norm_path: String = layer.effective_normal_path()
		if not norm_path.is_empty():
			unique[norm_path] = true
	if not pose.composite_normal.is_empty():
		unique[pose.composite_normal] = true
	var mask_path: String = SURFACE_MASKS[clampi(index, 0, SURFACE_MASKS.size() - 1)]
	if ResourceLoader.exists(mask_path):
		unique[mask_path] = true
	return PackedStringArray(unique.keys())


func prepare_pose_textures(index := 0) -> void:
	if index < 0 or index >= POSES.size():
		return
	var extras := PackedStringArray()
	var mask_path: String = SURFACE_MASKS[clampi(index, 0, SURFACE_MASKS.size() - 1)]
	if ResourceLoader.exists(mask_path):
		extras.append(mask_path)
	warm_rig_def(POSES[index], extras)

## Повторить жест текущей эмоции без смены позы.
func play_action() -> void:
	if emotion == Emotion.ANGRY:
		live_accent(0.75, 0.09)
	elif emotion == Emotion.GRIN:
		live_accent(0.38)
	else:
		live_accent(0.0)
	motion_cue(1.0, [1.0, 0.73, 0.18, 0.95][emotion])
	if _rig is DemonPuppet:
		_rig.action_time = 0.0


func next_emotion() -> void:
	emotion = ((emotion + 1) % POSES.size()) as Emotion


class DemonPuppet extends SpriteRig:
	signal lid_aperture_changed
	var expression: Emotion
	var action_time := 1.0
	var gesture_gain := 1.0
	var transition_gain := 1.0
	var settle_age := 1.0
	var use_short_lids:=false
	var use_staged_lids:=false
	var neck_cue:=Vector2.ZERO
	var freeze_blink:=false:
		set(value):
			freeze_blink=value
			if value:_apply_lid(1.)
	var lid_open:=1.

	func _apply_lid(amount:float)->void:
		if is_equal_approx(lid_open,amount):return
		lid_open=amount
		if use_staged_lids:lid_aperture_changed.emit()

	func _update_blink(delta:float)->float:
		if freeze_blink:
			_apply_lid(1.)
			return 1.
		var amount:=super._update_blink(delta)
		# Publish the aperture at the actual pose update, before either
		# viewport draws; never leave the outgoing lid on the incoming face.
		_apply_lid(amount)
		if use_staged_lids:
			return 1. # individual optical lids, not one squashed eye-bone strip
		return lerpf(.66,1.,amount) if use_short_lids else amount

	func swap_pose(pose: SpriteRigDef, face: Emotion) -> void:
		expression = face
		settle_age = 0.0
		if use_short_lids and not use_staged_lids:
			_blink_phase=0.
			_blink_timer=.50
		action_time = 0.0
		reuse_pose(pose)


	func _apply_pose(delta: float) -> void:
		super._apply_pose(delta)
		if _bones.is_empty():
			return
		if playing:
			action_time = minf(1.0, action_time + delta / 0.95)
			settle_age = minf(1.0, settle_age + delta)
		var beat := pow(sin(action_time * PI), 2.0) * gesture_gain
		var head: Node2D = _bones.head
		var torso: Node2D = _bones.torso
		var left: Node2D = _bones.arm_left
		var right: Node2D = _bones.arm_right
		var mouth: Node2D = _bones.mouth
		var settle := transition_gain * exp(-settle_age * 9.0) * sin(settle_age * 19.0)
		head.rotation += deg_to_rad(2.2 * settle)
		head.position.y += 7.0 * settle
		if use_staged_lids:
			head.rotation += deg_to_rad(4.2)*neck_cue.x
			head.position += Vector2(neck_cue.x*7.5,neck_cue.y*8.)
			torso.rotation += deg_to_rad(.48)*neck_cue.x
		# У рогов почти нет запаса сверху (5 px). Компенсируем подъём на вдохе.
		torso.scale.y -= minf(0.068, 0.046 * breath_depth)
		head.position.y += maxf(0.0, breath_depth - 1.0) * 6.0
		match expression:
			Emotion.SURPRISED:
				head.rotation += deg_to_rad(3.0 * beat)
				mouth.scale.y += 0.32 * beat
				_bones.brows.position.y -= 7.0 * beat
			Emotion.THINKING:
				left.rotation *= 0.18
				head.rotation -= deg_to_rad(2.5 * beat)
				_bones.glove.rotation -= deg_to_rad(1.8 * beat)
				_bones.brows.position.y -= 4.0 * beat
			Emotion.ANGRY:
				# Обе перекрещенные руки нарисованы на одном переднем слое.
				left.rotation *= 0.15
				right.rotation *= 0.12
				right.position.y -= 6.0 * beat
				head.position.y += 10.0 * beat
				_bones.brows.position.y += 5.0 * beat
			Emotion.GRIN:
				left.rotation *= 0.45
				var laugh := beat * sin(action_time * TAU * 3.0)
				head.position.y += 8.0 * laugh
				head.rotation += deg_to_rad(3.0 * beat)
				mouth.scale.y += 0.16 * (beat + laugh)
