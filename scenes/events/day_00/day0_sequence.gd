extends Node3D

const AIR_MESHES := preload("res://scenes/environment/atmosphere_reset/air_meshes.gd")

const Cues := preload("res://scripts/game_cues.gd")

## День 0. Свет включается при открытии створок, мысли — после возврата управления.
const Stage := GameState.Day0Stage
const GUEST_DIALOGUE := preload("res://data/dialogues/day0_guest.dialogue")
const BALLOON := preload("res://scenes/ui/confession_balloon.tscn")
const LIGHTING_PATH := ^"%Здание/Lighting"
const STONEWORK_PATH := ^"%Здание/Structure/Stonework"
const CANDLE_LIGHT_PATH := ^"%Свет свечей"
const WIND_PATH := ^"%Ветер"
const DOOR_PATH := ^"%Здание/Structure/Doors/MainDoor"
const ALTAR_PATH := ^"%Аналой"
const PLAYER_PATH := ^"%Игрок"
const ENV_PATH := ^"%Небо и туман"
const YARD_LIGHT_PATH := ^"%Солнце"
const STAINED_GLASS_MAT: ShaderMaterial = preload("res://assets/materials/chapel_glass.tres")
const FLAME_QUAD_SIZE := Vector2(0.11, 0.2)
## Точки огоньков свечей теперь в сцене: Дни/День 0/Вступление/Flames/Side (чаши канделябров у алтаря)
## и Дни/День 0/Вступление/Flames/Columns (свечи у входа). Дочерние Node3D-маркеры — позиция = global_position.

## Светильники храма, которыми управляет День 0 (энергия по этапам).
const LIGHT_NAMES := [
	"SanctuaryLight_Warm", "NaveLight_Warm", "NarthexLight_Warm",
	"CrownFront", "CrownRear",
	"OrganChapelLight", "WingHallLight", "KitchenLight", "CellLight", "ApseDayLight",
]

@export var note_path: NodePath = ^"%Аналой/Записка вступления/Записка"
@export var parishioner_path: NodePath = ^"Parishioner"
@export var wet_trail_path: NodePath = ^"WetTrail"
@export var side_candles_path: NodePath = ^"SideCandles"
@export var column_candles_path: NodePath = ^"ColumnCandles"
@export var bedroom_lamp_path: NodePath = ^"%Общий свет и звук/BedroomLamp"
@export var door_cold_light_path: NodePath = ^"%Общий свет и звук/DoorColdLight"
@export var light_steps_path: NodePath = ^"LightSteps"
## Маркеры-точки огоньков свечей (дети — Node3D, позиция = место огонька).
@export var flames_side_path: NodePath = ^"Flames/Side"
@export var flames_columns_path: NodePath = ^"Flames/Columns"

var _note: Node3D
var _parishioner: Node3D
var _wet_trail: Node3D
var _side_candles: Node3D
var _column_candles: Node3D
var _bedroom_lamp: Light3D
var _door_cold_light: Light3D
var _steps: Array[Node] = []
var _flames_side: Node3D
var _flames_columns: Node3D

var _player: CharacterBody3D
var _door: Node3D
var _confessional: Node
var _candle_light: Light3D
var _wind_audio: AudioStreamPlayer3D
var _environment: Environment
var _sky_mat: ShaderMaterial
var _yard_light: DirectionalLight3D
var _crown_flames: Node3D

var _lighting_nodes: Dictionary = {}
var _flicker_nodes: Dictionary = {}
var _side_flames: Array[MeshInstance3D] = []
var _column_flames: Array[MeshInstance3D] = []

const GUARD := preload("res://scenes/characters/watchman/watchman.tscn")
const COLD_LENS := preload("res://scenes/events/day_00/cold_lens.gdshader")
const BACK := Vector3(-14,-.2,-30)
const FRONT := Vector3(.58,-.2,26.35)
var _guard: Node3D
var _lens := ShaderMaterial.new()
var _overlay: ColorRect
var _howled := false
var _sleepy := false
var _active := false
var _started := false
var _wing_hint := false
var _priest_hint := false
@onready var _wing: Node3D = get_node("%Здание/Structure/Doors/WingDoor")


func _ready() -> void:
	_resolve_nodes()
	_build_candle_flames()
	_note.hide()
	_note.set_available(false)
	_wet_trail.hide_all()
	for step in _steps:
		step.set_available(false)
	for light in _flicker_nodes.values():
		_set_light(light, 0.0, true)
	_set_light(_door_cold_light, 0.0, false)
	_set_light(_bedroom_lamp, 0.0, false)
	if _crown_flames:
		_crown_flames.visible = GameState.day != 0
	GameState.state_changed.connect(_activate)
	_activate()


func _resolve_nodes() -> void:
	_note = get_node_or_null(note_path)
	_parishioner = get_node_or_null(parishioner_path)
	_wet_trail = get_node_or_null(wet_trail_path)
	_side_candles = get_node_or_null(side_candles_path)
	_column_candles = get_node_or_null(column_candles_path)
	_bedroom_lamp = get_node_or_null(bedroom_lamp_path) as Light3D
	_door_cold_light = get_node_or_null(door_cold_light_path) as Light3D
	_flames_side = get_node_or_null(flames_side_path) as Node3D
	_flames_columns = get_node_or_null(flames_columns_path) as Node3D
	_player = get_node_or_null(PLAYER_PATH) as CharacterBody3D
	_door = get_node_or_null(DOOR_PATH)
	_confessional = get_node_or_null(ALTAR_PATH)
	_candle_light = get_node_or_null(CANDLE_LIGHT_PATH) as Light3D
	_wind_audio = get_node_or_null(WIND_PATH) as AudioStreamPlayer3D
	_yard_light = get_node_or_null(YARD_LIGHT_PATH) as DirectionalLight3D
	var we := get_node_or_null(ENV_PATH) as WorldEnvironment
	if we:
		_environment = we.environment
		if _environment and _environment.sky and _environment.sky.sky_material is ShaderMaterial:
			_sky_mat = _environment.sky.sky_material
	var stonework := get_node_or_null(STONEWORK_PATH)
	if stonework:
		_crown_flames = stonework.get_node_or_null("CrownFlames") as Node3D
	var lighting := get_node_or_null(LIGHTING_PATH)
	if lighting:
		for name in LIGHT_NAMES:
			var n := lighting.get_node_or_null(name) as Light3D
			if n:
				_lighting_nodes[name] = n
	if _side_candles:
		_flicker_nodes["side_l"] = _side_candles.get_node_or_null("Light_L")
		_flicker_nodes["side_r"] = _side_candles.get_node_or_null("Light_R")
	if _column_candles:
		_flicker_nodes["col_l"] = _column_candles.get_node_or_null("Light_L")
		_flicker_nodes["col_r"] = _column_candles.get_node_or_null("Light_R")
	var steps_root := get_node_or_null(light_steps_path)
	if steps_root:
		for c in steps_root.get_children():
			if "step_key" in c and c.has_signal("activated"):
				_steps.append(c)


func _build_candle_flames() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/candle_flame.gdshader")
	mat.set_shader_parameter("speed", 5.0)
	mat.set_shader_parameter("sway", 0.1)
	var quad := QuadMesh.new()
	quad.size = FLAME_QUAD_SIZE
	quad.material = mat
	if _side_candles and _flames_side:
		for p in _flame_points(_flames_side):
			_side_flames.append(_make_flame(p, quad, _side_candles))
	if _column_candles and _flames_columns:
		for p in _flame_points(_flames_columns):
			_column_flames.append(_make_flame(p, quad, _column_candles))


## Мировые позиции огоньков — из дочерних маркеров (ставятся гизмо в редакторе).
func _flame_points(root: Node3D) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for c in root.get_children():
		if c is Node3D:
			out.append((c as Node3D).global_position)
	return out


func _make_flame(world_pos: Vector3, quad: QuadMesh, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = quad
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = world_pos
	mi.visible = false
	return mi


func _activate() -> void:
	if _active or GameState.day != 0 or not GameState.has_entered_church:
		return
	_active = true
	_door.is_locked = GameState.day0_stage not in [Stage.OUTSIDE, Stage.BACK_GATE, Stage.WATCHMAN, Stage.BEDROOM]
	if GameState.day0_stage == Stage.WATCHMAN:
		_place_watchman()
	_door.locked_prompt = "За дверью метель."
	_wing.is_locked = GameState.day0_stage != Stage.BEDROOM
	_wing.locked_prompt = "Сначала надо найти батюшку."
	_wind_audio.volume_db = -12 if GameState.day0_stage in [Stage.BACK_GATE,Stage.WATCHMAN] else -80
	_hide_blood_lights()
	_set_env_values({
		"ambient": .32, "fog": .014, "fog_color": Color(.17, .13, .1),
		"sky_top": Color(.03, .04, .07), "sky_horizon": Color(.1, .13, .21),
		"sky_bottom": Color(.02, .03, .05), "yard": .06, "yard_color": Color(.5, .62, .9),
		"tint": Color(.92, .55, .32), "radiance": .85,
	})
	var energies := {
		"SanctuaryLight_Warm": 1.6, "NaveLight_Warm": 1.45, "NarthexLight_Warm": 1.4,
		"CrownFront": 1.2, "CrownRear": 1.2, "WingHallLight": 1.15,
		"KitchenLight": .85, "CellLight": .65, "OrganChapelLight": .55,
	}
	for key in _lighting_nodes:
		_set_light(_lighting_nodes[key], energies.get(key, 0.0), false)
	for light in _flicker_nodes.values():
		_set_light(light, .85, true)
	_set_light(_candle_light, .85, false)
	_set_light(_bedroom_lamp, 1.65 if not _wing.is_locked else 0.0, false)
	if _crown_flames:
		_crown_flames.show()
	for flame in _side_flames + _column_flames:
		flame.show()


func _process(_delta: float) -> void:
	if not _active or not _player.can_move or _player.is_world_hud_masked():
		return
	if not _started:
		_started = true
		match GameState.day0_stage:
			Stage.ARRIVED:
				_player.show_temp_hint(Day0Data.WARMTH, 1.95)
			Stage.ALTAR, Stage.ENTERING, Stage.WALKING, Stage.PARISHIONER_WAITING:
				# При перезагрузке восстанавливаем встречу с момента поворота.
				_arrival()
				return

	var pos := _player.global_position
	match GameState.day0_stage:
		Stage.ARRIVED:
			# Только после нескольких шагов от порога в сторону зала.
			if pos.z < _door.global_position.z - 4.5:
				GameState.set_day0_stage(Stage.NAVE)
		Stage.NAVE:
			if _player.has_active_hint():
				return
			if not _priest_hint:
				_priest_hint = true
				_player.show_temp_hint(Day0Data.PRIEST, 1.45)
				return
			var altar: Vector3 = _confessional.global_position
			if pos.z < altar.z + 2.9 and absf(pos.x) < 3.8 and pos.y < 2:
				GameState.set_day0_stage(Stage.ALTAR)
				GameState.complete_task("altar")
				_player.show_temp_hint(Day0Data.EMPTY, 1.25)
		Stage.ALTAR:
			if not _player.has_active_hint():
				_arrival()
		Stage.WALKING:
			if pos.distance_to(_parishioner.global_position) <= 2.15:
				_conversation()
		Stage.OUTSIDE:
			if pos.z > 12.85 and pos.z < 25:
				GameState.set_day0_stage(Stage.BACK_GATE)
				_wind_audio.volume_db = -12
				_sound_at("shovel_snow",Vector3(-12,1,-11),26)
				_player.show_temp_hint("Кто-то за храмом… Может, он знает, где настоятель?",3.7)
		Stage.BACK_GATE:
			if not _howled and pos.z < -5:
				_howled = true
				_sound_at("forest_wolf",Vector3(-26,3,-40),35)
				_player.show_temp_hint("Волки… Поздно уже. Одному через лес не пройти.",3.6)
				_effect("mist",.7,3.3)
			if pos.distance_to(BACK) < 3.35:
				_inspect_gate()
		Stage.WATCHMAN:
			if pos.distance_to(FRONT) < 4.2:
				_meet_watchman()
		Stage.BEDROOM:
			if _sleepy and pos.z < 11.4 and absf(pos.x) < 3:
				_sleepy = false
				_wind_audio.volume_db = -80
				_blink()
			if not _wing_hint and pos.distance_to(_wing.global_position) < 3.3:
				_wing_hint = true
				_player.show_temp_hint(Day0Data.WING, 3.0)


func _control(enabled: bool) -> void:
	_player.can_move = enabled
	_player.velocity = Vector3.ZERO
	_player.set_look_enabled(enabled)
	_player.set_interaction_hidden(not enabled)


func _face(point: Vector3, seconds: float, pitch := -3.0) -> void:
	var dir := point - _player.global_position
	var yaw := _player.rotation.y
	var target := yaw + wrapf(atan2(-dir.x, -dir.z) - yaw, -PI, PI)
	var turn := create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	turn.tween_property(_player, "rotation:y", target, seconds)
	turn.tween_property(_player.head, "rotation:x", deg_to_rad(pitch), seconds)
	await turn.finished


func _arrival() -> void:
	GameState.set_day0_stage(Stage.ENTERING)
	_control(false)
	_door.set_ajar(78, .42, true)
	_play_sfx_2d("res://assets/audio/sfx/bust_door_open.wav", .92, -1)
	_parishioner.place_at_door()
	_parishioner.global_position.z = _door.global_position.z + .65
	_parishioner.fade_in(.57)
	await _face(_door.global_position, .6)
	_control(true)
	_parishioner.approach(_player)
	await get_tree().create_timer(.95, false).timeout
	_door.set_ajar(0, .55)
	await get_tree().create_timer(.42, false).timeout
	_play_sfx_2d("res://assets/audio/foley_b/door_temple_close.ogg", .94, -8)
	GameState.set_day0_stage(Stage.WALKING)


func _conversation() -> void:
	GameState.set_day0_stage(Stage.PARISHIONER_WAITING)
	_control(false)
	_parishioner.stop_approach()
	await _face(_parishioner.global_position, .65, -11.0)
	await get_tree().create_timer(.55,false).timeout
	var balloon := BALLOON.instantiate() as ConfessionBalloon
	add_child(balloon)
	balloon.start(GUEST_DIALOGUE, "start", [self])
	await balloon.tree_exited
	if not is_inside_tree():
		return
	await get_tree().create_timer(.67,false).timeout
	GameState.set_phase(GameState.Phase.NIGHT)
	GameState.set_day0_stage(Stage.OUTSIDE)
	_door.is_locked = false
	_control(true)
	_player.show_temp_hint("Надо поискать кого-то главного снаружи",3.7)
	_parishioner.walk_to_door()
	await _parishioner.arrived_at_door
	if not _door.is_open:
		_door.set_ajar(82, .45)
		await get_tree().create_timer(.45, false).timeout
	await _parishioner.leave()


## Вызывается из day0_guest.dialogue только при выборе благословения.
func bless_guest() -> void:
	_play_sfx_2d("res://assets/audio/foley_b/bell_single.ogg", 1.85, -10)
	var halo := OmniLight3D.new()
	halo.name = "Blessing"
	halo.light_color = Color(1, .76, .38)
	halo.omni_range = 3.6
	halo.light_energy = 0
	_parishioner.add_child(halo)
	halo.position.y = 1.4
	var aura := MeshInstance3D.new()
	var volume := AIR_MESHES.puff(Color(0.95, 0.82, 0.60), .13, .015)
	var haze := volume.material as ShaderMaterial
	haze.set_shader_parameter("energy", 0.0)
	aura.mesh = volume
	aura.scale = Vector3.ONE * 1.18
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	halo.add_child(aura)
	aura.position = Vector3(0, -.23, 0)
	var sprite := _parishioner.get_node("Silhouette") as Sprite3D
	var base := sprite.modulate
	var flash := create_tween().set_trans(Tween.TRANS_SINE)
	flash.tween_property(halo, "light_energy", 5.0, .26)
	flash.parallel().tween_method(func(v: float): haze.set_shader_parameter("energy", v), 0.0, 1.0, .26)
	flash.parallel().tween_property(sprite, "modulate", Color(2.2, 1.72, 1.05), .26)
	flash.tween_property(halo, "light_energy", 0.0, 1.2)
	flash.parallel().tween_method(func(v: float): haze.set_shader_parameter("energy", v), 1.0, 0.0, 1.2)
	flash.parallel().tween_property(sprite, "modulate", base, 1.2)
	await flash.finished
	halo.queue_free()


func _set_light(node: Light3D, target: float, use_base: bool) -> void:
	if use_base:
		node.set("base_energy", target)
	node.light_energy = target
	node.visible = target > 0.001


func _set_env_values(d: Dictionary) -> void:
	if _environment:
		_environment.ambient_light_energy = d["ambient"]
		_environment.fog_density = d["fog"]
		_environment.fog_light_color = d["fog_color"]
	if _sky_mat:
		_sky_mat.set_shader_parameter(&"zenith", d["sky_top"])
		_sky_mat.set_shader_parameter(&"horizon", d["sky_horizon"])
		_sky_mat.set_shader_parameter(&"nadir", d["sky_bottom"])
		_sky_mat.set_shader_parameter(&"horizon_blush", 0.0)
	if _yard_light:
		_yard_light.light_energy = d["yard"]
		_yard_light.light_color = d["yard_color"]
	if STAINED_GLASS_MAT:
		STAINED_GLASS_MAT.set_shader_parameter("tint", d["tint"])
		STAINED_GLASS_MAT.set_shader_parameter("radiance", d["radiance"])


func _hide_blood_lights() -> void:
	for node in get_tree().get_nodes_in_group("blood_window_lights"):
		if node is Light3D:
			node.visible = false


func _play_sfx_2d(path: String, pitch: float, db: float) -> void:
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
	p.play()
	p.finished.connect(p.queue_free)



func _sound_at(clip: String, at: Vector3, reach: float) -> void:
	var sound := AudioStreamPlayer3D.new()
	sound.stream = load("res://assets/audio/foley_b/" + clip + ".ogg")
	sound.unit_size = reach
	sound.max_distance = reach*3
	sound.volume_db = -5
	add_child(sound)
	sound.global_position = at
	sound.finished.connect(sound.queue_free)
	sound.play()


func _effect(parameter: String, amount: float, duration: float) -> Tween:
	if not _overlay:
		var layer := CanvasLayer.new()
		layer.layer = -1
		add_child(layer)
		_overlay = ColorRect.new()
		_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_lens.shader = COLD_LENS
		_lens.set_shader_parameter("mist",0.)
		_lens.set_shader_parameter("eyelids",0.)
		_overlay.material = _lens
		layer.add_child(_overlay)
	_overlay.show()
	var tween := create_tween().set_trans(Tween.TRANS_SINE)
	tween.tween_method(
		func(value: float): _lens.set_shader_parameter(parameter,value),
		float(_lens.get_shader_parameter(parameter)),amount,duration)
	return tween


func _inspect_gate() -> void:
	_control(false)
	await _face(BACK,.78,-4)
	_sound_at("latch_iron",BACK+Vector3.UP,3)
	_player.show_temp_hint("Заперто… Эй! Есть здесь кто-нибудь?",2.4)
	while _player.has_active_hint():
		await get_tree().process_frame
	await get_tree().create_timer(.7,false).timeout
	var statue := preload("res://assets/models/winter_cemetery/angel.glb").instantiate() as Node3D
	add_child(statue)
	statue.global_position = BACK + Vector3.FORWARD*3.6
	statue.scale = Vector3.ONE*.67
	statue.rotation.y = -PI*.5
	var flash := OmniLight3D.new()
	add_child(flash)
	flash.global_position = BACK + Vector3(0,2,-1.6)
	flash.light_color = Color(.58,.79,1.)
	flash.light_energy = 0.
	flash.omni_range = 6.
	_sound_at("cross_metal",BACK,3)
	Cues.scare(self,.94)
	var flare := create_tween().set_trans(Tween.TRANS_SINE)
	flare.tween_property(flash,"light_energy",5.,.24)
	flare.tween_interval(.48)
	flare.tween_property(flash,"light_energy",0.,.38)
	await flare.finished
	statue.queue_free()
	flash.queue_free()
	await get_tree().create_timer(.93,false).timeout
	_player.show_temp_hint("Никого… Я совсем замёрз. Пойду к главным воротам.",3.7)
	_place_watchman()
	GameState.set_day0_stage(Stage.WATCHMAN)
	_control(true)
	await _effect("mist",0.,4.).finished
	_overlay.hide()


func _place_watchman() -> void:
	_guard = GUARD.instantiate()
	add_child(_guard)
	_guard.global_position = FRONT


func _meet_watchman() -> void:
	_control(false)
	_player.clear_temp_hint()
	await _face(FRONT,.84,-7)
	var nod := create_tween()
	var paint: ShaderMaterial = _guard.get_node("Figure").material_override
	var bow := func(value: float): paint.set_shader_parameter("nod",value)
	nod.tween_method(bow,0.,1.,.24)
	nod.tween_method(bow,1.,0.,.4)
	_sound_at("door_window_creak",FRONT,5)
	await nod.finished
	await get_tree().create_timer(.42,false).timeout
	var balloon := BALLOON.instantiate() as ConfessionBalloon
	add_child(balloon)
	balloon.start(GUEST_DIALOGUE,"watchman",[self])
	await balloon.tree_exited
	if not is_inside_tree():
		return
	GameState.set_day0_stage(Stage.BEDROOM)
	_wing.is_locked = false
	_set_light(_bedroom_lamp,1.65,false)
	await get_tree().create_timer(1.32,false).timeout
	_sound_at("latch_iron",FRONT,5)
	_sleepy = true
	_control(true)
	_player.show_temp_hint("Надо вернуться в церковь и найти кровать",4.)


func _blink() -> void:
	await _effect("eyelids",1.,.32).finished
	await _effect("eyelids",0.,.44).finished
	await get_tree().create_timer(.42,false).timeout
	await _effect("eyelids",1.,.21).finished
	await _effect("eyelids",0.,.37).finished
	_overlay.hide()
	_player.show_temp_hint("Глаза слипаются… Где же здесь постель?",3.)
