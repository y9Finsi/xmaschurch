extends Node
## Opt-in renderer profiles. Scene fog/lighting, HUD and color grade retain
## their authored values; only 3D sampling quality and optional IBL change.

const ORIGINAL := 0
const LOW := 1
const BALANCED := 2
const HIGH := 3
const PROFILES := [ORIGINAL, LOW, BALANCED, HIGH]
const LABELS := ["Как в игре", "Низкая", "Сбалансированная", "Высокая"]
const HINT := "Низкое: облегчённая 3D-картинка без изменения интерфейса и сюжетных эффектов. Сбалансированное и высокое требуют Forward+."
const LOW_RENDER_GLOBAL := &"xmas_low_render"
const LOW_SCALE := .65
const BLUR_EFFECT := preload("res://scripts/velocity_motion_blur.gd")
const LIGHTING_GROUP := &"aaa_lighting_controller"
const LIGHTING_METHOD := &"set_aaa_lighting_enabled"
const SMOOTH_FRAMES := 8
const RIG_SCRIPTS := [
	"res://addons/sprite_rig/rig/sprite_rig_3d.gd",
	"res://addons/sprite_rig/live/cutout.gd",
	"res://scenes/dreams/snow_road/tableau_actor.gd",
]

var _profile := -1
var _forward_plus := false
var _has_display := false
var _low_environment: Environment
var _driver_name := ""
var _launch_scale := 1.0
var _launch_scaling_mode := Viewport.SCALING_3D_MODE_BILINEAR
var _launch_msaa := Viewport.MSAA_DISABLED
var _launch_screen_aa := Viewport.SCREEN_SPACE_AA_DISABLED
var _launch_taa := false
var _launch_ssao := RenderingServer.ENV_SSAO_QUALITY_MEDIUM
var _launch_ssao_half_size := true
var _launch_ssao_adaptive := .5
var _launch_ssao_blur := 2
var _launch_ssao_fade_from := 50.0
var _launch_ssao_fade_to := 300.0
var _launch_fog_size := 64
var _launch_fog_depth := 64
var _launch_directional := RenderingServer.SHADOW_QUALITY_SOFT_LOW
var _launch_positional := RenderingServer.SHADOW_QUALITY_SOFT_LOW
var _launch_glow_bicubic := true
var _rigs: Dictionary[int, Node3D] = {}
var _compositors: Dictionary[int, WorldEnvironment] = {}
var _rig_script_cache: Dictionary[String, bool] = {}
var _camera_id := 0
var _scene_id := 0
var _last_camera := Transform3D.IDENTITY
var _stable_frames := 0
var _taa_requested := false
var _blur_requested := false
var _blur_camera: Camera3D
var _blur_stack: Compositor
var _blur_effect: CompositorEffect
var _blur_failure := ""
var _temporal_block_reason := ""
var _motion_block_reason := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# After scene motion and the shared world look.
	process_priority = 1100
	set_process(false)
	var viewport := get_tree().root
	_launch_scale = viewport.scaling_3d_scale
	_launch_scaling_mode = viewport.scaling_3d_mode
	_launch_msaa = viewport.msaa_3d
	_launch_screen_aa = viewport.screen_space_aa
	_launch_taa = viewport.use_taa
	_has_display = DisplayServer.get_name() != "headless"
	_driver_name = RenderingServer.get_current_rendering_driver_name()
	_forward_plus = (RenderingServer.get_current_rendering_method() == "forward_plus"
		and RenderingServer.get_rendering_device() != null)
	if _forward_plus:
		_read_engine_quality()
	get_tree().node_added.connect(_node_added)
	get_tree().node_removed.connect(_node_removed)


func supports_render_profiles() -> bool:
	return _has_display


func profile_choices() -> Array:
	if not _has_display:
		return []
	return PROFILES.duplicate() if _forward_plus else [ORIGINAL, LOW]


func uses_low_budget() -> bool:
	return _has_display and _profile == LOW


func _effective_profile() -> int:
	if not _has_display or _profile not in PROFILES or (not _forward_plus and _profile > LOW):
		return ORIGINAL
	return _profile


func _read_engine_quality() -> void:
	# The renderer exposes setters but not global getters. The project
	# settings, including feature overrides, are the original source.
	const SSAO := "rendering/environment/ssao/"
	const FOG := "rendering/environment/volumetric_fog/"
	const SHADOW := "rendering/lights_and_shadows/"
	_launch_ssao = int(ProjectSettings.get_setting_with_override(SSAO + "quality")) as RenderingServer.EnvironmentSSAOQuality
	_launch_ssao_half_size = bool(ProjectSettings.get_setting_with_override(SSAO + "half_size"))
	_launch_ssao_adaptive = float(ProjectSettings.get_setting_with_override(SSAO + "adaptive_target"))
	_launch_ssao_blur = int(ProjectSettings.get_setting_with_override(SSAO + "blur_passes"))
	_launch_ssao_fade_from = float(ProjectSettings.get_setting_with_override(SSAO + "fadeout_from"))
	_launch_ssao_fade_to = float(ProjectSettings.get_setting_with_override(SSAO + "fadeout_to"))
	_launch_fog_size = int(ProjectSettings.get_setting_with_override(FOG + "volume_size"))
	_launch_fog_depth = int(ProjectSettings.get_setting_with_override(FOG + "volume_depth"))
	_launch_directional = int(ProjectSettings.get_setting_with_override(SHADOW + "directional_shadow/soft_shadow_filter_quality")) as RenderingServer.ShadowQuality
	_launch_positional = int(ProjectSettings.get_setting_with_override(SHADOW + "positional_shadow/soft_shadow_filter_quality")) as RenderingServer.ShadowQuality
	_launch_glow_bicubic = int(ProjectSettings.get_setting_with_override("rendering/environment/glow/upscale_mode")) == 1


func configure(profile: int) -> void:
	profile = profile if profile in PROFILES else ORIGINAL
	if _profile == profile:
		return
	var initial := _profile < 0
	var was_low := uses_low_budget()
	_profile = profile
	_detach_blur()
	_apply_lighting()
	if not _has_display:
		return
	if was_low != uses_low_budget():
		RenderingServer.global_shader_parameter_set(LOW_RENDER_GLOBAL, uses_low_budget())
		if was_low:
			_set_low_environment(null)
	# Compatibility can apply LOW's content budget and bilinear scaling even
	# without the Forward+ rendering effects. Keep unsupported saved choices.
	profile = _effective_profile()
	if initial and profile == ORIGINAL:
		return
	_stable_frames = 0
	_camera_id = 0
	_scene_id = 0
	_rigs.clear()
	_compositors.clear()
	set_process(false)
	var viewport := get_tree().root
	if profile == ORIGINAL:
		viewport.scaling_3d_scale = _launch_scale
		viewport.scaling_3d_mode = _launch_scaling_mode
		viewport.msaa_3d = _launch_msaa
		viewport.screen_space_aa = _launch_screen_aa
		viewport.use_taa = _launch_taa
		if _forward_plus:
			_apply_engine_quality(_launch_ssao, _launch_ssao_half_size, _launch_ssao_blur,
				_launch_fog_size, _launch_fog_depth, _launch_directional, _launch_positional, _launch_glow_bicubic)
		return
	viewport.use_taa = false
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	# FSR 1 is spatial: unlike FSR 2 it requires no jitter or temporal history.
	match profile:
		LOW:
			viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			viewport.scaling_3d_scale = LOW_SCALE
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			if _forward_plus:
				_apply_engine_quality(RenderingServer.ENV_SSAO_QUALITY_VERY_LOW, true, 0, 32, 32,
					RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW, false)
			_sync_low_environment()
			set_process(true)
		BALANCED:
			viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR
			viewport.scaling_3d_scale = .85
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
			_apply_engine_quality(RenderingServer.ENV_SSAO_QUALITY_MEDIUM, true, 2, 64, 64,
				RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_LOW, true)
		HIGH:
			viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			viewport.scaling_3d_scale = 1.0
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA
			_apply_engine_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH, false, 2, 80, 72,
				RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, true)
			_update_guard_monitor()


func _apply_engine_quality(ao: RenderingServer.EnvironmentSSAOQuality, half_size: bool,
		blur: int, fog_size: int, fog_depth: int, directional: RenderingServer.ShadowQuality,
		positional: RenderingServer.ShadowQuality, glow_bicubic: bool) -> void:
	RenderingServer.environment_set_ssao_quality(ao, half_size, _launch_ssao_adaptive,
		blur, _launch_ssao_fade_from, _launch_ssao_fade_to)
	# Froxel resolution changes sampling cost, not authored density or length.
	RenderingServer.environment_set_volumetric_fog_volume_size(fog_size, fog_depth)
	RenderingServer.directional_soft_shadow_filter_set_quality(directional)
	RenderingServer.positional_soft_shadow_filter_set_quality(positional)
	RenderingServer.environment_glow_set_use_bicubic_upscale(glow_bicubic)


func _advanced_lighting_requested() -> bool:
	return _forward_plus and _profile in [BALANCED, HIGH]


func _apply_lighting() -> void:
	get_tree().call_group(LIGHTING_GROUP, LIGHTING_METHOD, _advanced_lighting_requested())


func _node_added(node: Node) -> void:
	# The controller may join its group in _ready. Defer until initialized.
	if node.has_method(LIGHTING_METHOD):
		_sync_new_lighting.call_deferred(node.get_instance_id())
	if _profile == HIGH and is_processing():
		_watch_guard(node)


func _sync_new_lighting(id: int) -> void:
	var node := instance_from_id(id) as Node
	if is_instance_valid(node) and node.is_inside_tree() and node.is_in_group(LIGHTING_GROUP):
		node.call(LIGHTING_METHOD, _advanced_lighting_requested())


func _node_removed(node: Node) -> void:
	var id := node.get_instance_id()
	_rigs.erase(id)
	_compositors.erase(id)


func _scan_guards(node: Node) -> void:
	_watch_guard(node)
	for child in node.get_children():
		_scan_guards(child)


func _watch_guard(node: Node) -> void:
	if node is WorldEnvironment:
		_compositors[node.get_instance_id()] = node
		return
	var script := node.get_script() as Script
	if script == null:
		return
	var path := script.resource_path
	var uses_rig := false
	if _rig_script_cache.has(path):
		uses_rig = _rig_script_cache[path]
	else:
		var cursor := script
		while cursor != null:
			if cursor.resource_path in RIG_SCRIPTS:
				uses_rig = true
				break
			cursor = cursor.get_base_script()
		if not path.is_empty():
			_rig_script_cache[path] = uses_rig
	if uses_rig:
		var visual := node as Node3D
		if visual == null:
			visual = node.get_parent() as Node3D
		if visual != null:
			_rigs[node.get_instance_id()] = visual


func set_taa_requested(enabled: bool) -> void:
	if _taa_requested == enabled:
		return
	_taa_requested = enabled
	_update_guard_monitor()


func set_motion_blur_requested(enabled: bool) -> void:
	if _blur_requested == enabled:
		return
	_blur_requested = enabled
	_blur_failure = ""
	if not enabled:
		_detach_blur()
		# Drop all owned rendering resources when the user explicitly opts out.
		_blur_effect = null
	_update_guard_monitor()


func supports_temporal_experiments() -> bool:
	return temporal_experiment_block_reason().is_empty()


func temporal_experiment_block_reason() -> String:
	if not _forward_plus:
		return "requires_forward_plus"
	# The real full-world Metal runs stalled in AGX shader compilation when
	# either effect requested motion-vector variants. A simple GPU fixture
	# validated the blur shader, not the full game. Keep Mac gameplay spatial.
	if _driver_name == "metal":
		return "cold_pipeline_unvalidated_metal"
	# No other backend has a completed full-world motion-vector QA yet.
	# Primitive shader validation alone must not enable a production effect.
	return "full_world_backend_unvalidated"


func temporal_experiment_unavailable_hint() -> String:
	match temporal_experiment_block_reason():
		"cold_pipeline_unvalidated_metal":
			return "Недоступно на Metal: компиляция шейдеров движения в этой игре может надолго остановить рендеринг. Высокое качество использует SMAA."
		"requires_forward_plus":
			return "Недоступно: для временных эффектов требуется Forward+."
		"full_world_backend_unvalidated":
			return "Недоступно до проверки временных эффектов в полной игре на этом графическом драйвере."
		_:
			return ""


func _update_guard_monitor() -> void:
	if not _forward_plus or _profile != HIGH:
		return
	var capable := supports_temporal_experiments()
	var should_watch := capable and (_taa_requested or _blur_requested)
	_stable_frames = 0
	_camera_id = 0
	_scene_id = 0
	if should_watch and not is_processing():
		_scan_guards(get_tree().root)
	set_process(should_watch)
	if should_watch:
		# Keep the first render spatial; enabling a temporal feature may trigger
		# new motion-vector pipelines at the next safe free-running camera.
		_process(0.0)
	else:
		_detach_blur()
		_rigs.clear()
		_compositors.clear()
		_temporal_block_reason = "not_requested" if capable else temporal_experiment_block_reason()
		_motion_block_reason = _temporal_block_reason
		var viewport := get_tree().root
		viewport.use_taa = false
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_SMAA


func _detach_blur() -> void:
	if is_instance_valid(_blur_camera) and _blur_camera.compositor == _blur_stack:
		# We only ever take an empty camera slot. Don't overwrite a later
		# compositor installed by a story or another owner.
		_blur_camera.compositor = null
	_blur_camera = null
	_blur_stack = null


func _blur_gameplay_safe(camera: Camera3D, scene: Node) -> bool:
	_motion_block_reason = _blur_gameplay_block_reason(camera, scene)
	return _motion_block_reason.is_empty()


func _blur_gameplay_block_reason(camera: Camera3D, scene: Node) -> String:
	if not _blur_requested:
		return "not_requested"
	if not _blur_failure.is_empty():
		return "gpu_failure"
	if scene == null or scene.scene_file_path != "res://main.tscn":
		return "not_main_world"
	if not _temporal_safe(camera, scene):
		return "temporal:" + _temporal_block_reason
	if camera.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return "non_perspective_camera"
	var player := get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player) or not player.is_ancestor_of(camera):
		return "not_player_camera"
	if camera != player.get_node_or_null("Camera3D"):
		return "not_player_camera_node"
	if not bool(player.get("can_move")) or bool(player.get("is_fading")):
		return "player_locked_or_fading"
	var host := camera.get_node_or_null("PhantomCameraHost")
	if host == null or not host.has_method("get_active_pcam") or not host.has_method("get_trigger_pcam_tween"):
		return "phantom_host_unavailable"
	if host.call("get_active_pcam") != player.get_node_or_null("Head/PlayerPhantomCamera"):
		return "not_player_phantom_camera"
	if bool(host.call("get_trigger_pcam_tween")):
		return "phantom_camera_tween"
	return ""


func _attach_blur(camera: Camera3D) -> void:
	if _blur_camera == camera and camera.compositor == _blur_stack:
		_blur_effect.set_camera_clips(camera.near, camera.far)
		return
	_detach_blur()
	if camera.compositor != null:
		return
	if _blur_effect == null:
		_blur_effect = BLUR_EFFECT.new()
	_blur_effect.set_camera_clips(camera.near, camera.far)
	_blur_stack = Compositor.new()
	_blur_stack.compositor_effects = [_blur_effect]
	_blur_camera = camera
	camera.compositor = _blur_stack


func _rig_near_screen(rig: Node3D, camera: Camera3D) -> bool:
	# A rig's origin is at its feet; project a conservative world-space sphere
	# around its body, including a screen-edge margin. This avoids disabling
	# temporal AA because of a distant actor several rooms behind the camera.
	var pose := camera.get_camera_transform()
	var center := rig.global_position + Vector3.UP * 1.2
	var scale := rig.global_basis.get_scale().abs()
	var radius := 4.0 * maxf(1.0, maxf(scale.x, maxf(scale.y, scale.z)))
	if center.distance_to(pose.origin) <= radius * 1.5:
		return true
	if camera.is_position_behind(center):
		return false
	var pixel := camera.unproject_position(center)
	var other_x := camera.unproject_position(center + pose.basis.x.normalized() * radius)
	var other_y := camera.unproject_position(center + pose.basis.y.normalized() * radius)
	var margin := maxf(pixel.distance_to(other_x), pixel.distance_to(other_y)) * 1.3 + 24.0
	return camera.get_viewport().get_visible_rect().grow(margin).has_point(pixel)


func _temporal_safe(camera: Camera3D, scene: Node) -> bool:
	_temporal_block_reason = _temporal_block(camera, scene)
	return _temporal_block_reason.is_empty()


func _temporal_block(camera: Camera3D, scene: Node) -> String:
	if camera == null or scene == null:
		return "no_camera_or_scene"
	if get_tree().paused:
		return "tree_paused"
	# Snow Road composites from a separate camera without matching temporal
	# jitter. Keep the whole dream spatial regardless of the current route.
	if scene.scene_file_path.ends_with("/dream_3.tscn"):
		return "dream3_compositor"
	if camera.compositor != null and camera.compositor != _blur_stack:
		return "camera_compositor"
	for world_env in _compositors.values():
		if is_instance_valid(world_env) and world_env.get_viewport() == camera.get_viewport() and world_env.compositor != null:
			return "world_compositor:" + str(world_env.get_path())
	# Painted rig movement changes texture/alpha inside a static quad.
	# Those motions do not have corresponding geometric motion vectors.
	for rig in _rigs.values():
		if (is_instance_valid(rig) and rig.is_inside_tree() and rig.is_visible_in_tree()
			and rig.get_viewport() == camera.get_viewport() and _rig_near_screen(rig, camera)):
			return "near_screen_rig:" + str(rig.get_path())
	var handoff := get_node_or_null("/root/SceneHandoff")
	if handoff != null and bool(handoff.get("busy")):
		return "scene_handoff"
	return ""


func _sync_low_environment() -> void:
	var camera := get_tree().root.get_camera_3d()
	var active: Environment
	if camera != null:
		active = camera.environment
		if active == null:
			var world := camera.get_world_3d()
			if world != null:
				active = world.environment if world.environment != null else world.fallback_environment
	if active != _low_environment:
		_set_low_environment(active)


func _set_low_environment(active: Environment) -> void:
	if _low_environment != null:
		_low_environment.changed.disconnect(_apply_low_ssao)
		_write_ssao(_low_environment, _low_environment.ssao_enabled)
	_low_environment = active
	if _low_environment != null:
		_low_environment.changed.connect(_apply_low_ssao)
		_apply_low_ssao()


func _apply_low_ssao() -> void:
	if _low_environment != null and _low_environment.ssao_enabled:
		_write_ssao(_low_environment, false)


func _write_ssao(env: Environment, enabled: bool) -> void:
	# Override the renderer only. Authored resource values remain available to
	# phase tweens and are immediately restored on camera/profile changes.
	RenderingServer.environment_set_ssao(env.get_rid(), enabled, env.ssao_radius,
		env.ssao_intensity, env.ssao_power, env.ssao_detail, env.ssao_horizon,
		env.ssao_sharpness, env.ssao_light_affect, env.ssao_ao_channel_affect)


func _exit_tree() -> void:
	if uses_low_budget():
		_set_low_environment(null)
		RenderingServer.global_shader_parameter_set(LOW_RENDER_GLOBAL, false)


func _process(_delta: float) -> void:
	if uses_low_budget():
		_sync_low_environment()
		return
	if _profile != HIGH or not supports_temporal_experiments():
		return
	var viewport := get_tree().root
	var camera := viewport.get_camera_3d()
	var scene := get_tree().current_scene
	var camera_id := camera.get_instance_id() if camera != null else 0
	var scene_id := scene.get_instance_id() if scene != null else 0
	var cut := camera_id != _camera_id or scene_id != _scene_id
	if camera != null:
		var pose := camera.get_camera_transform()
		if not cut and (pose.origin.distance_to(_last_camera.origin) > 2.0
			or pose.basis.z.normalized().dot(_last_camera.basis.z.normalized()) < .9):
			cut = true
		_last_camera = pose
	_camera_id = camera_id
	_scene_id = scene_id
	var safe := _temporal_safe(camera, scene)
	if cut:
		_temporal_block_reason = "camera_or_scene_cut"
	if cut or not safe:
		_stable_frames = 0
	else:
		_stable_frames = mini(_stable_frames + 1, SMOOTH_FRAMES)
	var stable := _stable_frames >= SMOOTH_FRAMES
	if _blur_effect != null:
		var report: Dictionary = _blur_effect.report()
		var fault := str(report.get("error", ""))
		if not fault.is_empty():
			# Fail closed: no lingering motion-vector pass/pixel blur after
			# an incompatible GPU buffer or shader failure. A new explicit
			# opt-in can retry; otherwise preserve the spatial/TAA fallback.
			_blur_failure = fault
			_detach_blur()
			_blur_effect = null
	var blur_allowed := false
	if not stable:
		_motion_block_reason = "not_requested" if not _blur_requested else ("waiting_for_stable_frames" if _temporal_block_reason.is_empty() else "temporal:" + _temporal_block_reason)
	else:
		blur_allowed = _blur_gameplay_safe(camera, scene)
	if blur_allowed:
		_attach_blur(camera)
	else:
		_detach_blur()
	# The experimental blur is rendered before transparencies and never
	# combined with temporal history. The spatial fallback remains on.
	var use_temporal := _taa_requested and stable and _blur_stack == null
	if viewport.use_taa != use_temporal:
		viewport.use_taa = use_temporal
		viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED if use_temporal else Viewport.SCREEN_SPACE_AA_SMAA


func status() -> Dictionary:
	var viewport := get_tree().root
	var scene := get_tree().current_scene
	var camera := viewport.get_camera_3d()
	var blur_stats: Dictionary = _blur_effect.report() if _blur_effect != null else {}
	var effective := _effective_profile()
	return {"profile": _profile, "forward_plus": _forward_plus,
		"effective_profile": effective, "display_server": DisplayServer.get_name(),
		"rendering_method": RenderingServer.get_current_rendering_method(),
		"rendering_driver": _driver_name,
		# This is a viewport configuration target, not a measured render target.
		"target_3d_scale": LOW_SCALE if effective == LOW else (.85 if effective == BALANCED else (1.0 if effective == HIGH else _launch_scale)),
		"temporal_experiments_supported": supports_temporal_experiments(),
		"temporal_experiment_block_reason": temporal_experiment_block_reason(),
		"scene_file": scene.scene_file_path if scene != null else "",
		"camera": str(camera.get_path()) if camera != null else "",
		"stable_frames": _stable_frames,
		"tracked_rigs": _rigs.size(),
		"temporal_aa_requested": _taa_requested,
		"temporal_block_reason": _temporal_block_reason if _profile == HIGH else "profile_not_high",
		"motion_blur_block_reason": _motion_block_reason if _profile == HIGH else "profile_not_high",
		"scale": viewport.scaling_3d_scale, "scaling_mode": viewport.scaling_3d_mode,
		"screen_space_aa": viewport.screen_space_aa, "taa": viewport.use_taa,
		"advanced_lighting": _advanced_lighting_requested(),
		"low_content_budget": uses_low_budget(),
		"active_ssao_suppressed": uses_low_budget() and _low_environment != null and _low_environment.ssao_enabled,
		"motion_blur_requested": _blur_requested,
		"motion_blur_active": is_instance_valid(_blur_camera) and _blur_stack != null and _blur_camera.compositor == _blur_stack,
		"motion_blur_ready": blur_stats.get("ready", false),
		"motion_blur_frames_dispatched": blur_stats.get("frames_dispatched", 0),
		"motion_blur_error": _blur_failure if not _blur_failure.is_empty() else blur_stats.get("error", "")}
