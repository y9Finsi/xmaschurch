@tool
class_name SpriteRig3D
extends Node3D

## 2.5D-риг в 3D-мире: рендерит SpriteRig в SubViewport (прозрачный фон) и выводит
## на билборд-квад с полноценным PBR-материалом: albedo = живой рендер рига,
## normal map = композитная карта нормалей персонажа (rig_def.composite_normal).
## Реагирует на свет сцены, умеет параллакс от камеры и настройки глубины.
## Origin узла = стопы персонажа. @tool: превью и размер видны прямо в редакторе.

@export var rig_def: SpriteRigDef:
	set(v):
		rig_def = v
		if _assigning_reused_pose:
			return
		if v and v.motion_profile and not motion_profile:
			motion_profile = v.motion_profile
		else:
			_rebuild_if_ready()

const LayersType = preload("res://addons/sprite_rig/live/layers.gd")

const AtmosphereType = preload("res://addons/sprite_rig/live/atmosphere.gd")

@export_group("Size")
## Высота персонажа в метрах (по высоте холста). Меняй прямо в инспекторе/скрипте.
@export_range(0.2, 6.0, 0.01) var world_height: float = 1.75:
	set(v):
		world_height = v
		_apply_world_size()
## Во сколько раз персонаж шире/уже относительно пропорций холста.
@export_range(0.5, 2.0, 0.01) var width_scale: float = 1.0:
	set(v):
		width_scale = v
		_apply_world_size()

@export_group("World")
@export_enum("Fixed Y", "Full", "Off") var billboard_mode: int = 0:
	set(v):
		billboard_mode = v
		_apply_material()

@export_group("Lighting")
## false — unshaded (свет сцены не влияет).
@export var lit: bool = true:
	set(v):
		lit = v
		_apply_material()
@export_range(0.0, 2.0, 0.05) var normal_strength: float = 1.0:
	set(v):
		normal_strength = v
		_apply_material()
## Самоподсветка albedo (0..1): чтобы персонаж не проваливался в чёрное в тёмных сценах.
@export_range(0.0, 1.0, 0.05) var self_illumination: float = 0.35:
	set(v):
		self_illumination = v
		_apply_material()

@export_group("Depth Settings")
## Множитель глубины слоёв рига (2.5D-параллакс внутри квада). 0 — слои не разъезжаются.
@export_range(0.0, 2.0, 0.05) var parallax_depth: float = 1.0:
	set(v):
		parallax_depth = v
		if _rig != null:
			_rig.depth_scale = v * (motion_profile.parallax if motion_profile else 1.0)
## Смотреть на камеру: сдвиг слоёв и взгляд персонажа зависят от положения камеры.
@export var camera_parallax: bool = true
## Дистанция (в метрах) от центра персонажа до камеры, на которой взгляд достигает ±1.
@export_range(0.5, 10.0, 0.1) var parallax_distance: float = 3.0

@export_group("Render")
## Разрешение SubViewport относительно холста рига (0.25 = 336x746 для 1344x2985).
## Base size. Close visible painting may request higher resolution without
## reloading the rig; never enlarge past the original authored canvas.
@export var adaptive_paint_resolution := true
@export_range(0.1, 1.0, 0.05) var render_scale: float = 0.25:
	set(v):
		render_scale = v
		_rebuild_if_ready()
@export var render_priority: int = 0:
	set(v):
		render_priority = v
		_apply_material()
@export var ground_shadow: bool = false:
	set(v):
		ground_shadow = v
		if _rig != null:
			_rig.ground_shadow = v
			_rig.rebuild()

@export_group("Animation")
@export_range(0.4, 2.6, 0.05) var breath_speed: float = 1.0:
	set(v):
		breath_speed = v
		if _rig != null:
			_rig.breath_speed = v * (motion_profile.tempo if motion_profile else 1.0)
@export_range(0.2, 2.0, 0.05) var breath_depth: float = 1.0:
	set(v):
		breath_depth = v
		if _rig != null:
			_rig.breath_depth = v * (motion_profile.breathing if motion_profile else 1.0)
@export_range(0.0, 2.0, 0.05) var sway_amount: float = 1.0:
	set(v):
		sway_amount = v
		if _rig != null:
			_rig.sway_amount = v
@export var playing: bool = true:
	set(v):
		playing = v
		if _rig != null:
			_rig.playing = v

const PAINT_BUCKETS := [0.35, 0.50, 0.65, 0.82, 1.0]
const PAINT_MAX_PIXELS := 1_200_000.0
const PAINT_LITE_PIXELS := 580_000.0
var _active_render_scale := 0.25
var _resolution_age := 0.0
var _viewport: SubViewport
var _rig: SpriteRig
var _mesh: MeshInstance3D
var _material: StandardMaterial3D
var _external_look_active: bool = false
var _external_look: Vector2 = Vector2.ZERO
var _assigning_reused_pose := false


const LiveProfile = preload("res://addons/sprite_rig/live/profile.gd")
const LiveMotion = preload("res://addons/sprite_rig/live/motion.gd")
const LIVE_FINISH = preload("res://addons/sprite_rig/live/finish.gdshader")
@export_group("Live painting")
@export var motion_profile: LiveProfile:
	set(value):
		motion_profile = value
		_rebuild_if_ready()

@export_tool_button("Создать свой профиль") var new_profile = _new_profile

func _new_profile() -> void:
	if motion_profile:
		motion_profile = motion_profile.duplicate(false)
	else:
		var fresh := LiveProfile.new()
		fresh.moving_normals = true
		if rig_def:
			for layer in rig_def.layers:
				if layer.key == "upper":
					fresh.driver = "upper"
				if layer.key == "head":
					fresh.head_pivot = layer.pivot / Vector2(rig_def.canvas_size)
				if layer.key == "torso":
					fresh.center = layer.pivot / Vector2(rig_def.canvas_size) - Vector2(0,.11)
				if layer.key == "eyes":
					fresh.gaze_layer = layer.key
					var middle := layer.pivot / Vector2(rig_def.canvas_size)
					fresh.left_eye = middle - Vector2(.06,0)
					fresh.right_eye = middle + Vector2(.06,0)
		motion_profile = fresh
	notify_property_list_changed()

var _motion := LiveMotion.new()
var _live_material: ShaderMaterial
var _elapsed := 0.0
var _impulse := 0.0
var _damping := 1.0

var _foot: MeshInstance3D
var _eyes: ShaderMaterial
var _accent := 0.0
var _still := 0.0
var _paint_elapsed := 0.0

var _layers: LayersType
var _atmosphere: AtmosphereType
var _last_zone := Vector4(-1, -1, -1, -1)
var _last_anatomy := Vector4(-1, -1, -1, -1)
var _last_bounce := -1.0

func _bind_surface_layers() -> void:
	if not motion_profile or Engine.is_editor_hint():
		return
	if (motion_profile.moving_normals or motion_profile.layer_fields) and lit:
		if not _layers:
			_layers = preload("res://addons/sprite_rig/live/layers.gd").new()
			add_child(_layers)
		_layers.sync_with_source = motion_profile.paint_fps > 0
		_layers.bind(_rig, motion_profile)
	if not _atmosphere and (motion_profile.heat > 0 or motion_profile.echo > 0):
		_atmosphere = preload("res://addons/sprite_rig/live/atmosphere.gd").new()
		add_child(_atmosphere)
		_atmosphere.setup(_viewport)


func _live_eye_shader() -> Shader:
	return preload("res://addons/sprite_rig/live/eyes.gdshader")


func _eye_uv_rect() -> Vector4:
	if not rig_def or not motion_profile or motion_profile.gaze_layer.is_empty():
		return Vector4(0.0, 0.0, 1.0, 1.0)
	var layer := rig_def.get_layer(motion_profile.gaze_layer)
	return layer.canvas_uv_rect(Vector2(rig_def.canvas_size)) if layer else Vector4(0.0, 0.0, 1.0, 1.0)


func _surface_masks_texture() -> Texture2D:
	return null


## Swap cels in the same rig and both viewports. Do not call the ordinary
## rig_def setter alone here; that setter is intentionally a full rebuild.
func reuse_rig_def(pose: SpriteRigDef) -> bool:
	if pose == null or _rig == null or _viewport == null or _rig.rig_def.canvas_size != pose.canvas_size:
		return false
	if rig_def == pose:
		return true
	_assigning_reused_pose = true
	rig_def = pose
	_assigning_reused_pose = false
	_rig.reuse_pose(pose)
	_anchor_rig_viewport()
	_eyes = null
	bind_live_layers()
	_apply_world_size()
	_apply_material()
	if is_visible_in_tree():
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		if _layers:
			_layers.request_update()
	else:
		_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		if _layers:
			_layers.render_target_update_mode = SubViewport.UPDATE_DISABLED
	return true


## Call after replacing a pose in the existing viewport.
func bind_live_layers() -> void:
	_bind_surface_layers()
	var profile := motion_profile
	if not profile or profile.gaze_layer.is_empty() or not _rig:
		return
	var bone: Node2D = _rig._bones.get(profile.gaze_layer)
	if not bone:
		return
	var sprite := bone.get_node_or_null("Sprite") as Sprite2D
	if not sprite:
		return
	var eye_shader := _live_eye_shader()
	if sprite.material is ShaderMaterial and (sprite.material as ShaderMaterial).shader == eye_shader:
		_eyes = sprite.material as ShaderMaterial
	elif sprite.material:
		return
	else:
		_eyes = ShaderMaterial.new()
		_eyes.shader = eye_shader
		sprite.material = _eyes
	_eyes.set_shader_parameter("eye_left", profile.left_eye)
	_eyes.set_shader_parameter("eye_right", profile.right_eye)
	_eyes.set_shader_parameter("eye_radius", profile.eye_radius)
	_eyes.set_shader_parameter("uv_rect", _eye_uv_rect())

func _make_contact() -> void:
	if not motion_profile or not motion_profile.feet:
		return
	_foot = MeshInstance3D.new()
	_foot.name = "Contact"
	_foot.mesh = PlaneMesh.new()
	_foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_foot.position.y = 0.008
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://addons/sprite_rig/live/foot.gdshader")
	_foot.material_override = mat
	add_child(_foot)

## Horror cues are triggered by the story, never on an autonomous timer.
func live_accent(amount: float, hold_seconds := 0.0) -> void:
	_accent = clampf(amount, 0.0, 1.0)
	if motion_profile:
		_still = hold_seconds * motion_profile.stillness


func motion_cue(strength := 1.0, damping := 1.0) -> void:
	_impulse = clampf(strength, -1.0, 1.0)
	_damping = clampf(damping, 0.0, 1.0)

## Only an explicitly staged actor may use live surface lighting with its
## world-space card exposed. Preview, portrait and legacy actors stay as-is.
func _authored_live_orientation() -> bool:
	return false


func _live_gaze_vector() -> Vector2:
	if _external_look_active:
		return _external_look
	return _motion.look if motion_profile.follow and camera_parallax else Vector2.ZERO


func _live_finish_shader() -> Shader:
	return LIVE_FINISH


func _configure_finish() -> void:
	if motion_profile == null or not lit:
		_mesh.material_override = _material
		return
	if _live_material == null:
		_live_material = ShaderMaterial.new()
		_live_material.shader = _live_finish_shader()
	motion_profile.bind_pigment(_live_material)
	_live_material.render_priority = render_priority
	_live_material.set_shader_parameter("facing_mode", 2 if billboard_mode == 2 else billboard_mode)
	_live_material.set_shader_parameter("use_stack", _layers != null)
	if _layers:
		_live_material.set_shader_parameter("stack", _layers.get_texture())
	var masks_tex := _surface_masks_texture()
	_live_material.set_shader_parameter("use_surface_masks", masks_tex != null)
	if masks_tex:
		_live_material.set_shader_parameter("surface_masks", masks_tex)
	_live_material.set_shader_parameter("live_albedo", _viewport.get_texture())
	_live_material.set_shader_parameter("relief_map", _material.normal_texture)
	_live_material.set_shader_parameter("use_relief_map", _material.normal_enabled and _material.normal_texture != null)
	_live_material.set_shader_parameter("relief_depth", LiveProfile.SURFACE_GAIN)
	_live_material.set_shader_parameter("readable_fill", self_illumination)
	_live_material.set_shader_parameter("sheet_size", (_mesh.mesh as QuadMesh).size)
	_live_material.set_shader_parameter("tint", _material.albedo_color)
	_live_material.set_shader_parameter("live_style",motion_profile.unified_style())
	_live_material.set_shader_parameter("live_motion",Vector4(0.,0.,_motion.phase,motion_profile.unified_line()))
	_mesh.material_override = _live_material
	_last_zone = Vector4(-1, -1, -1, -1)
	_last_anatomy = Vector4(-1, -1, -1, -1)
	_last_bounce = -1.0
	_paint_elapsed = 1.0

func _is_mesh_in_frustum(cam: Camera3D) -> bool:
	if cam.is_position_in_frustum(_mesh.global_position):
		return true
	var aabb := _mesh.get_aabb().grow(_mesh.extra_cull_margin * 0.5)
	var xf := _mesh.global_transform
	var center := xf * aabb.get_center()
	var half_h := aabb.size.y * 0.45
	return cam.is_position_in_frustum(center + xf.basis.y * half_h) or cam.is_position_in_frustum(center - xf.basis.y * half_h)

func _canvas_render_size(canvas: Vector2, factor: float) -> Vector2i:
	return Vector2i(maxi(2, roundi(canvas.x*factor)),maxi(2, roundi(canvas.y*factor)))

func _anchor_rig_viewport() -> void:
	var canvas := Vector2(rig_def.canvas_size)
	var center_local := canvas*.5-rig_def.feet_pivot
	_rig.set_rig_transform(Vector2(_viewport.size)*.5-center_local*_active_render_scale,_active_render_scale)

func _refresh_paint_resolution(camera: Camera3D, dt: float) -> void:
	if not adaptive_paint_resolution or not motion_profile.lod:
		return
	_resolution_age += dt
	if _resolution_age < .22:
		return
	_resolution_age = 0.
	if not _is_mesh_in_frustum(camera):
		return
	var canvas := Vector2(rig_def.canvas_size)
	var prefs := get_node_or_null("/root/TapePreferences")
	var low := prefs != null and int(prefs.get("character_material_mode")) == 1
	var max_pixels := PAINT_LITE_PIXELS if low else PAINT_MAX_PIXELS
	var cap := minf(1.,sqrt(max_pixels/(canvas.x*canvas.y)))
	var floor_scale := minf(render_scale,cap)
	var center := _mesh.global_position
	var half_height := global_basis.y * world_height * .5
	if camera.is_position_behind(center + half_height) or camera.is_position_behind(center - half_height):
		return
	var projected := camera.unproject_position(center + half_height).distance_to(camera.unproject_position(center - half_height))
	# Projection returns local viewport (logical) units. A 1920×1080
	# backing store with a 1280×720 canvas must request 1.5× as many
	# paint pixels rather than silently enlarging a low-res viewport.
	var output := get_viewport()
	projected *= clampf(float(output.get_texture().get_height())/maxf(1.,output.get_visible_rect().size.y),.5,3.)
	var requested := clampf(projected*1.12 / canvas.y, floor_scale, cap)
	var desired := cap
	for step in PAINT_BUCKETS:
		var candidate := clampf(step,floor_scale,cap)
		if candidate >= requested:
			desired = candidate
			break
	if desired < _active_render_scale and requested > _active_render_scale*.74 and _active_render_scale <= cap:
		desired = _active_render_scale
	if not is_equal_approx(desired,_active_render_scale):
		_active_render_scale = desired
		_viewport.size = _canvas_render_size(canvas,desired)
		_anchor_rig_viewport()
		_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
		if _layers:
			_layers.request_update()
	if _layers:
		# Normal view follows the same transform and clock. Close slope maps
		# retain source detail instead of a half-rate enlarged relighting.
		var needed := .5 if projected < 320. or low else (1.0 if projected > 560. else .75)
		if not is_equal_approx(_layers._source_quality,needed) or _layers.size != _canvas_render_size(Vector2(_viewport.size),needed):
			_layers.set_buffer_scale(needed)
			_layers.request_update()

func _update_live(dt: float) -> void:
	var profile := motion_profile
	var surface := _mesh.material_override as ShaderMaterial
	if surface == null or profile == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var relative := global_transform.affine_inverse() * cam.global_position
	var distance := relative.length()
	_refresh_paint_resolution(cam, dt)
	var detail := 1.0 - smoothstep(4.0, 12.0, distance) if profile.lod else 1.0
	_still = maxf(0.0, _still - dt)
	_rig.playing = playing and _still <= 0.0
	_elapsed += dt
	if surface == _live_material:
		surface.set_shader_parameter("tint", _material.albedo_color)
		if profile.paint_fps > 0:
			_paint_elapsed += dt
			var interval := 1.0 / profile.paint_fps
			if profile.lod:
				interval = maxf(interval, (1.0 - detail) / 12.0)
			if _paint_elapsed >= interval:
				_paint_elapsed = fmod(_paint_elapsed, interval)
				if _is_mesh_in_frustum(cam) or distance < world_height * 1.6 or _viewport.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE:
					_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
					if _layers:
						_layers.request_update()
		elif _viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED:
			_viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	if _foot:
		_foot.rotation.y = _motion.facing
		_foot.material_override.set_shader_parameter("opacity", _material.albedo_color.a)
	if _elapsed < lerpf(0.083, 0.0, detail) and surface != _live_material:
		return
	dt = _elapsed
	_elapsed = 0.0
	_motion.track(relative, world_height, dt)
	if profile.follow and camera_parallax and not _external_look_active:
		_rig.pointer_active = true
		_rig.pointer_look = (_motion.delay * profile.gaze * detail).clamp(Vector2(-1,-1), Vector2.ONE)
	if _eyes:
		var gaze := _live_gaze_vector()
		_eyes.set_shader_parameter("glance", (gaze * profile.gaze * detail).clamp(Vector2(-1,-1),Vector2.ONE))
		_eyes.set_shader_parameter("glow", _accent * profile.glow)
	if _rig.playing:
		_accent = maxf(0.0, _accent - dt * 1.5)
		_motion.phase += dt * profile.tempo
		_impulse *= exp(-6.0 * dt)
	var phase := _motion.phase
	if profile.cadence > 0:
		phase = floorf(phase * profile.cadence) / profile.cadence
	var target := Vector2(sin(phase * 0.84) * 0.003 * sway_amount, -0.0025 * sin(phase * 2.15) * breath_depth)
	if _rig.visible and _rig._bones.has(profile.driver):
		var joint: Node2D = _rig._bones[profile.driver]
		var anchor: Vector2 = _rig._base_pos[profile.driver]
		target += (joint.position - anchor) / Vector2(rig_def.canvas_size)
	target.y -= 0.005 * _impulse
	var spring := _motion.step(target, dt if _rig.playing else 0.0)
	spring = (spring * profile.inertia * _damping * detail).limit_length(0.00335)
	var zone := Vector4(profile.center.x, profile.center.y, profile.radius.x, profile.radius.y)
	if zone != _last_zone:
		_last_zone = zone
		surface.set_shader_parameter("live_zone", zone)
	if not is_equal_approx(profile.bounce, _last_bounce):
		_last_bounce = profile.bounce
		surface.set_shader_parameter("live_bounce", profile.bounce)
	var anat := Vector4(profile.head_pivot.x, profile.head_pivot.y, profile.hair_span.x, profile.hair_span.y)
	if anat != _last_anatomy:
		_last_anatomy = anat
		surface.set_shader_parameter("anatomy", anat)
	surface.set_shader_parameter("live_style",profile.unified_style(detail))
	if _atmosphere:
		var strength := _accent * _material.albedo_color.a * detail
		_atmosphere.update_cue(dt, world_height, (_mesh.mesh as QuadMesh).size.x, _motion.facing, phase, profile.heat*strength, profile.echo*strength)
	surface.set_shader_parameter("live_motion", Vector4(spring.x, spring.y, phase, profile.unified_line(detail) + profile.mood * _accent * 0.45 * detail))
	if surface == _live_material:
		var pitch := clampf(atan2(world_height * 0.89 - relative.y, maxf(0.2, Vector2(relative.x,relative.z).length())), -0.6, 0.65)
		var hair := (sin(phase*2.7)*0.004 - _motion.airflow*0.007) * profile.hair * detail
		surface.set_shader_parameter("live_pose", Vector4(_motion.facing if profile.follow else atan2(relative.x,relative.z), pitch*0.73 if profile.follow else 0.0, hair, 0.026*detail*profile.curvature))
		var near := 1.0 - smoothstep(world_height*.32, world_height*.89, Vector2(relative.x,relative.z).length())
		var shift := sin(phase*.84)*profile.weight*.006*detail
		surface.set_shader_parameter("live_body", Vector4(shift, near*profile.approach, _accent*profile.heat, _motion.delay.x))


func _ready() -> void:
	if not Engine.is_editor_hint():
		if motion_profile:
			# Keep one authored resource on disk, with independent runtime controls.
			motion_profile = motion_profile.duplicate(false)
		elif rig_def and lit:
			# A newly scripted world rig uses the neutral paper finish even when
			# it has no authored motion profile yet. Unlit/preview keep their explicit setup.
			motion_profile = preload("res://addons/sprite_rig/live/paper.tres").duplicate(false)
	rebuild()


func _process(delta: float) -> void:
	if _rig == null or not is_visible_in_tree():
		return
	var live_owns_look := (not Engine.is_editor_hint()
		and _mesh != null
		and _mesh.material_override == _live_material
		and motion_profile != null
		and motion_profile.follow
		and camera_parallax
		and not _external_look_active)
	if not live_owns_look:
		_update_pointer()
	if not Engine.is_editor_hint():
		_update_live(delta)


func _update_pointer() -> void:
	if _rig == null:
		return
	if Engine.is_editor_hint():
		# В редакторе камеры сцены нет — слои стоят ровно, превью просто дышит.
		_rig.pointer_active = false
		return
	if _external_look_active:
		_rig.pointer_active = true
		_rig.pointer_look = _external_look
		return
	if not camera_parallax:
		_rig.pointer_active = false
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_rig.pointer_active = false
		return
	# Положение камеры в локальных координатах персонажа относительно центра квада.
	var local := global_transform.affine_inverse() * cam.global_position
	var rel := local - _mesh.position
	_rig.pointer_active = true
	_rig.pointer_look = Vector2(
		clampf(rel.x / parallax_distance, -1.0, 1.0),
		clampf(-rel.y / parallax_distance, -1.0, 1.0))


## Ручное управление взглядом (например, смотреть на игрока). Отключает camera_parallax до clear_look().
func set_look(look: Vector2) -> void:
	_external_look_active = true
	_external_look = look


func clear_look() -> void:
	_external_look_active = false


## Быстро задать размер в метрах (алиас для world_height).
func set_world_height(height: float) -> void:
	world_height = height


## Пересобрать ноду из rig_def (после смены ресурса/настроек в рантайме).
func rebuild() -> void:
	_clear_built()
	if rig_def == null:
		push_warning("SpriteRig3D: rig_def не задан")
		return

	var canvas := Vector2(rig_def.canvas_size)
	# 1. SubViewport с 2D-ригом.
	_active_render_scale = render_scale
	_resolution_age = .22
	var vp_size := _canvas_render_size(canvas,_active_render_scale)
	_viewport = SubViewport.new()
	_viewport.name = "RigViewport"
	_viewport.size = vp_size
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	_rig = _create_rig()
	_rig.name = "Rig"
	_rig.rig_def = rig_def
	_rig.mode_3d = true
	_rig.canvas_tilt = false
	_rig.auto_orbit = false
	_rig.ground_shadow = ground_shadow
	_rig.breath_speed = breath_speed
	_rig.breath_depth = breath_depth
	_rig.sway_amount = sway_amount
	_rig.depth_scale = parallax_depth
	_rig.playing = playing
	if motion_profile:
		_rig.blink_rate = motion_profile.blink_rate
		_rig.breath_speed *= motion_profile.tempo
		_rig.breath_depth *= motion_profile.breathing
		_rig.depth_scale *= motion_profile.parallax
	_viewport.add_child(_rig)
	_anchor_rig_viewport()

	# 2. Квад-билборд. Низ квада = линия стоп (feet_pivot).
	var quad := QuadMesh.new()
	if motion_profile:
		quad.subdivide_width = 14
		quad.subdivide_depth = 32
	_mesh = MeshInstance3D.new()
	_mesh.name = "Quad"
	_mesh.mesh = quad
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)

	# 3. Материал: живой рендер + карта нормалей.
	_material = StandardMaterial3D.new()
	_material.albedo_texture = _viewport.get_texture()
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mesh.material_override = _material
	bind_live_layers()
	_make_contact()
	_apply_world_size()
	_apply_material()


func _clear_built() -> void:
	# Only generated nodes belong to this builder. Keep markers, lights and gameplay children.
	for child in [_layers, _atmosphere, _foot, _mesh, _viewport]:
		if is_instance_valid(child):
			remove_child(child)
			child.queue_free()
	_live_material = null
	_motion = LiveMotion.new()
	_layers = null
	_atmosphere = null
	_foot = null
	_eyes = null
	_viewport = null
	_rig = null
	_mesh = null
	_material = null


func _rebuild_if_ready() -> void:
	if _mesh != null and is_instance_valid(_mesh):
		rebuild()


## Размер в мире: высота/ширина квада и его положение относительно стоп.
func _apply_world_size() -> void:
	if _mesh == null or _material == null or rig_def == null:
		return
	var canvas := Vector2(rig_def.canvas_size)
	var feet := rig_def.feet_pivot
	if _foot:
		(_foot.mesh as PlaneMesh).size = Vector2(.39,.23)*world_height
	var width := world_height * (canvas.x / canvas.y) * width_scale
	var quad := _mesh.mesh as QuadMesh
	if quad != null:
		quad.size = Vector2(width, world_height)
	# В 3D +Y — вверх (в холсте y растёт вниз), поэтому центр квада поднят на высоту стоп.
	_mesh.position = Vector3(
		(canvas.x * 0.5 - feet.x) / canvas.x * width,
		(feet.y / canvas.y - 0.5) * world_height,
		0.0)
	if _live_material:
		_live_material.set_shader_parameter("sheet_size", quad.size)
	_mesh.extra_cull_margin = maxf(width, world_height) * 0.5


func _apply_material() -> void:
	if _material == null or _viewport == null or rig_def == null:
		return
	_material.render_priority = render_priority
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED

	# Карта нормалей.
	var has_normal := lit and rig_def.composite_normal != "" and ResourceLoader.exists(rig_def.composite_normal)
	_material.normal_enabled = has_normal
	if has_normal:
		_material.normal_texture = load(rig_def.composite_normal)
		_material.normal_scale = normal_strength

	# Самоподсветка albedo, чтобы персонаж читался в тёмных сценах.
	var has_emission := lit and self_illumination > 0.0
	_material.emission_enabled = has_emission
	if has_emission:
		_material.emission = Color(1, 1, 1)
		_material.emission_energy_multiplier = self_illumination
		_material.emission_texture = _viewport.get_texture()
		_material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY

	match billboard_mode:
		0:
			_material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		1:
			_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_:
			_material.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	_material.billboard_keep_scale = true
	_configure_finish()


var _pose_textures: Array[Texture2D] = []
var _pose_warming: Variant = null
var _pose_warmup_done := false

static func rig_texture_paths(pose: SpriteRigDef) -> PackedStringArray:
	var unique := {}
	if pose == null:
		return PackedStringArray()
	for layer in pose.layers:
		var diff_path: String = layer.effective_texture_path()
		if not diff_path.is_empty():
			unique[diff_path] = true
		var norm_path: String = layer.effective_normal_path()
		if not norm_path.is_empty():
			unique[norm_path] = true
	if not pose.composite_normal.is_empty():
		unique[pose.composite_normal] = true
	return PackedStringArray(unique.keys())

func warm_rig_def(pose: SpriteRigDef, extra_paths: PackedStringArray = PackedStringArray()) -> void:
	if pose == null or _pose_warming == pose:
		return
	_pose_warming = pose
	_pose_warmup_done = false
	_pose_textures.clear()
	var paths := rig_texture_paths(pose)
	for extra in extra_paths:
		if not extra.is_empty() and not paths.has(extra):
			paths.append(extra)
	_warm_paths_while_alive(get_tree(), weakref(self), pose, paths)

func clear_pose_warmup() -> void:
	_pose_warming = null
	_pose_warmup_done = false
	_pose_textures.clear()

static func _warm_paths_while_alive(tree: SceneTree, actor_ref: WeakRef, token: Variant, paths: PackedStringArray) -> void:
	if tree == null:
		return
	for path in paths:
		var actor = actor_ref.get_ref()
		if not is_instance_valid(actor) or not actor.is_inside_tree() or actor._pose_warming != token:
			return
		if ResourceLoader.load_threaded_request(path, "Texture2D") != OK:
			continue
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		var tex: Texture2D
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			tex = ResourceLoader.load_threaded_get(path) as Texture2D
		actor = actor_ref.get_ref()
		if not is_instance_valid(actor) or not actor.is_inside_tree() or actor._pose_warming != token:
			return
		if tex:
			actor._pose_textures.append(tex)
		await tree.process_frame
	var actor = actor_ref.get_ref()
	if is_instance_valid(actor) and actor.is_inside_tree() and actor._pose_warming == token:
		actor._pose_warmup_done = true

## Внутренний 2D-риг (для прямого доступа к параметрам дыхания/взгляда).
func get_rig() -> SpriteRig:
	return _rig


## Персонажи с собственными жестами могут расширить базовую анимацию SpriteRig.
func _create_rig() -> SpriteRig:
	return SpriteRig.new()
