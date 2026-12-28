extends Node3D

const AIR_MESHES := preload("res://scenes/environment/atmosphere_reset/air_meshes.gd")

const ChapterTitle := preload("res://scenes/ui/chapter_title.gd")

## Непрерывный проход от сугроба до притвора. Управление возвращается после титра.
enum Stage { IDLE, PLAYING, TITLE, DONE }

const StepMix := preload("res://scripts/player_step_mix.gd")
const STEP_SNOW := "res://assets/audio/foley_b/step_snow_01.ogg"
const CLOTH := "res://assets/audio/foley_b/cloth_layers.ogg"
const DOOR_CREAK := "res://assets/audio/foley_b/door_intro.ogg"
const LYING_POS := Vector3(0.42, 0.02, 33.35)
const STAND_POS := Vector3(0.0, 1.50, 31.2)
const SLIT_AJAR_DEG := 14.0
const INTERIOR_SPAWN := Vector3(0.0, 0.1, 10.7)

const TITLE_TEXT := "ДЕНЬ 0"
const SUBTITLE_TEXT := "31 декабря · вечер"
const NO_F := -99999.0

@export var camera_path: NodePath = ^"../Камера вступления"
@export var player_path: NodePath = ^"%Игрок"
@export var door_path: NodePath = ^"%Здание/Structure/Doors/MainDoor"
@export var door_glow_path: NodePath = ^"../Свет у двери"
@export var wind_audio_path: NodePath = ^"%Ветер"

var _stage: int = Stage.IDLE
var _camera: Camera3D
var _player: CharacterBody3D
var _player_cam: Camera3D
var _door: Node3D
var _glow: OmniLight3D
var _wind3d: Node3D
var _wind3d_base_db: float = -6.0

# Камера: базовая поза + аддитивная дрожь/дыхание/походка в _apply_camera().
var _cam_pos := LYING_POS
var _cam_pitch: float = 6.0
var _cam_yaw: float = -8.0
var _cam_roll: float = -14.0
var _cam_fov: float = 72.0
var _cam_tween: Tween

var _time: float = 0.0
var _shiver: float = 0.35
var _sway: float = 1.0

var _hands: Node3D
var _slit: MeshInstance3D
var _cold_edges: ColorRect
var _walk_time := 0.0
var _walking := false

var _breath_audio: AudioStreamPlayer
var _wind_low: AudioStreamPlayer
var _wind_high: AudioStreamPlayer
var _sfx_nodes: Array[AudioStreamPlayer] = []

var _snow: GPUParticles3D
var _ui_layer: CanvasLayer
var _fade_rect: ColorRect
var _title_box: ChapterTitle


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_camera = get_node_or_null(camera_path) as Camera3D
	_player = get_node_or_null(player_path) as CharacterBody3D
	if _player:
		_player_cam = _player.get_node_or_null("Camera3D") as Camera3D
	_door = get_node_or_null(door_path)
	_glow = get_node_or_null(door_glow_path) as OmniLight3D
	_wind3d = get_node_or_null(wind_audio_path)
	if _wind3d:
		_wind3d_base_db = float(_wind3d.get("volume_db"))
	_build_ui()
	_build_audio()
	_build_snow()
	call_deferred("_begin")


func _begin() -> void:
	if _stage != Stage.IDLE:
		return
	if not GameState.is_gate_open():
		_finish_instant()
		return
	_start_cold_start()
	# Place the intro camera behind the cover now, but don't play the scene
	# while the renderer is still constructing the first picture.
	var scene := get_tree().current_scene
	if not await SceneHandoff.wait_until_revealed(scene):
		# A still-live destination may need to recover from an aborted swap.
		if is_instance_valid(scene) and get_tree().current_scene == scene:
			_finish_instant()
		return
	_start_intro_audio()
	await _play_timeline()
	await _play_title()


# ---------------------------------------------------------------- запуск

func _start_cold_start() -> void:
	_stage = Stage.PLAYING
	_time = 0.0
	_shiver = 0.35
	_sway = 1.0
	if _player:
		_player.can_move = false
		_player.velocity = Vector3.ZERO
		_player.set_hud_suppressed(true)
		_player.set_look_enabled(false)
		_player.set_phase_thoughts_enabled(false)
	if _camera:
		_camera.current = true
	_cam_pos = LYING_POS
	_cam_pitch = 6.0
	_cam_yaw = -8.0
	_cam_roll = -14.0
	_cam_fov = 72.0
	_apply_camera()
	_fade_rect.color.a = 1.0
	if _snow:
		_snow.visible = true
		_snow.emitting = true
	if _glow:
		_glow.light_energy = 2.2
	if _door and _door.has_method("set_ajar"):
		_door.set_ajar(SLIT_AJAR_DEG, 0.0, true)


func _start_intro_audio() -> void:
	if _wind3d:
		_wind3d.set("volume_db", _wind3d_base_db + 3.0)
	_wind_low.volume_db = -40.0
	_wind_high.volume_db = -40.0
	_wind_low.play()
	_wind_high.play()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_wind_low, "volume_db", -14.0, 1.6)
	tw.tween_property(_wind_high, "volume_db", -23.0, 2.0)
	if _breath_audio and _breath_audio.has_method("start"):
		_breath_audio.start()
		_breath_audio.set_levels(0.55, 0.5, 62.0)
	set_process(true)


func _finish_instant() -> void:
	_stage = Stage.DONE
	if _camera:
		_camera.current = false
	if _snow:
		_snow.visible = false
		_snow.emitting = false
	if _glow:
		_glow.light_energy = 0.0
	if _fade_rect:
		_fade_rect.color.a = 0.0
	if _title_box:
		_title_box.visible = false
	if _player:
		_player.set_hud_suppressed(false)
		_player.set_look_enabled(true)
		_player.can_move = true
		_player.set_phase_thoughts_enabled(true)
	if _player_cam:
		_player_cam.current = true
	set_process(false)


func _play_timeline() -> void:
	# Просвет расположен за створками, сами створки ограничивают его ширину.
	_slit = MeshInstance3D.new()
	var strip := QuadMesh.new()
	strip.size = Vector2(.48, 4.6)
	var warmth := StandardMaterial3D.new()
	warmth.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warmth.albedo_color = Color(2.5, 1.35, .55)
	warmth.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	strip.material = warmth
	_slit.mesh = strip
	_slit.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_slit)
	_slit.global_position = _door.global_position + Vector3(0, 2.25, -.72)
	_cold_edges.show()
	_hands = preload("res://scenes/events/day_00/cold_start_hands.gd").new()
	_camera.add_child(_hands)
	await _wait_plain(1.2)
	_fade_to(0.0, 1.2)
	_tween_cam(1.6, Vector3(.34, .29, 33.2), -6, 51, -12, 75)
	await _wait_plain(1.7)
	_play_sfx(CLOTH, .72, -15)
	_tween_cam(2.0, Vector3(.16, .74, 32.9), -12, -46, 4, 72)
	await _wait_plain(2.2)
	_play_sfx(STEP_SNOW, .89, -15.0 + StepMix.SCRIPTED_TRIM_DB + StepMix.SNOW_TRIM_DB)
	_tween_cam(1.8, STAND_POS, 1, 0, 0, 70)
	await _wait_plain(1.8)
	_dip_wind()
	_tween_cam(1.4, STAND_POS, 18, 0, 0, 63)
	await _wait_plain(1.8)

	# Шаги привязаны к движению камеры, чтобы не накапливать задержку между кадрами.
	var threshold := _door.global_position + Vector3(0, 1.55, .72)
	_walking = true
	_tween_cam(8.4, threshold, -9, 0, 0, 71, Tween.TRANS_LINEAR)
	await _cam_tween.finished
	_walking = false
	_hands.show_push()
	_tween_cam(.65, threshold + Vector3(0, -.07, -.11), -14, 0, -2, 72)
	await _wait_plain(.48)
	_push_door()
	var thaw := create_tween().set_parallel()
	thaw.tween_property(warmth, "albedo_color:a", 0.0, .32)
	thaw.tween_property(_cold_edges, "modulate:a", 0.0, 1.15)
	await _wait_plain(.56)
	_hands.hide_push(.45)
	_tween_cam(1.5, INTERIOR_SPAWN + Vector3.UP * 1.5, 0, 0, 0, 70)
	await _wait_plain(.91)
	_cut_sound()
	_fade_to(1.0, .6)
	await _wait_plain(.65)
	_hands.queue_free()
	_slit.queue_free()


func _play_title() -> void:
	_stage = Stage.TITLE
	if _breath_audio and _breath_audio.has_method("silence"):
		_breath_audio.silence()
	_fade_rect.color.a = 1.0

	# пока экран чёрный — переносим героя в притвор и переключаем мир на вечер
	_prepare_interior()

	await _title_box.play(TITLE_TEXT, SUBTITLE_TEXT)

	# интерьер: фейд из темноты, возврат управления и HUD
	_stage = Stage.DONE
	var tw_fade := create_tween()
	tw_fade.tween_property(_fade_rect, "color:a", 0.0, 1.1).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _wait_plain(0.55)
	if _player:
		_player.set_hud_suppressed(false)
		_player.set_look_enabled(true)
		_player.can_move = true
		_player.set_phase_thoughts_enabled(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	set_process(false)


func _prepare_interior() -> void:
	if _glow:
		_glow.light_energy = 0.0
	if _snow:
		_snow.visible = false
		_snow.emitting = false
	if _door and _door.has_method("set_open_immediate"):
		_door.set_open_immediate(false)
	if _wind3d:
		_wind3d.set("volume_db", -80.0)
	if _player:
		_player.velocity = Vector3.ZERO
		_player.global_position = INTERIOR_SPAWN
		_player.rotation.y = 0.0
		var head := _player.get_node_or_null("Head") as Node3D
		if head:
			head.rotation.x = 0.0
		_player.reset_physics_interpolation()
		var tracker := _player.get_node_or_null("Head/PlayerPhantomCamera")
		if tracker and tracker.has_method("teleport_position"):
			tracker.teleport_position()
	GameState.phase = GameState.Phase.EVENING
	GameState.mark_entered_church()
	if _player_cam:
		_player_cam.current = true
	if _camera:
		_camera.current = false


# ---------------------------------------------------------------- камера

func _tween_cam(duration: float, pos: Variant, pitch: float, yaw: float, roll: float, fov: float, trans: int = Tween.TRANS_SINE, ease_type: int = Tween.EASE_IN_OUT) -> void:
	_kill_cam_tween()
	_cam_tween = create_tween().set_parallel(true)
	if pos != null:
		_cam_tween.tween_property(self, "_cam_pos", pos, duration).set_trans(trans).set_ease(ease_type)
	if pitch != NO_F:
		_cam_tween.tween_property(self, "_cam_pitch", pitch, duration).set_trans(trans).set_ease(ease_type)
	if yaw != NO_F:
		_cam_tween.tween_property(self, "_cam_yaw", yaw, duration).set_trans(trans).set_ease(ease_type)
	if roll != NO_F:
		_cam_tween.tween_property(self, "_cam_roll", roll, duration).set_trans(trans).set_ease(ease_type)
	if fov != NO_F:
		_cam_tween.tween_property(self, "_cam_fov", fov, duration).set_trans(trans).set_ease(ease_type)


func _kill_cam_tween() -> void:
	if _cam_tween and _cam_tween.is_valid():
		_cam_tween.kill()
	_cam_tween = null


func _apply_camera() -> void:
	if _camera == null:
		return
	var breath_pitch := sin(_time * 1.15) * 0.25 * _sway
	var breath_y := sin(_time * 1.15) * 0.006 * _sway
	var sh_pitch := (sin(_time * 37.0) * 0.6 + sin(_time * 53.0) * 0.4) * _shiver * 0.22
	var sh_roll := (sin(_time * 41.0) * 0.5 + sin(_time * 29.0) * 0.5) * _shiver * 0.35
	var sh_x := sin(_time * 33.0) * _shiver * 0.0015
	if _walking:
		var stride := PI * _walk_time / .42
		sh_x += .035 * sin(stride)
		breath_y += .026 * sin(2 * stride)
		sh_roll += .55 * sin(stride)
	_camera.position = _cam_pos + Vector3(sh_x, breath_y, 0.0)
	_camera.rotation = Vector3(
		deg_to_rad(_cam_pitch + breath_pitch + sh_pitch),
		deg_to_rad(_cam_yaw),
		deg_to_rad(_cam_roll + sh_roll)
	)
	_camera.fov = _cam_fov


# ---------------------------------------------------------------- ввод/скип и время

func _process(delta: float) -> void:
	if _stage == Stage.IDLE or _stage == Stage.DONE:
		return
	_time += delta
	if _stage == Stage.PLAYING:
		if _walking:
			var step := floori(_walk_time / .42)
			_walk_time += delta
			if floori(_walk_time / .42) != step:
				_play_sfx("res://assets/audio/foley_b/step_snow_0%d.ogg" % (1 + step % 4), randf_range(.86, .98), -18.0 + StepMix.SCRIPTED_TRIM_DB + StepMix.SNOW_TRIM_DB)
		_apply_camera()


func _wait_plain(dur: float) -> void:
	await get_tree().create_timer(dur, false).timeout


# ---------------------------------------------------------------- звук

func _play_sfx(path: String, pitch: float, db: float) -> void:
	if not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = db
	add_child(p)
	_sfx_nodes.append(p)
	p.play()
	p.finished.connect(func():
		_sfx_nodes.erase(p)
		p.queue_free()
	)


func _dip_wind() -> void:
	# ветер стихает на секунду на силуэте храма
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_wind_low, "volume_db", -25.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_wind_high, "volume_db", -30.0, 0.45).set_trans(Tween.TRANS_SINE)
	tw.chain().tween_interval(0.8)
	tw.chain().tween_property(_wind_low, "volume_db", -14.0, 0.6).set_trans(Tween.TRANS_SINE)
	tw.chain().tween_property(_wind_high, "volume_db", -23.0, 0.6).set_trans(Tween.TRANS_SINE)


func _push_door() -> void:
	GameState.phase = GameState.Phase.EVENING
	GameState.mark_entered_church()
	_play_sfx(DOOR_CREAK, 0.68, -1.0)
	if _door and _door.has_method("set_ajar"):
		# Из приоткрытого положения створки распахиваются полностью.
		_door.set_ajar(90.0, 1.3, true)
	if _glow:
		var tw := create_tween()
		tw.tween_property(_glow, "light_energy", 1.5, 1.1)
	_shiver = 0.35


## Полная тишина на 0.5 с: обрываем ветер, дыхание и все разовые звуки.
func _cut_sound() -> void:
	_wind_low.stop()
	_wind_high.stop()
	if _wind3d:
		_wind3d.set("volume_db", -80.0)
	if _breath_audio and _breath_audio.has_method("silence"):
		_breath_audio.silence()
	for p in _sfx_nodes:
		if is_instance_valid(p):
			p.stop()
	if _door:
		for c in _door.get_children():
			if c is AudioStreamPlayer3D:
				c.stop()


func _build_ui() -> void:
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "ColdStartUI"
	_ui_layer.layer = 20
	add_child(_ui_layer)

	_cold_edges = ColorRect.new()
	_cold_edges.set_anchors_preset(Control.PRESET_FULL_RECT)
	_cold_edges.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frost := ShaderMaterial.new()
	frost.shader = preload("res://assets/shaders/cold_edges.gdshader")
	_cold_edges.material = frost
	_cold_edges.hide()
	_ui_layer.add_child(_cold_edges)

	_fade_rect = ColorRect.new()
	_fade_rect.name = "BlackFade"
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fade_rect.color = Color(0, 0, 0, 1)
	_ui_layer.add_child(_fade_rect)

	_title_box = ChapterTitle.new()
	_title_box.name = "TitleCard"
	_ui_layer.add_child(_title_box)


func _fade_to(target_alpha: float, duration: float) -> void:
	var tw := create_tween()
	tw.tween_property(_fade_rect, "color:a", target_alpha, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


# ---------------------------------------------------------------- звук/снег (процедурные узлы)

func _build_audio() -> void:
	_wind_low = AudioStreamPlayer.new()
	_wind_low.name = "CutsceneWindLow"
	_wind_low.stream = preload("res://assets/audio/foley_b/wind_forest.ogg")
	_wind_low.volume_db = -40.0
	_wind_low.pitch_scale = 0.8
	add_child(_wind_low)

	_wind_high = AudioStreamPlayer.new()
	_wind_high.name = "CutsceneWindHigh"
	_wind_high.stream = preload("res://assets/audio/foley_b/wind_gust.ogg")
	_wind_high.volume_db = -40.0
	_wind_high.pitch_scale = 1.32
	add_child(_wind_high)


	_breath_audio = preload("res://scenes/events/day_00/cold_start_breath_audio.gd").new()
	_breath_audio.name = "ColdStartBreath"
	add_child(_breath_audio)

func _build_snow() -> void:
	_snow = GPUParticles3D.new()
	_snow.name = "ColdStartSnow"
	_snow.position = Vector3(0.0, 6.5, 31.0)
	_snow.amount = 420
	_snow.lifetime = 3.4
	_snow.preprocess = 2.0
	_snow.fixed_fps = 0
	_snow.visibility_aabb = AABB(Vector3(-11.0, -8.0, -9.0), Vector3(22.0, 13.0, 18.0))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(10.0, 0.6, 8.0)
	pm.direction = Vector3(0.45, -1.0, 0.18)
	pm.spread = 12.0
	pm.initial_velocity_min = 2.4
	pm.initial_velocity_max = 4.2
	pm.gravity = Vector3(0.6, -1.6, 0.2)
	pm.scale_min = 0.6
	pm.scale_max = 1.5
	_snow.process_material = pm
	var ramp := GradientTexture1D.new()
	ramp.gradient = AIR_MESHES.life_ramp(PackedFloat32Array([0., .12, .82, 1.]), PackedFloat32Array([0.,1.,.9,0.]))
	pm.color_ramp = ramp
	_snow.draw_pass_1 = AIR_MESHES.snow(.019, .033, 0, Vector2(.52, 25.0), true)
	_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_snow.emitting = false
	_snow.visible = false
	add_child(_snow)


## Мягкая круглая точка (радиальный градиент) для снежинок и пара.
static func make_soft_dot_texture(size: int = 32) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := Vector2(size * 0.5 - 0.5, size * 0.5 - 0.5)
	var r := float(size) * 0.5
	for y in range(size):
		for x in range(size):
			var d := Vector2(float(x), float(y)).distance_to(c) / r
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			img.set_pixel(x, y, Color(1.0, 1.0, 1.0, a))
	return ImageTexture.create_from_image(img)
