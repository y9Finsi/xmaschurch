extends Node3D

const UI := preload("res://scenes/ui/tape_ui.gd")

## Контроллер Ночи 3 (4 фазы в стиле Chilla's Art):
## 1. Зажечь 4 свечи в храме (0.8 сек каждая) -> ложное спокойствие.
## 2. Хлопок в дверь + появление креста на алтаре.
## 3. Выход во двор -> волны теней 1 -> 2 -> 1 (молитва замедляет, крест разгорается, VHS от дистанции).
## 4. Мгновенная тишина -> возврат к алтарю -> финальная исповедь Демоницы №3.

enum Stage { INACTIVE, LIGHT_CANDLES, TAKE_CROSS, WAIT_YARD, EXORCISM, FINAL_CONFESSION }

@export var debug_start_night3: bool = false

const MAX_HP: int = 5

var _stage: Stage = Stage.INACTIVE
var _lit_count: int = 0
var _candles: Array[Node] = []
var _shadows: Array[Node] = []
var _wave_index: int = 0
var _wave_remaining: int = 0
var _hp: int = MAX_HP
var _player: Node = null
var _orig_speed: float = 3.5
var _cross_light: OmniLight3D = null
var _vhs_mat: ShaderMaterial = null
var _threat_rect: ColorRect
var _wind_audio: AudioStreamPlayer3D = null
var _fx_layer: CanvasLayer = null
var _damage_rect: ColorRect = null
var _hp_label: Label = null
var _in_arena := false
var _arena_bounds: Rect2
var _next_wave := 0.0
var _hand_cross: Node3D

@onready var cross_pickup: Node = $CrossPickup
@onready var demon_final: Node = $DemonFinalInteract


func _ready() -> void:
	var size: Vector3 = $FrontYard/Bounds.shape.size
	var center: Vector3 = $FrontYard.global_position
	# Keep the shadow collision fully inside the combat area.
	var inset := Vector2(size.x, size.z) * 0.5 - Vector2(0.58, 0.58)
	_arena_bounds = Rect2(Vector2(center.x, center.z) - inset, inset * 2.0)
	_hand_cross = $HandCross
	for c in $Candles.get_children():
		_candles.append(c)
		c.lit.connect(_on_candle_lit)
		c.set_active(false)

	for s in $Shadows.get_children():
		_shadows.append(s)
		s.visible = false
		s.banished.connect(_on_shadow_banished)
		s.reached_player.connect(_on_shadow_hit)

	cross_pickup.set_available(false)
	cross_pickup.taken.connect(_on_cross_taken)
	demon_final.set_available(false)

	GameState.state_changed.connect(_check_start)
	call_deferred("_check_start")


func _check_start() -> void:
	if _stage != Stage.INACTIVE or (GameState.day == 3 and GameState.day3_routine.get("route","old") == "gates"):
		return
	if debug_start_night3 or (GameState.day == 3 and GameState.phase == GameState.Phase.NIGHT):
		_start_night3()


func _start_night3() -> void:
	_stage = Stage.LIGHT_CANDLES
	_lit_count = 0
	demon_final.prepare_pose_textures.call_deferred()
	if debug_start_night3:
		GameState.day = 3
		GameState.phase = GameState.Phase.NIGHT
		GameState.state_changed.emit()

	_player = get_tree().get_first_node_in_group("player")
	if _player and "speed" in _player:
		_orig_speed = _player.speed
	_wind_audio = get_tree().current_scene.find_child("Ветер", true, false)
	var vhs_rect := get_tree().get_first_node_in_group("game_world_post") as ColorRect
	if vhs_rect == null and _player:
		vhs_rect = _player.get_node_or_null("WorldOptics/ColorRect") as ColorRect
	if vhs_rect and vhs_rect.material is ShaderMaterial:
		_threat_rect = vhs_rect
		_vhs_mat = vhs_rect.material.duplicate()
		vhs_rect.material = _vhs_mat
		_reset_screen_effect()

	# Затемнением управляют DayFlow и WorldEnvironment.
	_build_fx_ui()
	for c in _candles:
		c.set_active(true)
	_say("В храме погасли свечи... надо зажечь их.", 3.6)


func _build_fx_ui() -> void:
	if _fx_layer:
		return
	_fx_layer = CanvasLayer.new()
	_fx_layer.layer = 12
	add_child(_fx_layer)

	_damage_rect = ColorRect.new()
	_damage_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_damage_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_damage_rect.color = Color(0, 0, 0, 0.0)
	_fx_layer.add_child(_damage_rect)

	_hp_label = Label.new()
	_hp_label.position = Vector2(20, 128)
	_hp_label.visible = false
	UI.type(_hp_label, 17, UI.DIM)
	_fx_layer.add_child(_hp_label)


func _update_hp_ui() -> void:
	if not _hp_label:
		return
	_hp_label.visible = _stage == Stage.EXORCISM and _in_arena
	_hp_label.text = "Стойкость: %d / %d" % [_hp, MAX_HP]
	if _damage_rect:
		var base_alpha := clampf(float(MAX_HP - _hp) * 0.075, 0.0, 0.34) if _hp_label.visible else 0.0
		var tw := create_tween()
		tw.tween_property(_damage_rect, "color:a", base_alpha, 0.45)


func _on_candle_lit(candle: Node) -> void:
	_lit_count += 1
	_play_spatial(preload("res://assets/audio/story_a/candle_match.wav"), candle as Node3D, -12.0, 2.0, 12.0, "CandleMatch", 1.0 + float(_lit_count % 3 - 1) * .04)
	if _lit_count >= _candles.size():
		_stage = Stage.TAKE_CROSS
		_play_altar_door_hit()
		cross_pickup.set_available(true)
		_say("Чёрт! Что-то ударило в дверь... надо взять крест с алтаря.", 4.2)


func _on_cross_taken(player: Node) -> void:
	if player:
		_player = player
	_stage = Stage.WAIT_YARD
	_attach_cross_light()
	$ApproachLights.show()
	_say("У ворот что-то движется. Выйду на площадку перед храмом.", 3.8)


func _attach_cross_light() -> void:
	if not _player:
		return
	var hand: Node3D = _player.find_child("HandSlot", true, false)
	if not hand:
		return
	_hand_cross.reparent(hand, false)
	_hand_cross.position = Vector3(-0.015, 0.015, -0.12)
	_hand_cross.show()
	_cross_light = OmniLight3D.new()
	_cross_light.light_color = Color(1.0, 0.85, 0.55)
	_cross_light.light_energy = 0.8
	_cross_light.omni_range = 6.5
	hand.add_child(_cross_light)


func _physics_process(delta: float) -> void:
	if (_stage != Stage.WAIT_YARD and _stage != Stage.EXORCISM) or not _player:
		return
	var inside: bool = $FrontYard.overlaps_body(_player)
	if _stage == Stage.WAIT_YARD:
		if inside:
			_stage = Stage.EXORCISM
			_spawn_wave(0)
		else:
			return

	if _in_arena != inside:
		_in_arena = inside
		for shadow in _shadows:
			shadow.set_engaged(inside)
		_update_hp_ui()
		if not inside:
			_player.speed = _orig_speed
			_cross_light.light_energy = 0.85
			_reset_screen_effect()
			_say("За порогом они не идут. Передохну и вернусь к воротам.", 2.8)
	if not inside:
		return
	if _next_wave > 0.0:
		_next_wave -= delta
		if _next_wave <= 0.0:
			_spawn_wave(_wave_index)

	# Дилемма «риск / награда»: пока держишь E — игрок почти останавливается, а крест разгорается
	var hold_bar: ProgressBar = _player.find_child("HoldProgressBar", true, false)
	var praying := hold_bar != null and hold_bar.visible and Input.is_action_pressed("interact")
	if "speed" in _player:
		_player.speed = 0.85 if praying else _orig_speed
	if _cross_light:
		var prog := hold_bar.value if praying else 0.0
		_cross_light.light_energy = 0.85 + prog * 3.6

	# Диегетическая обратная связь: VHS-помехи от дистанции до ближайшей тени
	var min_dist := 999.0
	for s in _shadows:
		if s.active:
			min_dist = minf(min_dist, s.global_position.distance_to(_player.global_position))
	if _vhs_mat:
		var danger := clampf(1.0 - (min_dist - 1.5) / 10.0, 0.0, 1.0)
		_vhs_mat.set_shader_parameter("threat_amount", danger)
		_threat_rect.visible = danger > 0.06


func _spawn_wave(wave: int) -> void:
	if not _player:
		return
	var definitions := [
		[[0], 0.72, "Наведи взгляд на тень и удерживай E: молитва."],
		[[1, 2], 0.85, "Они идут с обеих сторон!"],
		[[3], 1.15, "Последняя... держись!"],
	]
	var config: Array = definitions[wave]
	var points := $WaveSpawns.get_children()
	_wave_remaining = config[0].size()
	for index in config[0]:
		var shadow = _shadows[index]
		shadow.global_position = points[index].global_position
		shadow.spawn(_player, config[1], _arena_bounds)
		shadow.set_engaged(_in_arena)
	_say(config[2], 3.0)

func _on_shadow_banished(_shadow: Node) -> void:
	_play_spatial(preload("res://assets/audio/story_a/exorcism_release.wav"), _shadow as Node3D, -8.0, 5.0, 25.0, "ShadowRelease")
	_wave_remaining -= 1
	if _wave_remaining > 0:
		return
	_wave_index += 1
	if _wave_index < 3:
		_next_wave = 1.2
	else:
		_enter_final_silence()


func _on_shadow_hit(_shadow: Node) -> void:
	if not _in_arena or _hp == 0:
		return
	_hp = maxi(_hp - 1, 0)
	_play_local(preload("res://assets/audio/story_a/exorcism_hit.wav"), -7.0, "ShadowHit")
	if _damage_rect:
		_damage_rect.color.a = 0.68
	_update_hp_ui()
	if _hp <= 0:
		for shadow in _shadows:
			shadow.set_engaged(false)
		GameState.trigger_ending("bad")
		return
	_say("Отойди! (%d / %d)" % [_hp, MAX_HP], 2.0)


func _enter_final_silence() -> void:
	_stage = Stage.FINAL_CONFESSION
	_update_hp_ui()
	if _damage_rect:
		var tw := create_tween()
		tw.tween_property(_damage_rect, "color:a", 0.0, 0.9)
	if _player and "speed" in _player:
		_player.speed = _orig_speed
	if _cross_light:
		_cross_light.light_energy = 0.6
	_reset_screen_effect()
	$ApproachLights.hide()
	# Точка выдоха: мгновенная тишина перед финальной исповедью
	if _wind_audio:
		_wind_audio.stop()
	demon_final.set_available(true)
	_say("Тихо... ветер стих. Вернусь к алтарю.", 3.8)


func _reset_screen_effect() -> void:
	if _vhs_mat:
		_vhs_mat.set_shader_parameter("threat_amount", 0.0)
		_threat_rect.hide()


func _say(text: String, duration: float) -> void:
	if _player and _player.has_method("show_temp_hint"):
		_player.show_temp_hint(text, duration)


func _play_altar_door_hit() -> void:
	var scene := get_tree().current_scene
	var door := scene.find_child("MainDoor", true, false) as Node3D if scene else null
	_play_spatial(preload("res://assets/audio/story_a/altar_door_heavy.wav"), door, -4.0, 11.0, 40.0, "AltarDoorHit")


func _play_spatial(stream: AudioStream, source: Node3D, db: float, size: float, distance: float, cue_name: String, pitch := 1.0) -> void:
	if not is_instance_valid(source):
		_play_local(stream, db, cue_name)
		return
	var p := AudioStreamPlayer3D.new()
	p.name = cue_name
	p.stream = stream
	p.volume_db = db
	p.unit_size = size
	p.max_distance = distance
	p.pitch_scale = pitch
	add_child(p)
	p.global_position = source.global_position + Vector3.UP * 0.95
	p.finished.connect(p.queue_free)
	p.play()


func _play_local(stream: AudioStream, db: float, cue_name: String) -> void:
	var p := AudioStreamPlayer.new()
	p.name = cue_name
	p.stream = stream
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
