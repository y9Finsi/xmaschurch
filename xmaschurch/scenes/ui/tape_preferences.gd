extends Node
## UI preferences never enter GameState or any campaign save.
const FILE := "user://xmaschurch-ui.cfg"
const TEXT_SPEED_DEFAULT := 1.0
const TEXT_SPEED_MIN := .50
const TEXT_SPEED_MAX := 1.50
# Inherit the exact launch/profile settings until the player opts in.
const VIDEO_ORIGINAL := 0
const WINDOWED := 1
const FULLSCREEN := 2
const VSYNC_ON := 1
const VSYNC_OFF := 2
const FRAME_CAPS := [VIDEO_ORIGINAL, 30, 60, 90, 120, 144, 165, 240]
const FOG_LEVELS := [100, 125, 150, 175, 200]
const PSX_CAMERA_DEFAULT := true
const LOAD_BALANCED := 0
const LOAD_PARALLEL := 1
const LOAD_DEFAULT := LOAD_PARALLEL
const TREE_STREAMING_DEFAULT := true
const TREE_STREAMING_LABELS := ["Выключены", "Включены"]
const TREE_STREAMING_HINT := "Только кора: у близких деревьев полное разрешение. Без поддержки рендерером текстуры остаются в полном разрешении."
const LOAD_MODE_LABELS := ["Сбалансированная", "Параллельная"]
const LOAD_MODE_HINT := "Параллельная заранее готовит отдельные части уровня, когда это возможно. Сбалансированная загружает их по очереди. Действует на новые загрузки."
const GraphicsPresentation := preload("res://scenes/ui/graphics_presentation.gd")
const RenderQuality := preload("res://scripts/render_quality.gd")
const RENDER_PROFILE_ORIGINAL := RenderQuality.ORIGINAL
const RENDER_PROFILE_LOW := RenderQuality.LOW
const RENDER_PROFILE_BALANCED := RenderQuality.BALANCED
const RENDER_PROFILE_HIGH := RenderQuality.HIGH
const RENDER_PROFILE_LABELS := RenderQuality.LABELS
const RENDER_PROFILE_HINT := RenderQuality.HINT
const RENDER_PROFILE_UNAVAILABLE := "Недоступно"
const RENDER_PROFILE_UNAVAILABLE_HINT := "Профили качества 3D недоступны на этом рендерере. Сохранённый профиль не меняется."
const TEMPORAL_AA_LABELS := ["Выключено", "Включено (эксп.)"]
const TEMPORAL_AA_HINT := "Только высокий профиль. Впервые может надолго остановить игру на компиляции шейдеров. В рисованных сценах заменяется SMAA. По умолчанию выключено."
const MOTION_BLUR_LABELS := ["Выключено", "Включено (эксп.)"]
const MOTION_BLUR_HINT := "Экспериментальное мягкое размытие в движении: только высокий профиль и свободное движение в обычном мире. В кат-сценах и рядом с рисованными персонажами выключается."
var render_profile := RENDER_PROFILE_ORIGINAL
var temporal_aa := false
var motion_blur_3d := false
var _render_quality: Node
var shadow_mode := 0
var fog_percent := 100
var character_material_mode := 0
var psx_camera_enabled := PSX_CAMERA_DEFAULT
var scene_loading_mode := LOAD_DEFAULT
var tree_texture_streaming := TREE_STREAMING_DEFAULT
var _graphics_presentation: Node
var screen_mode := VIDEO_ORIGINAL
var vsync_mode := VIDEO_ORIGINAL
var frame_cap := VIDEO_ORIGINAL
var _launch_window_mode := Window.MODE_WINDOWED
var _launch_vsync := DisplayServer.VSYNC_ENABLED
var _launch_fps := 0
var _applied_screen := VIDEO_ORIGINAL
var _applied_vsync := VIDEO_ORIGINAL
var _applied_cap := VIDEO_ORIGINAL
var sound := 1.0
var look := 1.0
var text_scale := 1.0
var text_speed := TEXT_SPEED_DEFAULT
var aim := true
var storage_path := FILE
signal changed


func _ready() -> void:
	_launch_fps = Engine.max_fps
	if DisplayServer.get_name() != "headless":
		_launch_window_mode = get_window().mode
		_launch_vsync = DisplayServer.window_get_vsync_mode()
	load_preferences()


func load_preferences() -> void:
	var config := ConfigFile.new()
	if config.load(storage_path) == OK:
		sound = clampf(config.get_value("audio", "master", sound), 0.0, 1.0)
		look = clampf(config.get_value("input", "mouse", look), .5, 1.75)
		text_scale = clampf(config.get_value("display", "text", text_scale), .85, 1.3)
		text_speed = clampf(config.get_value("display", "text_speed", TEXT_SPEED_DEFAULT), TEXT_SPEED_MIN, TEXT_SPEED_MAX)
		aim = bool(config.get_value("display", "aim", aim))
		_apply_audio()
	screen_mode = _read_choice(config, "screen_mode", [VIDEO_ORIGINAL, WINDOWED, FULLSCREEN])
	vsync_mode = _read_choice(config, "vsync", [VIDEO_ORIGINAL, VSYNC_ON, VSYNC_OFF])
	frame_cap = _read_choice(config, "frame_cap", FRAME_CAPS)
	render_profile = _read_choice(config, "render_profile", RenderQuality.PROFILES, RENDER_PROFILE_ORIGINAL)
	var taa: Variant = config.get_value("graphics", "temporal_aa", false)
	temporal_aa = bool(taa) if taa is bool else false
	var blur: Variant = config.get_value("graphics", "motion_blur_3d", false)
	motion_blur_3d = bool(blur) if blur is bool else false
	shadow_mode = _read_choice(config, "shadows", [0, 1])
	fog_percent = _read_choice(config, "fog_percent", FOG_LEVELS, 100)
	character_material_mode = _read_choice(config, "character_material", [0, 1])
	var psx: Variant = config.get_value("graphics", "psx_camera", PSX_CAMERA_DEFAULT)
	psx_camera_enabled = bool(psx) if psx is bool else PSX_CAMERA_DEFAULT
	var loading_mode: Variant = config.get_value("performance", "scene_loading", LOAD_DEFAULT)
	scene_loading_mode = int(loading_mode) if loading_mode is int and loading_mode in [LOAD_BALANCED, LOAD_PARALLEL] else LOAD_DEFAULT
	var tree_streaming: Variant = config.get_value("performance", "tree_texture_streaming", TREE_STREAMING_DEFAULT)
	tree_texture_streaming = bool(tree_streaming) if tree_streaming is bool else TREE_STREAMING_DEFAULT
	_apply_video()
	_apply_graphics_quality()
	_apply_tree_texture_streaming()


func save() -> void:
	_apply_audio()
	changed.emit()
	var config := ConfigFile.new()
	config.set_value("audio", "master", sound)
	config.set_value("input", "mouse", look)
	config.set_value("display", "text", text_scale)
	config.set_value("display", "text_speed", text_speed)
	config.set_value("display", "aim", aim)
	config.set_value("graphics", "screen_mode", screen_mode)
	config.set_value("graphics", "vsync", vsync_mode)
	config.set_value("graphics", "frame_cap", frame_cap)
	config.set_value("graphics", "render_profile", render_profile)
	config.set_value("graphics", "temporal_aa", temporal_aa)
	config.set_value("graphics", "motion_blur_3d", motion_blur_3d)
	config.set_value("graphics", "shadows", shadow_mode)
	config.set_value("graphics", "fog_percent", fog_percent)
	config.set_value("graphics", "character_material", character_material_mode)
	config.set_value("graphics", "psx_camera", psx_camera_enabled)
	config.set_value("performance", "scene_loading", scene_loading_mode)
	config.set_value("performance", "tree_texture_streaming", tree_texture_streaming)
	if config.save(storage_path) != OK:
		push_warning("UI preferences could not be saved")


func _read_choice(config: ConfigFile, key: String, choices: Array, fallback := VIDEO_ORIGINAL) -> int:
	var value: Variant = config.get_value("graphics", key, fallback)
	return int(value) if value is int and value in choices else fallback


func set_graphics(mode: int, sync_mode: int, fps_limit: int) -> void:
	screen_mode = mode if mode in [VIDEO_ORIGINAL, WINDOWED, FULLSCREEN] else VIDEO_ORIGINAL
	vsync_mode = sync_mode if sync_mode in [VIDEO_ORIGINAL, VSYNC_ON, VSYNC_OFF] else VIDEO_ORIGINAL
	frame_cap = fps_limit if fps_limit in FRAME_CAPS else VIDEO_ORIGINAL
	_apply_video()
	save()


func set_graphics_quality(key: StringName, value: int) -> void:
	match key:
		&"render_profile":
			set_render_profile(value)
			return
		&"temporal_aa":
			set_temporal_aa(value == 1)
			return
		&"motion_blur_3d":
			set_motion_blur_3d(value == 1)
			return
		&"shadow_mode": shadow_mode = 1 if value == 1 else 0
		&"fog_percent": fog_percent = value if value in FOG_LEVELS else 100
		&"character_material_mode": character_material_mode = 1 if value == 1 else 0
		_: return
	_apply_graphics_quality()
	save()


# QA may pass persist=false to compare profiles without replacing player prefs.
func set_render_profile(profile: int, persist := true) -> void:
	render_profile = profile if profile in RenderQuality.PROFILES else RENDER_PROFILE_ORIGINAL
	_apply_graphics_quality()
	if persist:
		save()
	else:
		changed.emit()


func set_temporal_aa(enabled: bool, persist := true) -> void:
	temporal_aa = enabled
	_apply_graphics_quality()
	if persist:
		save()
	else:
		changed.emit()


func set_motion_blur_3d(enabled: bool, persist := true) -> void:
	motion_blur_3d = enabled
	_apply_graphics_quality()
	if persist:
		save()
	else:
		changed.emit()


func supports_render_profiles() -> bool:
	return is_instance_valid(_render_quality) and _render_quality.supports_render_profiles()


func render_profile_choices() -> Array:
	return _render_quality.profile_choices() if is_instance_valid(_render_quality) else []


func render_profile_labels() -> Array:
	var labels: Array = []
	for profile: int in render_profile_choices():
		labels.append(RENDER_PROFILE_LABELS[profile])
	return labels


func uses_low_render_budget() -> bool:
	return is_instance_valid(_render_quality) and _render_quality.uses_low_budget()


func supports_temporal_experiments() -> bool:
	return is_instance_valid(_render_quality) and _render_quality.supports_temporal_experiments()


func temporal_experiment_unavailable_hint() -> String:
	return _render_quality.temporal_experiment_unavailable_hint() if is_instance_valid(_render_quality) else "Недоступно: рендерер ещё не готов."


func get_render_quality_status() -> Dictionary:
	return _render_quality.status() if is_instance_valid(_render_quality) else {}


func set_psx_camera(enabled: bool) -> void:
	psx_camera_enabled = enabled
	save()


func set_scene_loading_mode(mode: int) -> void:
	scene_loading_mode = LOAD_PARALLEL if mode == LOAD_PARALLEL else LOAD_BALANCED
	save()


func use_parallel_scene_loading() -> bool:
	return scene_loading_mode == LOAD_PARALLEL


func set_tree_texture_streaming(enabled: bool) -> void:
	tree_texture_streaming = enabled
	_apply_tree_texture_streaming()
	save()


func _apply_tree_texture_streaming() -> void:
	if not Engine.has_singleton("TextureStreaming"):
		return
	var streaming := Engine.get_singleton("TextureStreaming")
	# Mip 0 remains available and is used up close. Turning the option
	# off constrains the streamer to that full-resolution mip everywhere.
	streaming.set("min_lod_override", 0)
	streaming.set("max_lod_override", 1 if tree_texture_streaming else 0)


func reset_graphics() -> void:
	scene_loading_mode = LOAD_DEFAULT
	tree_texture_streaming = TREE_STREAMING_DEFAULT
	_apply_tree_texture_streaming()
	render_profile = RENDER_PROFILE_ORIGINAL
	temporal_aa = false
	motion_blur_3d = false
	shadow_mode = 0
	fog_percent = 100
	character_material_mode = 0
	psx_camera_enabled = PSX_CAMERA_DEFAULT
	_apply_graphics_quality()
	set_graphics(VIDEO_ORIGINAL, VIDEO_ORIGINAL, VIDEO_ORIGINAL)


func _apply_graphics_quality() -> void:
	if _render_quality == null:
		_render_quality = RenderQuality.new()
		_render_quality.name = "RenderQuality"
		add_child(_render_quality)
	_render_quality.configure(render_profile)
	_render_quality.set_taa_requested(temporal_aa)
	_render_quality.set_motion_blur_requested(motion_blur_3d)
	if _graphics_presentation == null:
		if shadow_mode == 0 and fog_percent == 100 and character_material_mode == 0:
			return
		_graphics_presentation = GraphicsPresentation.new()
		_graphics_presentation.name = "GraphicsPresentation"
		add_child(_graphics_presentation)
	_graphics_presentation.configure(shadow_mode == 0, fog_percent / 100.0, character_material_mode == 1)


func _apply_video() -> void:
	if frame_cap != _applied_cap:
		Engine.max_fps = _launch_fps if frame_cap == VIDEO_ORIGINAL else frame_cap
		_applied_cap = frame_cap
	if DisplayServer.get_name() == "headless":
		return
	var mode_changed := screen_mode != _applied_screen
	if mode_changed:
		var requested_mode := _launch_window_mode
		match screen_mode:
			WINDOWED: requested_mode = Window.MODE_WINDOWED
			FULLSCREEN: requested_mode = Window.MODE_FULLSCREEN
		get_window().mode = requested_mode
		_applied_screen = screen_mode
	if vsync_mode != _applied_vsync or (mode_changed and vsync_mode != VIDEO_ORIGINAL):
		var requested_sync := _launch_vsync
		match vsync_mode:
			VSYNC_ON: requested_sync = DisplayServer.VSYNC_ENABLED
			VSYNC_OFF: requested_sync = DisplayServer.VSYNC_DISABLED
		DisplayServer.window_set_vsync_mode(requested_sync)
		_applied_vsync = vsync_mode


func _apply_audio() -> void:
	var master := AudioServer.get_bus_index("Master")
	if master >= 0:
		AudioServer.set_bus_mute(master, sound < 0.005)
		AudioServer.set_bus_volume_db(master, linear_to_db(maxf(sound, .005)))
