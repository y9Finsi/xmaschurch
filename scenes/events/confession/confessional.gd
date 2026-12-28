extends StaticBody3D

const Cues := preload("res://scripts/game_cues.gd")

## Очередь у аналоя. Dialogue Manager сам хранит позицию диалога, в том числе
## на время прогулки: do await_request() возобновляется сигналом с аналоя.
signal confession_started
signal confession_finished
signal queue_started
signal visitor_arrived(index: int)
signal visitor_left(index: int)
signal queue_finished
signal state_changed(new_state: int)
signal visitor_changed(data: ConfessionData)
signal request_returned
signal blessing_scare(visitor_id: String)

enum State { IDLE, WAIT_CALL, APPROACH, GREET, LISTEN, VERDICT, BLESS, LEAVE, PAUSE, REQUEST }

const BALLOON_SCENE = preload("res://scenes/ui/confession_balloon.tscn")
const BELL_SFX := "res://assets/audio/foley_b/bell_hand.ogg"
const IGNITE_SFX := "res://assets/audio/foley_b/match_strike.ogg"
const CLICK_SFX := "res://assets/audio/foley_b/latch_iron.ogg"
const DOOR_SFX := "res://assets/audio/foley_b/door_warning.ogg"
const STEP_SFX := "res://assets/audio/foley_b/step_wood_02.ogg"
const BLESS_FABRIC_SFX := "res://assets/audio/foley_b/blessing_fabric.ogg"
const WIND_SFX := "res://assets/audio/foley_b/wind_draft.ogg"
const DAY1_WIDOW := "day1_01_oldwoman"
const DAY1_FEDOR := "day1_02_man"
const DAY1_BOY := "day1_03_boy"
const DAY1_SILENT := "day1_06_silent"
const DAY1_PLACEMENT := preload("res://scenes/events/confession/offered_log.gd")
const WIDOW_CANDLE_KEY := "day1_widow_candle"
const DAY1_GESTURES := {
	"startle": [0.145, ["startled", "startled", "waiting"]],
	"widow_bow": [0.155, ["bow_1", "bow_2", "bow_2", "bow_1"]],
	"offer": [0.17, ["offer_1", "offer_2"]],
	"man_bow": [0.155, ["bow_1", "bow_2", "bow_2", "bow_2", "bow_1"]],
	"fidget": [0.15, ["waiting", "fidget", "waiting"]],
}
const GLASS_FOLEY := "res://assets/audio/foley_b/wash_glass.ogg"
const FALLEN_PROP_FOLEY := "res://assets/audio/foley_b/pendant_impact.ogg"
const SLOW_CREAK := "res://assets/audio/foley_b/pew_creak.ogg"
const BREATH_FOLEY := "res://assets/audio/story_a/intro_breath.ogg"
const CANDLE_FOLEY := preload("res://assets/audio/foley_b/stove_bed.ogg")
const CONDITIONS := {"candle": "lit", "stool": "moved", "water": "delivered", "door": "closed", "log": "placed"}

@export_group("Данные")
@export var confessions: Array[ConfessionData] = []
@export var task_id: String = ""
@export var debug_ignore_phase: bool = false
@export var water_item_id: String = "water"
@export var bless_hold_time: float = 1.2
@export var discover_cards_from_directory: bool = true

@export_group("Ссылки в сцене")
@export var pcam: Node
@export var silhouette_sprite: Sprite3D
@export var shadow_sprite: Sprite3D
@export var points_path: NodePath = ^"%Точки движения"
## Слоты прихожан на скамьях (узлы ConfessionSeat). Раскладка задаётся в сцене.
@export var seats_path: NodePath = ^"%Скамьи"
@export var wet_trail_path: NodePath = ^"%Мокрый след"
@export var pause_figure_path: NodePath = ^"PauseFigure"
@export var door_path: NodePath = ^"%Здание/Structure/Doors/MainDoor"

@export_group("Движение по залу")
## Половина ширины центрального прохода: сюда выходит прихожанин со скамьи (x = ±aisle_x).
@export var aisle_x: float = 1.16
## Смещение «своей» полосы для уходящего, чтобы не проходить сквозь следующего.
@export var walk_lane_offset: float = 0.65

@export_group("Камера исповеди")
@onready var cam_base_position: Vector3 = $"Точка камеры".global_position
@onready var cam_look_target: Vector3 = get_node("%Точки движения/Stop").global_position + Vector3.UP * 1.43
@export var cam_bless_offset := Vector3(0.0, -0.11, 0.045)
@export var cam_bless_look_offset := Vector3(0.0, -0.25, 0.0)
@export var cam_fov := 70.0
@export var cam_look_sensitivity := 0.0022

var _state := State.IDLE
var _is_running := false
var _queue: Array[ConfessionData] = []
var _visit_index := 0
var _current: ConfessionData
var _player: Node
var _door: Node3D
var _pause_figure: Sprite3D
var _prompt_ui: BlessPromptUI
var _cam: Camera3D
var _cam_look := Vector2.ZERO
var _visit_view := Transform3D.IDENTITY
var _bless_progress := 0.0
var _bless_waiting_for_release := false
var _look_away_time := 0.0
var _balloon: ConfessionBalloon
var _dialogue_cue := ""
var _asked_question := false
var _interrupted := false
var _chosen_verdict: Dictionary = {}
var _request: Dictionary = {}
var _fulfilled := false
var _observed: Dictionary = {}
var _candle_failed := false
var _seated: Dictionary = {}
var _scare: ScareHelper
var work_light_pending := false
var _pose_sequence := 0
var _settled_pose := ""
var _seating_clock := 0.0
var _day1_log: Node3D
var _log_marker: MeshInstance3D
var _boy_glass: RigidBody3D
var _kitchen_glass: Node
var _wind: AudioStreamPlayer3D
var _votive_crackle: AudioStreamPlayer3D
var _day1_waiting_for_player := false
var _scare_via_look := false
var _scare_accent_count := 0
var _cam_swing: Tween
var _day1_mitten: Node3D


func _ready() -> void:
	if discover_cards_from_directory:
		_discover_confession_cards()
	if not pcam:
		pcam = get_node_or_null("PhantomCamera3D")
	if not silhouette_sprite:
		silhouette_sprite = get_node_or_null("SilhouetteSprite")
	if not shadow_sprite:
		shadow_sprite = get_node_or_null("ShadowSprite")
	_door = get_node_or_null(door_path)
	_pause_figure = get_node_or_null(pause_figure_path)
	for sprite in [silhouette_sprite, shadow_sprite, _pause_figure]:
		if sprite:
			sprite.hide()
			sprite.modulate.a = 0.0
	_scare = ScareHelper.new()
	add_child(_scare)
	_wind = get_node_or_null("%Ветер") as AudioStreamPlayer3D
	_kitchen_glass = get_node_or_null("%Стакан воды")
	_prompt_ui = BlessPromptUI.new()
	add_child(_prompt_ui)
	_cam = Camera3D.new()
	_cam.name = "ConfessionCam"
	_cam.fov = cam_fov
	_cam.near = 0.05
	add_child(_cam)
	_cam.current = false
	DialogueManager.dialogue_ended.connect(_on_dialogue_ended)
	GameState.state_changed.connect(_refresh_availability)
	_refresh_availability()


## Карточки из data/confessions автоматически попадают в очередь. Сценовые ссылки
## сохраняются как overrides, но добавление нового посетителя больше не требует
## ручного редактирования массива в main.tscn.
func _discover_confession_cards() -> void:
	var dir := DirAccess.open("res://data/confessions")
	if dir == null:
		return
	var known_ids: Dictionary = {}
	for card in confessions:
		if card and not card.id.is_empty():
			known_ids[card.id] = true
	var discovered: Array[ConfessionData] = []
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".tres"):
			var card := load("res://data/confessions/" + file_name) as ConfessionData
			if card and not card.id.is_empty() and not known_ids.has(card.id):
				discovered.append(card)
				known_ids[card.id] = true
		file_name = dir.get_next()
	dir.list_dir_end()
	discovered.sort_custom(func(a: ConfessionData, b: ConfessionData) -> bool:
		if a.day != b.day:
			return a.day < b.day
		if a.order != b.order:
			return a.order < b.order
		return a.id < b.id)
	confessions.append_array(discovered)


func _get_player() -> Node:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if not _player:
			_player = get_node_or_null("%Игрок")
	return _player


func _point(key: String) -> Vector3:
	var marker := get_node_or_null(NodePath(str(points_path) + "/" + key)) as Node3D
	if marker:
		return marker.global_position
	push_warning("Нет точки исповеди: " + key)
	return Vector3(cam_look_target.x, 0.0, cam_look_target.z)


func _is_gate_open() -> bool:
	return GameState.day != 0


func _refresh_availability() -> void:
	collision_layer = 2 if _is_gate_open() else 0
	if GameState.day != 1 and is_instance_valid(_votive_crackle):
		_votive_crackle.queue_free()
		_votive_crackle = null
	if GameState.day == 1 and is_instance_valid(_kitchen_glass) and not _kitchen_glass.is_held:
		# Keep the set dressing but do not let unrelated interactions dispose
		# of the one glass before the boy's choice.
		_kitchen_glass.set_deferred(&"collision_layer", 1 if is_request_active("water") else 0)
	if GameState.day != 1 and is_instance_valid(_day1_mitten):
		_day1_mitten.queue_free()
		_day1_mitten = null
	if GameState.day == 1 and _is_phase_allowed() and not _is_running:
		_prepare_day1_seating.call_deferred()


func _is_phase_allowed() -> bool:
	return debug_ignore_phase or GameState.phase == GameState.Phase.EVENING


func _get_pending_confessions() -> Array[ConfessionData]:
	var result: Array[ConfessionData] = []
	if GameState.day == 0:
		return result
	for c in confessions:
		if not c or c.day != GameState.day or GameState.has_confession(c.id):
			continue
		if GameState.day == 1 and c.id not in GameState.DAY1_CONFESSION_IDS:
			continue
		result.append(c)
	result.sort_custom(func(a: ConfessionData, b: ConfessionData) -> bool:
		if a.order != b.order:
			return a.order < b.order
		return a.id < b.id)
	return result


func has_pending_confessions() -> bool:
	return _is_running or not _get_pending_confessions().is_empty()


func _set_state(value: State) -> void:
	_state = value
	state_changed.emit(value)


func get_state() -> int:
	return _state


func get_prompt() -> String:
	if GameState.day2_cemetery_pending():
		return "[E] Отслужить молебен" if GameState.day2_stage == GameState.Day2Stage.MOLEBEN else ""
	if work_light_pending:
		return "[E] Погасить рабочий свет" if GameState.phase == GameState.Phase.NIGHT else ""
	if not _is_gate_open() or not _is_phase_allowed():
		return ""
	if _state == State.REQUEST:
		if is_request_active("log"):
			return "[E] Взять полено у Фёдора" if _can_take_fedor_log() else ""
		if _needs_water() and _holds_water():
			return "[E] Подать воду"
		if _condition_met():
			return "[E] Продолжить исповедь"
		return "" if _request.required else "[E] Продолжить без помощи"
	if _is_running or not has_pending_confessions():
		return "[E] Принять следующего прихожанина" if _day1_waiting_for_player else ""
	return "[E] Начать общую исповедь" if GameState.day == 1 else "[E] Начать исповедь"


func interact() -> void:
	if GameState.day2_cemetery_pending():
		var mission := get_tree().get_first_node_in_group("day2_cemetery_story")
		if mission and GameState.day2_stage == GameState.Day2Stage.MOLEBEN:
			mission.serve_moleben()
		return
	if work_light_pending:
		if GameState.phase != GameState.Phase.NIGHT:
			return
		work_light_pending = false
		var work_light := get_node_or_null("%Свет свечей") as Light3D
		if work_light:
			work_light.visible = false
		$"Свеча на аналое".set_lit(false)
		_sound(self, CLICK_SFX, 0.82, -12.0)
		if not _door or not _door.is_open:
			_say_thought("В спальню. Через боковую дверь в жилое крыло.")
		GameState.state_changed.emit()
		return
	if not _is_gate_open() or not _is_phase_allowed():
		return
	if _state == State.REQUEST:
		if is_request_active("log"):
			if _can_take_fedor_log() and _take_fedor_log():
				_update_request()
			return
		_return_to_dialogue()
	elif _day1_waiting_for_player:
		_resume_day1_queue()
	elif not _is_running:
		if GameState.day == 1:
			_prepare_day1_seating()
		else:
			_queue = _get_pending_confessions()
		if _queue.is_empty():
			return
		_is_running = true
		_visit_index = 0
		_set_state(State.WAIT_CALL)
		confession_started.emit()
		queue_started.emit()
		_open_for_passage()
		if GameState.day == 1:
			_call_visitor()
		else:
			_seat_queue()
			_say_thought("Позвонить в колокольчик, когда буду готов.")


func can_ring() -> bool:
	return GameState.day != 1 and _can_call_visitor()


func _can_call_visitor() -> bool:
	return _state in [State.WAIT_CALL, State.PAUSE] and _is_phase_allowed() and _visit_index < _queue.size()


func _prepare_day1_seating() -> void:
	if GameState.day != 1 or not _is_phase_allowed() or _is_running:
		return
	var pending := _get_pending_confessions()
	if pending == _queue and not _seated.is_empty():
		return
	_queue = pending
	for old: Node in _seated.values():
		if is_instance_valid(old):
			old.queue_free()
	_seated.clear()
	_seat_queue()


func ring_bell() -> void:
	if can_ring():
		_call_visitor()


func _call_visitor() -> void:
	if not _can_call_visitor():
		return
	_current = _queue[_visit_index]
	_asked_question = false
	_interrupted = false
	_chosen_verdict = {}
	_look_away_time = 0.0
	_candle_failed = false
	_bless_progress = 0.0
	_bless_waiting_for_release = false
	_set_state(State.APPROACH)
	_enter_confession_cam()
	visitor_changed.emit(_current)
	if GameState.day == 1:
		_settle_camera_towards(_point(_current.stop_point) + Vector3.UP * (_current.height * 0.79), 0.66)
		if _current.id == DAY1_SILENT:
			_begin_silent_nave()
	if GameState.day != 1 and not _current.bell_fails:
		_sound(get_node_or_null("Колокольчик") as Node3D, BELL_SFX, 1.0, -9.0)
	var end := _point(_current.stop_point)
	var start: Vector3
	if _seated.has(_visit_index):
		start = await _rise_and_enter_aisle(_seated[_visit_index])
		_seated.erase(_visit_index)
	else:
		start = _point(_current.entry_point)
		_pose(silhouette_sprite, _current, start)
		if _current.id == DAY1_FEDOR:
			_attach_visitor_log(silhouette_sprite)
	var duration := start.distance_to(end) / _current.walk_speed
	if _current.id == DAY1_SILENT:
		duration *= 1.16
	if duration > 0.01:
		_walk(silhouette_sprite, end, duration)
		var lead := minf(duration, 1.3) if not _current.get_greet_lines().is_empty() else 0.0
		await get_tree().create_timer(duration - lead, false).timeout
		if lead > 0:
			_set_state(State.GREET)
			_start_dialogue("greet")
			await get_tree().create_timer(lead, false).timeout
	elif not _current.get_greet_lines().is_empty():
		_set_state(State.GREET)
		_start_dialogue("greet")
	if GameState.day == 1:
		# Wait for the walking tween's final update before dialogue poses.
		silhouette_sprite.global_position = end
		silhouette_sprite.scale.y = 1.0
		set_pose("head_down" if _current.id == DAY1_SILENT else ("winded" if _current.id == DAY1_FEDOR else "waiting"))
	if shadow_sprite and _current.has_anomaly("wrong_shadow"):
		_pose(shadow_sprite, _current, end + Vector3(-0.62, 0, 0.35))
		shadow_sprite.modulate = Color(0.05, 0.05, 0.08, 0.55)
	visitor_arrived.emit(_visit_index)
	if _dialogue_cue.is_empty():
		_enter_listen()


## Слоты прихожан — узлы ConfessionSeat в сцене (ConfessionSeats). Вся раскладка
## («кто где сидит») живёт в редакторе: маркер — место у скамьи, occupant — кто там сидит.
func _collect_seats() -> Array[ConfessionSeat]:
	var out: Array[ConfessionSeat] = []
	var root := get_node_or_null(seats_path)
	if root == null:
		return out
	for node in root.find_children("*", "", true, false):
		if node is ConfessionSeat:
			out.append(node as ConfessionSeat)
	return out


func _seat_queue() -> void:
	var seats := _collect_seats()
	if seats.is_empty():
		return
	var used: Dictionary = {}
	# 1) Явные назначения: occupant слота = id карточки прихожанина.
	for i in _queue.size():
		var data := _queue[i]
		for s in seats.size():
			if used.has(s):
				continue
			if seats[s].occupant == data.id:
				used[s] = true
				_seat_visitor(i, seats[s], data)
				break
	for i in _queue.size():
		if _seated.has(i) or _queue[i].id != DAY1_SILENT:
			continue
		for s in range(seats.size() - 1, -1, -1):
			if not used.has(s):
				used[s] = true
				_seat_visitor(i, seats[s], _queue[i])
				break
	# 2) Остальные — по порядку очереди на свободные места. На скамье сидят только
	#    те, кто приходит через Waiting: Entry идёт от двери, Close уже у решётки.
	for i in _queue.size():
		if _seated.has(i):
			continue
		var data := _queue[i]
		if data.entry_point != "Waiting":
			continue
		for s in seats.size():
			if used.has(s):
				continue
			used[s] = true
			_seat_visitor(i, seats[s], data)
			break


func _seat_visitor(index: int, seat: ConfessionSeat, data: ConfessionData) -> void:
	var person := CharacterSprite.new()
	add_child(person)
	seat.configure_sprite(person, data)
	_apply_performance(person, data)
	if data.id == DAY1_FEDOR:
		_attach_visitor_log(person)
	person.set_meta("seat_feet", seat.stand_position())
	_seated[index] = person


func _rise_and_enter_aisle(person: Sprite3D) -> Vector3:
	var feet: Vector3 = person.get_meta("seat_feet", Vector3(person.global_position.x, 0.02, person.global_position.z - 0.64))
	var aisle := Vector3(signf(feet.x) * aisle_x, feet.y, feet.z)
	var stand := person.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	stand.tween_property(person, "global_position", feet + Vector3.UP * (_current.height * 0.45), 0.52)
	await stand.finished
	person.hide()
	_pose(silhouette_sprite, _current, feet)
	if _current.id == DAY1_FEDOR:
		_attach_visitor_log(silhouette_sprite)
	person.queue_free()
	var seconds := feet.distance_to(aisle) / _current.walk_speed
	_walk(silhouette_sprite, aisle, seconds)
	await get_tree().create_timer(seconds, false).timeout
	return aisle


# Прозрачные поля у силуэтов разные. Ноль спрайта — подошвы, а не центр PNG.
func _pose(sprite: Sprite3D, data: ConfessionData, feet: Vector3) -> void:
	if not sprite or not data.silhouette_texture:
		return
	if sprite is CharacterSprite:
		var person := sprite as CharacterSprite
		person.base_texture = data.silhouette_texture
		person.configure_from_data(data, feet)
		_apply_performance(person, data)
		person.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		person.global_position = feet
		person.modulate = Color.WHITE
		person.show()
		return
	sprite.texture = data.silhouette_texture
	preload("res://addons/sprite_rig/live/cutout.gd").attach(sprite)
	var rect := sprite.texture.get_image().get_used_rect()
	sprite.region_enabled = true
	sprite.region_rect = Rect2(rect)
	sprite.pixel_size = data.height / maxf(rect.size.y, 1)
	sprite.offset = Vector2(0, rect.size.y * 0.5)
	sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.global_position = feet
	sprite.modulate = Color.WHITE
	sprite.show()


const PARISH_CAST := preload("res://scenes/characters/parish_cast.gd")

func _walk(sprite: Sprite3D, destination: Vector3, duration: float, outward := false) -> void:
	var tw := sprite.create_tween().set_parallel()
	# С края ряда сначала выйти на ковёр. Уходящий держится другой
	# стороны прохода, чтобы не проходить сквозь следующего посетителя.
	var start := sprite.global_position
	var lane := _point("Stop").x + (walk_lane_offset if outward else 0.0)
	if absf(start.z - destination.z) > 4.0:
		var near := Vector3(lane, start.y, start.z + signf(destination.z - start.z) * 1.2)
		var far := Vector3(lane, destination.y, destination.z - signf(destination.z - start.z) * 1.5)
		var length := start.distance_to(near) + near.distance_to(far) + far.distance_to(destination)
		var first := duration * start.distance_to(near) / length
		var last := duration * far.distance_to(destination) / length
		PARISH_CAST.face_travel(sprite, near - start)
		tw.tween_property(sprite, "global_position", near, first)
		tw.tween_callback(PARISH_CAST.face_travel.bind(sprite, far - near)).set_delay(first)
		tw.tween_property(sprite, "global_position", far, duration - first - last).from(near).set_delay(first)
		tw.tween_callback(PARISH_CAST.face_travel.bind(sprite, destination - far)).set_delay(duration - last)
		tw.tween_property(sprite, "global_position", destination, last).from(far).set_delay(duration - last)
	else:
		PARISH_CAST.face_travel(sprite, destination - start)
		tw.tween_property(sprite, "global_position", destination, duration)
	if not outward:
		tw.tween_callback(PARISH_CAST.face_travel.bind(sprite, Vector3.ZERO)).set_delay(duration)
	var count := maxi(1, roundi(duration / 0.51))
	var beat := duration / count
	for i in count:
		var delay := i * beat
		tw.tween_callback(_sound.bind(sprite, (STEP_SFX if i % 2 == 0 else "res://assets/audio/foley_b/step_wood_04.ogg"), randf_range(0.96, 1.03), -19.0)).set_delay(delay)
		if not (_current and _current.id == DAY1_SILENT):
			tw.tween_property(sprite, "scale:y", 1.012, beat * 0.5).from(1.0).set_delay(delay)
			tw.tween_property(sprite, "scale:y", 1.0, beat * 0.5).from(1.012).set_delay(delay + beat * 0.5)


func _open_for_passage() -> bool:
	if not _door or _door.is_open or not _door.has_method("open_slowly"):
		return false
	_door.open_slowly(0.65)
	_sound(_door, "res://assets/audio/foley_b/door_inner_open.ogg", 0.98, -6.0)
	return true


# Обратный проход независим от следующего визита. Если дверь была прикрыта,
# уходящий открывает её только на время прохода и закрывает за собой.
func has_departing_visitors() -> bool:
	for child in get_children():
		if child.has_meta(&"confession_departure"):
			return true
	return false


func _depart(sprite: Sprite3D, data: ConfessionData) -> void:
	# Observe the exiting node itself, so cancellation and scene teardown
	# cannot leave bookkeeping behind.
	sprite.set_meta(&"confession_departure", true)
	var destination := _point(data.exit_point)
	var duration := sprite.global_position.distance_to(destination) / data.walk_speed
	_walk(sprite, destination, duration, true)
	var lead := minf(duration, 3.2)
	await get_tree().create_timer(duration - lead, false).timeout
	var close_again := data.exit_point == "Exit" and _open_for_passage()
	await get_tree().create_timer(lead, false).timeout
	if close_again and _door.is_open:
		_door.set_ajar(0.0, 0.6)
	sprite.queue_free()


# ------------------------------------------------------ Просьбы
func is_request_active(kind: String) -> bool:
	return _state == State.REQUEST and _request.kind == kind


func can_use_candle() -> bool:
	return GameState.day > 0 and _is_phase_allowed() and (is_request_active("candle") or _state == State.PAUSE)


func can_light_candle_slot(slot: Node) -> bool:
	if not can_use_candle():
		return false
	return not _is_day1_visitor(DAY1_WIDOW) or int(slot.slot_index) in [1, 2]


func can_use_altar_props() -> bool:
	return is_request_active("stool") and not _condition_met()


func try_light_candle(slot: Node) -> bool:
	if not can_use_candle() or not slot or slot.lit:
		return false
	if not can_light_candle_slot(slot):
		return false
	if _current and _current.candle_fails and not _candle_failed:
		_candle_failed = true
		slot.fail_flicker()
		_sound(slot, CLICK_SFX, 0.75, -20.0)
		return false
	slot.set_lit(true)
	_sound(slot, IGNITE_SFX, 1.15, -13.0)
	if _is_day1_visitor(DAY1_WIDOW):
		GameState.day1_routine[WIDOW_CANDLE_KEY] = int(slot.slot_index)
		_start_votive_crackle(slot)
		set_pose("prayer")
	notify_interaction("candle")
	return true


func notify_interaction(kind: String) -> void:
	if not is_request_active(kind):
		return
	_observed[kind] = true
	_update_request()


func _holds_water() -> bool:
	var player := _get_player()
	var held: Node = player.get("held_item") if player else null
	return is_instance_valid(held) and str(held.get("item_id")) == water_item_id


func _needs_water() -> bool:
	return _request.kind == "water" and not _observed.has("water")


func _condition_met() -> bool:
	var condition := str(_request.condition)
	if condition.is_empty():
		condition = CONDITIONS.get(_request.kind, "")
	match condition:
		"lit":
			if _is_day1_visitor(DAY1_WIDOW):
				return _observed.has("candle")
			for candle in get_tree().get_nodes_in_group("altar_candles"):
				if candle.lit:
					return true
			return false
		"closed":
			return _door != null and not _door.is_open
		"moved":
			var stool := get_node_or_null("%Табурет")
			return _observed.has("stool") or (stool != null and bool(stool.get("moved")))
		"delivered":
			return _observed.has("water")
		"placed":
			return _observed.has("log")
	return _observed.has(_request.kind)


func await_request(index: int) -> void:
	var requests := _current.get_requests()
	_fulfilled = false
	if index < 0 or index >= requests.size():
		return
	_request = requests[index]
	_observed.clear()
	if _request.kind == "log" and _is_day1_visitor(DAY1_FEDOR):
		_take_fedor_log()
	if _request.kind == "water" and _holds_water():
		_deliver_request_water()
	if _condition_met():
		_fulfilled = true
	else:
		_set_state(State.REQUEST)
		_refresh_availability()
		_balloon.hide()
		_balloon.will_block_other_input = false
		_leave_confession_cam()
		_update_request()
		await request_returned
		_set_state(State.LISTEN)
		_enter_confession_cam()
		if GameState.day == 1:
			_settle_camera_towards(_point(_current.stop_point) + Vector3.UP * (_current.height * 0.81), 0.38)
		_balloon.will_block_other_input = true
		_balloon.show()
		_prompt_ui.hide_all()
		silhouette_sprite.global_position = _point(_current.stop_point)
	if _fulfilled:
		GameState.apply_deltas(_request.temptation_delta, _request.faith_delta)
		if not _request.action.is_empty():
			_fire_event({"type": _request.action})
	_request = {}
	_refresh_availability()


func request_fulfilled() -> bool:
	return _fulfilled


func _update_request() -> void:
	var complete := _condition_met()
	if not _request.move_to.is_empty() and not _observed.has("relocated"):
		var player := _get_player() as Node3D
		if complete or (player and player.global_position.distance_to(cam_base_position) > 5.0):
			silhouette_sprite.global_position = _point(_request.move_to)
			_observed.relocated = true
	var prompt := str(_request.prompt)
	if complete:
		prompt = "Вернитесь к аналою и продолжите исповедь"
	elif is_request_active("log") and _log_is_with_visitor():
		prompt = "Освободите руки и возьмите полено у аналоя"
	elif _needs_water() and _holds_water():
		prompt = "Вернитесь к аналою и подайте воду"
	elif not _request.required:
		prompt += "  ·  Можно продолжить у аналоя"
	_prompt_ui.show_prompt(prompt)


func _return_to_dialogue() -> void:
	if is_request_active("log"):
		return
	if _needs_water() and _holds_water():
		_deliver_request_water()
	_fulfilled = _condition_met()
	if _fulfilled or not _request.required:
		request_returned.emit()


# ------------------------------------------------------ Dialogue Manager
func _start_dialogue(cue: String) -> bool:
	var res := _current.get_dialogue()
	if not res or not res.cues.has(cue):
		return false
	_dialogue_cue = cue
	_balloon = BALLOON_SCENE.instantiate() as ConfessionBalloon
	_balloon.prepare_keyboard_choices()
	add_child(_balloon)
	_balloon.typing_pace = _current.voice_pitch
	_balloon.start(res, cue, [self])
	return true


func _on_dialogue_ended(resource: DialogueResource) -> void:
	if not _current or _dialogue_cue.is_empty() or resource != _current.get_dialogue():
		return
	var cue := _dialogue_cue
	_dialogue_cue = ""
	_balloon = null
	match cue:
		"greet": _enter_listen()
		"start": _enter_verdict()
		"verdict": _after_answer()
		"hold": _leave()
		"threshold": _finish_widow_at_door()
		"aftermath": _leave()


func _enter_listen() -> void:
	_set_state(State.LISTEN)
	if not _start_dialogue("start"):
		_enter_verdict()


func mark_asked() -> void:
	_asked_question = true


func mark_interrupted() -> void:
	if _state != State.LISTEN or not _current or _interrupted:
		return
	_interrupted = true
	GameState.mark_confession_interrupted(_current.id)


func confession_condition(key: String) -> bool:
	return bool(GameState.current_tasks.get(key, false)) or bool(GameState.completed_repairs.get(key, false))


func choose_answer(index: int) -> void:
	var options := _current.get_verdicts()
	if index < 0 or index >= options.size():
		return
	_chosen_verdict = options[index]
	if _is_day1_visitor(DAY1_FEDOR):
		GameState.day1_routine["fedor_gave_wood"] = index == 0


func _enter_verdict() -> void:
	# A story interruption ends this visit without the unselected verdict's blessing.
	if _interrupted:
		_finish_visit()
		return
	if _is_day1_visitor(DAY1_SILENT):
		_finish_silent_beat()
		return
	_set_state(State.VERDICT)
	if not _start_dialogue("verdict"):
		_after_answer()


func _after_answer() -> void:
	if not _chosen_verdict.get("requires_blessing", true):
		_finish_visit()
		return
	# Observe release in BLESS itself, not just a single state-transition
	# sample that a same-frame advance or focus change could race.
	_bless_waiting_for_release = GameState.day == 1 and _current.id == DAY1_SILENT
	_set_state(State.BLESS)
	_prompt_ui.show_prompt("Удерживайте E · Благословить")


func _update_bless(delta: float) -> void:
	var holding := Input.is_action_pressed("interact")
	if _bless_waiting_for_release:
		if not holding:
			_bless_waiting_for_release = false
		return
	_bless_progress = move_toward(_bless_progress, 1.0 if holding else 0.0, delta / maxf(0.1, bless_hold_time) * (1.0 if holding else 3.0))
	if _bless_progress < 1.0:
		return
	_prompt_ui.hide_all()
	_set_state(State.LEAVE)
	if _current.bless_fails:
		_say_thought("Благословение не ложится…")
		_scare.trigger(self)
		blessing_scare.emit(_current.id)
	else:
		_sound(_cam, BLESS_FABRIC_SFX, 1.0, -13.0)
	await get_tree().create_timer(1.28 if _current.bless_fails else .78, false).timeout
	_finish_visit()


func _finish_visit() -> void:
	_set_state(State.LEAVE)
	if _is_day1_visitor(DAY1_WIDOW):
		_stage_widow_threshold()
		return
	if _current.hold_on_leave and not _asked_question and _start_dialogue("hold"):
		return
	_leave()


func _leave() -> void:
	_set_state(State.LEAVE)
	if GameState.day == 1:
		await _leave_day1()
		return
	if is_instance_valid(_balloon):
		_balloon.queue_free()
	_dialogue_cue = ""
	var vanished := _current.vanish_on_leave or (_current.vanishes_on_look_away and _look_away_time >= 0.25)
	var result := str(_chosen_verdict.get("verdict_key", "heard"))
	if _interrupted:
		result = "interrupted"
	if vanished:
		result = "vanished"
	GameState.record_confession(_current.id, result, int(_chosen_verdict.get("temptation_delta", 0)), int(_chosen_verdict.get("faith_delta", 0)))
	if vanished:
		if not _current.bless_fails:
			Cues.scare(self,.93)
		_reveal_trail()
	else:
		var leaving := silhouette_sprite.duplicate() as Sprite3D
		add_child(leaving)
		_depart(leaving, _current)
	silhouette_sprite.hide()
	if shadow_sprite:
		shadow_sprite.hide()
	_leave_confession_cam(true)
	for ev in _current.get_pause_events():
		if ev.when == "pause":
			_delayed_event(ev, null)
	var index := _visit_index
	_visit_index += 1
	_current = null
	visitor_left.emit(index)
	if _visit_index < _queue.size():
		_set_state(State.PAUSE)
		return
	work_light_pending = false
	_is_running = false
	_queue.clear()
	_set_state(State.IDLE)
	if not task_id.is_empty():
		GameState.complete_task(task_id)
	confession_finished.emit()
	queue_finished.emit()


# ------------------------------------------------------ События
func confession_line(index: int) -> void:
	for ev in _current.get_pause_events():
		if ev.when == "listen" and ev.after_line == index:
			_delayed_event(ev, _current)


func _delayed_event(ev: Dictionary, visitor: ConfessionData) -> void:
	if ev.delay > 0:
		await get_tree().create_timer(ev.delay, false).timeout
	if not visitor or (visitor == _current and _state == State.LISTEN):
		_fire_event(ev)


func _fire_event(ev: Dictionary) -> void:
	match ev.type:
		"steps", "floor_creak":
			var above := Node3D.new()
			add_child(above)
			above.global_position = cam_base_position + Vector3.UP * 4.4
			_sound(above, STEP_SFX if ev.type == "steps" else DOOR_SFX, 0.63, -15.0 if ev.type == "steps" else -10.0)
			get_tree().create_timer(4.0, false).timeout.connect(above.queue_free)
		"candle_out":
			for candle in get_tree().get_nodes_in_group("altar_candles"):
				if candle.lit:
					candle.set_lit(false)
					_sound(candle, CLICK_SFX, 0.6, -18.0)
					break
		"door_slam":
			if _door:
				_door.set_ajar(55.0, 0.35)
				Cues.scare(self,.79)
				_sound(_door, DOOR_SFX, 0.55, -5.0)
		"figure_bench": _show_figure()
		"mitten": _leave_mitten()
		"whisper": _sound(self, WIND_SFX, 0.58, -12.0)
		"candle_flicker":
			for candle in get_tree().get_nodes_in_group("altar_candles"):
				if candle.lit:
					candle.fail_flicker()
	if not str(ev.get("text", "")).is_empty():
		_say_thought(ev.text)


func _show_figure() -> void:
	if not _pause_figure or not _pause_figure.texture:
		return
	var rect := _pause_figure.texture.get_image().get_used_rect()
	rect.size.y = roundi(rect.size.y * 0.58)
	_pause_figure.region_enabled = true
	_pause_figure.region_rect = Rect2(rect)
	_pause_figure.pixel_size = 0.94 / maxf(rect.size.y, 1)
	_pause_figure.global_position = _point("Bench") + Vector3.UP * 0.47
	_pause_figure.modulate.a = 1.0
	_pause_figure.show()
	Cues.scare(self,.82)
	await get_tree().create_timer(3.8, false).timeout
	_pause_figure.hide()


func _leave_mitten() -> void:
	var mitten := preload("res://scenes/props/mitten.tscn").instantiate() as Node3D
	add_child(mitten)
	mitten.global_position = _point("Bench")


func _reveal_trail() -> void:
	var trail := get_node_or_null(wet_trail_path)
	if not trail:
		return
	# По ковру к закрытым дверям притвора; если точка сбоку, повернуть только за скамьями.
	var start := _point(_current.stop_point)
	var end := _point(_current.exit_point)
	var turn := Vector3(start.x, end.y, end.z)
	var length := start.distance_to(turn) + turn.distance_to(end)
	var prints := trail.find_children("Wet_*", "MeshInstance3D", false, false)
	for i in prints.size():
		var distance := length * (i + 0.5) / prints.size()
		var first := distance < start.distance_to(turn)
		var direction := start.direction_to(turn) if first else turn.direction_to(end)
		var pos := start.move_toward(turn, distance) if first else turn.move_toward(end, distance - start.distance_to(turn))
		var blob := prints[i] as MeshInstance3D
		blob.global_position = pos + Vector3.UP * 0.012 + direction.cross(Vector3.UP) * (0.1 if i % 2 else -0.1)
		blob.rotation = Vector3(-PI / 2, atan2(direction.x, direction.z), 0)
		blob.scale = Vector3(0.32, 0.41, 1)
	trail.reveal_progressive(2.2)


# ------------------------------------------------------ Камера и управление
func _input(event: InputEvent) -> void:
	if not _cam or not _cam.current or not _current:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if _cam_swing and _cam_swing.is_running():
			_cam_swing.kill()
		_cam_look.x = wrapf(_cam_look.x - event.relative.x * cam_look_sensitivity * TapePreferences.look, -PI, PI)
		_cam_look.y = clampf(_cam_look.y - event.relative.y * cam_look_sensitivity * TapePreferences.look, -1.38, 1.38)


func _process(delta: float) -> void:
	if GameState.day == 1 and not _seated.is_empty():
		_update_seated_performances(delta)
	if _day1_waiting_for_player and _player_near_queue():
		_resume_day1_queue()
	if not _current:
		return
	match _state:
		State.REQUEST: _update_request()
		State.BLESS: _update_bless(delta)
		State.LISTEN:
			if _current.vanishes_on_look_away:
				_look_away_time = _look_away_time + delta if absf(_cam_look.x) > 1.2 else 0.0
				if _look_away_time >= 0.25:
					_leave()
	if _current and _cam.current:
		_update_cam_transform()


func _enter_confession_cam() -> void:
	var priest := _get_player() as CharacterBody3D
	if priest:
		priest.velocity = Vector3.ZERO
	var current_view := get_viewport().get_camera_3d()
	if current_view and current_view != _cam:
		_visit_view = current_view.global_transform
		_cam.fov = current_view.fov
		_cam.near = current_view.near
		_cam.far = current_view.far
	if GameState.day == 1 and priest:
		var head := priest.get_node_or_null("Head") as Node3D
		# A just-spawned or reloaded phantom camera can still be easing
		# from the gate. Never borrow that stale pose for an altar visit.
		if head and _visit_view.origin.distance_to(head.global_position) > .75:
			_visit_view = head.global_transform
	_set_player_locked(true, false)
	_set_visit_hud(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_cam_look = Vector2.ZERO
	_cam.global_transform = _visit_view
	_cam.reset_physics_interpolation()
	_cam.current = true


func _leave_confession_cam(_keep_view := false) -> void:
	if _cam_swing and _cam_swing.is_running():
		_cam_swing.kill()
	var was_active := _cam.current
	_cam.current = false
	var player := _get_player()
	if player:
		if was_active and player is Node3D:
			player.global_rotation.y = _cam.global_rotation.y
			var head := player.get_node_or_null("Head") as Node3D
			if head:
				head.rotation.x = _cam.global_rotation.x
		var pc := player.get_node_or_null("Camera3D") as Camera3D
		if pc:
			pc.current = true
	_set_player_locked(false, true)
	_set_visit_hud(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _update_cam_transform() -> void:
	var gesture := sin(_bless_progress * PI)
	var pos := _visit_view.origin + cam_bless_offset * gesture
	if _scare.shake_left > 0.0:
		var strength := _scare.shake_strength * _scare.shake_left / maxf(_scare.shake_time, 0.01)
		pos += Vector3(randf_range(-strength, strength), randf_range(-strength, strength), 0)
		_scare.shake_left = maxf(_scare.shake_left - get_process_delta_time(), 0.0)
	var original := _visit_view.basis.get_euler()
	var nod := atan2(cam_bless_look_offset.y, 1.7) * gesture
	_cam.global_position = pos
	_cam.global_rotation = Vector3(clampf(original.x + _cam_look.y + nod, -1.45, 1.45), original.y + _cam_look.x, original.z)

func _set_player_locked(locked: bool, allow_look: bool = true) -> void:
	var player := _get_player()
	if player == null:
		return
	if "can_move" in player:
		player.can_move = not locked
	if player.has_method("set_look_enabled"):
		player.set_look_enabled(allow_look if locked else true)


func _set_visit_hud(active: bool) -> void:
	var player := _get_player()
	if not player:
		return
	if player.has_method("set_interaction_hidden"):
		player.set_interaction_hidden(active)
	if player.get("crosshair"):
		player.crosshair.visible = not active and TapePreferences.aim and not player.is_world_hud_masked()


func _say_thought(text: String, duration: float = 3.0) -> void:
	var player := _get_player()
	if player and player.has_method("show_temp_hint"):
		player.show_temp_hint(text, duration)


func _sound(source: Node3D, path: String, pitch: float, db: float) -> void:
	if not source or not ResourceLoader.exists(path):
		return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = load(path)
	sound.unit_size = 5.0
	sound.pitch_scale = pitch
	sound.volume_db = db
	source.add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()
	if path == WIND_SFX:
		get_tree().create_timer(2.0, false).timeout.connect(sound.queue_free)


## Эмоция прихожанина по ключу из expressions (вызывается из .dialogue: do set_emotion("sad")).
func set_emotion(key: String) -> void:
	if silhouette_sprite is CharacterSprite:
		(silhouette_sprite as CharacterSprite).set_emotion(key)
		return
	set_expression(key)


func set_expression(key: String) -> void:
	if silhouette_sprite is CharacterSprite:
		(silhouette_sprite as CharacterSprite).set_emotion(key)
		return
	if not silhouette_sprite or not _current:
		return
	var tex: Texture2D = _current.expressions.get(key, null)
	if tex:
		silhouette_sprite.texture = tex


# ------------------------------------------------------ Day 1 only
func _is_day1_visitor(id: String) -> bool:
	return GameState.day == 1 and _current != null and _current.id == id


func _apply_performance(sprite: CharacterSprite, data: ConfessionData) -> void:
	var art := data.performance
	sprite.pin_pose_canvas = art != null
	sprite.motion_profile = art.motion_profile if art else preload("res://scenes/characters/profiles/day0_silhouette.tres")
	# The same node stages each visitor. Clear the previous pose first so
	# even an identical default preset name is applied to the new art.
	sprite.pose = ""
	sprite.poses = art.poses if art else {}
	if art:
		sprite.expressions = art.expressions
		sprite.pose = art.default_pose


func _update_seated_performances(delta: float) -> void:
	_seating_clock += delta
	# At most one glance and one fidget in these short, offset spans.
	var span := fposmod(_seating_clock, 7.5)
	for index: int in _seated:
		if _current and index == _visit_index:
			continue
		var person := _seated[index] as CharacterSprite
		if not is_instance_valid(person):
			continue
		var id := _queue[index].id
		var next_pose := person.pose
		if id == DAY1_WIDOW:
			next_pose = "door" if span > 5.8 and span < 6.75 else "waiting"
		elif id == DAY1_BOY:
			next_pose = "fidget" if span > 2.0 and span < 2.8 else "waiting"
		if next_pose != person.pose:
			person.pose = next_pose


## Persistent pose and transient frame sequence share a generation counter.
## New lines and departures invalidate the older sequence without touching items.
func set_pose(key: String) -> void:
	var person := silhouette_sprite as CharacterSprite
	if not _current or not person or not person.poses.has(key):
		return
	_pose_sequence += 1
	_settled_pose = key
	_apply_pose_frame(key)


func _apply_pose_frame(key: String) -> void:
	var person := silhouette_sprite as CharacterSprite
	if not person or not person.poses.has(key):
		return
	person.pose = key
	if _is_day1_visitor(DAY1_FEDOR) and is_instance_valid(_day1_log) and _day1_log.get_parent() == person:
		_sync_visitor_log(person, key in ["offer_2"])


func play_gesture(key: String) -> void:
	if not _current or not DAY1_GESTURES.has(key):
		return
	# A refused log remains physically tucked under the arm; the open-arm
	# bow is for an empty-handed visitor only.
	if key == "man_bow" and is_instance_valid(_day1_log) and _day1_log.get_parent() == silhouette_sprite:
		return
	var beat: Array = DAY1_GESTURES[key]
	_pose_sequence += 1
	var sequence := _pose_sequence
	for frame: String in beat[1]:
		_apply_pose_frame(frame)
		await get_tree().create_timer(float(beat[0]), false).timeout
		if sequence != _pose_sequence:
			return
	_apply_pose_frame(_settled_pose)


func widow_sob() -> void:
	if _is_day1_visitor(DAY1_WIDOW):
		set_pose("veil")
		_sound(silhouette_sprite, BREATH_FOLEY, 1.26, -25.0)


func _settle_camera_towards(target: Vector3, seconds: float) -> void:
	if not _cam.current:
		return
	if _cam_swing and _cam_swing.is_running():
		_cam_swing.kill()
	var origin := _visit_view.origin
	var direction := (target - origin).normalized()
	if direction.is_zero_approx() or absf(direction.y) > 0.95:
		return
	var aimed := Basis.looking_at(direction).get_euler()
	var base := _visit_view.basis.get_euler()
	var final_yaw := _cam_look.x + angle_difference(base.y + _cam_look.x, aimed.y)
	var angle := Vector2(final_yaw, aimed.x - base.x)
	_cam_swing = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_cam_swing.tween_property(self, "_cam_look", angle, seconds)


func _attach_visitor_log(person: Sprite3D) -> void:
	if not is_instance_valid(_day1_log):
		var yard := get_tree().get_first_node_in_group("day1_yard_art")
		if not yard:
			var root := get_tree().get_first_node_in_group("player")
			var world := root.get_parent() if root else null
			yard = world.get_node_or_null(preload("res://scripts/world_scene_stream.gd").SHARED_YARD_NODE) if world else null
		if not yard or not yard.has_method("make_held_item"):
			push_error("Day 1 confession needs the existing Day 1 yard log model.")
			return
		_day1_log = yard.make_held_item(&"LogConfession")
		_day1_log.name = "FedorLog"
		_day1_log.set_script(DAY1_PLACEMENT)
		_day1_log.queue = self
		person.add_child(_day1_log)
	else:
		if _day1_log.get_parent() != person:
			_day1_log.reparent(person, false)
	_sync_visitor_log(person, false)


func _sync_visitor_log(person: CharacterSprite, presenting: bool) -> void:
	var waist := person.height * (person.visible_part - (0.5 if presenting else 0.43))
	_day1_log.position = Vector3(-.15 if presenting else -.22, maxf(waist, .075), .18 if presenting else .105)
	_day1_log.rotation = Vector3(0., .96 if presenting else .16, .26 if presenting else -.18)
	_day1_log.scale = Vector3.ONE * 0.89


func _log_destination() -> Vector3:
	# The marked spot is just beside the lectern, clear of its collision.
	return _point("StoolPlace") + Vector3(-0.15, 0.105, -0.55)


func _log_is_with_visitor() -> bool:
	return _is_day1_visitor(DAY1_FEDOR) and (not is_instance_valid(_day1_log) \
			or _day1_log.get_parent() == silhouette_sprite)


func _can_take_fedor_log() -> bool:
	var player := _get_player()
	return _log_is_with_visitor() and is_instance_valid(player) and player.hands_available()


func _take_fedor_log() -> bool:
	if not _can_take_fedor_log():
		return false
	if not is_instance_valid(_day1_log):
		_attach_visitor_log(silhouette_sprite)
	# Transfer the same node only after the player accepts it. A rejected
	# first offer leaves the prop on the visitor and the request retriable.
	if not is_instance_valid(_day1_log) or not _get_player().give_new_item(_day1_log):
		return false
	_day1_log.rotation = Vector3(0.0, -0.15, 0.48)
	_day1_log.position = Vector3(0.04, -0.07, -0.11)
	set_pose("waiting")
	_sound(silhouette_sprite, BLESS_FABRIC_SFX, 1.15, -19.0)
	_log_marker = MeshInstance3D.new()
	_log_marker.name = "LogPlacement"
	var ring := TorusMesh.new()
	ring.inner_radius = 0.23
	ring.outer_radius = 0.245
	ring.rings = 20
	ring.ring_segments = 10
	var matte := StandardMaterial3D.new()
	matte.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	matte.albedo_color = Color("#b58954")
	ring.material = matte
	_log_marker.mesh = ring
	add_child(_log_marker)
	_log_marker.global_position = _log_destination() - Vector3.UP * 0.105
	return true


func can_place_fedor_log(player: Node3D) -> bool:
	return _is_day1_visitor(DAY1_FEDOR) and is_request_active("log") and player.global_position.distance_to(_log_destination()) < 1.50


func place_fedor_log(log_item: Node3D) -> void:
	if not is_request_active("log") or _observed.has("log") or log_item != _day1_log:
		return
	log_item.reparent(self, false)
	log_item.global_position = _log_destination()
	log_item.rotation = Vector3(0.14, 0.72, -0.16)
	log_item.scale = Vector3.ONE * 0.91
	if is_instance_valid(_log_marker):
		_log_marker.queue_free()
		_log_marker = null
	_sound(log_item, "res://assets/audio/foley_b/branch_lift.ogg", 0.88, -11.0)
	_observed.log = true
	_fulfilled = true
	request_returned.emit.call_deferred()


func _deliver_request_water() -> void:
	var player := _get_player()
	if _is_day1_visitor(DAY1_BOY):
		var glass := player.get("held_item") as RigidBody3D
		if not player.hand_item_to(glass, silhouette_sprite):
			return
		_boy_glass = glass
		_boy_glass.position = Vector3(.105, .686, .085)
		_boy_glass.rotation = Vector3.ZERO
		set_pose("reach_2")
		_sound(silhouette_sprite, BLESS_FABRIC_SFX, 1.28, -21.0)
	else:
		player.consume_held_item()
		_sound(self, CLICK_SFX, 1.45, -18.0)
	_observed.water = true


func boy_set_down_glass() -> void:
	if not _is_day1_visitor(DAY1_BOY) or not is_instance_valid(_boy_glass):
		return
	# Hands already hold the glass throughout this brief beat. The same
	# physical glass moves to the desk after the handoff, no duplicated prop.
	await get_tree().create_timer(0.72, false).timeout
	if not _is_day1_visitor(DAY1_BOY) or not is_instance_valid(_boy_glass):
		return
	set_pose("reach_1")
	await get_tree().create_timer(0.125, false).timeout
	_boy_glass.reparent(self, true)
	var desk_candle := get_node_or_null("Свеча на аналое") as Node3D
	var target := desk_candle.global_position + Vector3(-0.31, 0.071, 0.015) if desk_candle else global_position + Vector3.UP * 1.18
	var put := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	put.tween_property(_boy_glass, "global_position", target, 0.50)
	await put.finished
	_sound(_boy_glass, GLASS_FOLEY, 1.2, -16.0)
	set_pose("down")


func _stage_widow_threshold() -> void:
	set_pose("waiting")
	var target := _point("Vestibule")
	var duration := silhouette_sprite.global_position.distance_to(target) / _current.walk_speed
	_walk(silhouette_sprite, target, duration, true)
	_settle_camera_towards(target + Vector3.UP * 1.15, 0.92)
	await get_tree().create_timer(duration, false).timeout
	_open_for_passage()
	if not _start_dialogue("threshold"):
		_finish_widow_at_door()


func _finish_widow_at_door() -> void:
	_leave()


func _start_votive_crackle(slot: Node3D) -> void:
	if _votive_crackle:
		_votive_crackle.queue_free()
	var fire := CANDLE_FOLEY.duplicate() as AudioStreamOggVorbis
	fire.loop = true
	_votive_crackle = AudioStreamPlayer3D.new()
	_votive_crackle.name = "VotiveFoley"
	_votive_crackle.stream = fire
	_votive_crackle.volume_db = -38.0
	_votive_crackle.unit_size = 1.6
	_votive_crackle.max_distance = 14.0
	slot.add_child(_votive_crackle)
	_votive_crackle.position.y = 0.28
	_votive_crackle.play()


func _begin_silent_nave() -> void:
	_scare_via_look = false
	if is_instance_valid(_votive_crackle):
		var candle_hush := create_tween()
		candle_hush.tween_property(_votive_crackle, "volume_db", -66.0, 0.44)
	if _wind:
		var original_db := _wind.volume_db
		var hush := create_tween().set_trans(Tween.TRANS_SINE)
		hush.tween_property(_wind, "volume_db", original_db - 30.0, 0.35)
		hush.tween_callback(func():
			_wind.stream_paused = true
			_wind.volume_db = original_db
		)
	var seated := _seated.get(_visit_index) as Node3D
	if seated:
		_settle_camera_towards(seated.global_position + Vector3.UP * 0.45, 0.72)
		await get_tree().create_timer(0.69, false).timeout
		if _is_day1_visitor(DAY1_SILENT):
			_settle_camera_towards(_point(_current.stop_point) + Vector3.UP * 1.39, 2.3)


func _finish_silent_beat() -> void:
	if not _is_day1_visitor(DAY1_SILENT) or _state == State.LEAVE:
		return
	_set_state(State.LEAVE)
	# Deliberately stationary torso and feet. Only the head pixels move.
	for key in ["tilt_1", "tilt_2", "tilt_3"]:
		set_pose(key)
		await get_tree().create_timer(.25 if key != "tilt_3" else .48, false).timeout
	_sound(silhouette_sprite, SLOW_CREAK, 1.28, -21.0)
	await get_tree().create_timer(.22, false).timeout
	var rear := Node3D.new()
	rear.name = "SilentDroppedObject"
	add_child(rear)
	# The drop belongs to the altar side behind the lectern, not the
	# camera. A pre-emptive turn cannot put it behind the far wall.
	rear.global_position = cam_base_position + Vector3(-1.25, -1.38, -1.42)
	_qa_mark("silent-drop")
	_sound(rear, FALLEN_PROP_FOLEY, 1.12, -16.0)
	get_tree().create_timer(3.5, false).timeout.connect(rear.queue_free)
	var original := silhouette_sprite.global_position
	var away_for := 0.0
	var returned_for := 0.0
	var brought_near := false
	var original_scale := silhouette_sprite.scale
	var close_light: SpotLight3D
	var clock := get_tree().create_timer(4.5, false)
	while clock.time_left > 0.0:
		var face := silhouette_sprite.global_position + Vector3.UP * (1.46 if brought_near else 1.51)
		var gaze := -_cam.global_basis.z.normalized()
		var bearing := _cam.global_position.direction_to(face)
		if not brought_near:
			if gaze.dot(bearing) < .22 and not _cam.is_position_in_frustum(face):
				away_for += get_process_delta_time()
				if away_for >= .19:
					var flat := Vector3(original.x - _cam.global_position.x, 0.0, original.z - _cam.global_position.z).normalized()
					var gap := minf(1.08, Vector2(original.x - _cam.global_position.x, original.z - _cam.global_position.z).length())
					var near := _cam.global_position + flat * gap
					near.y = original.y
					silhouette_sprite.global_position = near
					silhouette_sprite.reset_physics_interpolation()
					set_pose("distorted_close")
					silhouette_sprite.scale = original_scale * Vector3(1.11, 1.08, 1.0)
					_qa_mark("silent-distorted-pose")
					brought_near = true
					_qa_mark("silent-close-position")
			else:
				away_for = 0.0
		elif _cam.is_position_in_frustum(face) and gaze.dot(bearing) >= .78:
			returned_for += get_process_delta_time()
			if returned_for >= .13 and not is_instance_valid(close_light):
				close_light = _silent_backlight(silhouette_sprite.global_position)
			if returned_for >= .53:
				_scare_via_look = true
				break
		else:
			returned_for = 0.0
		await get_tree().process_frame

	var player := _get_player()
	var cover := player.get("fade_rect") as ColorRect if player else null
	var old_alpha := cover.color.a if cover else 0.0
	var old_visible := cover.visible if cover else false
	var light := get_node_or_null("%Свет свечей") as Light3D
	var desk_candle := get_node_or_null("Свеча на аналое")
	if _scare_via_look:
		_qa_mark("silent-visible-accent")
		_scare_accent_count += 1
		_scare.shake_left = _scare.shake_time
		_sound(silhouette_sprite, "res://assets/audio/story_a/altar_demon.wav", .91, -8.0)
		blessing_scare.emit(_current.id)
		if cover:
			cover.show()
			var blink := create_tween()
			blink.tween_property(cover, "color:a", 1.0, .10)
			await blink.finished
	else:
		_qa_mark("silent-quiet-fallback")
		# If the player never looked back, the desk candle gutters and the
		# visitor is gone. No loud demon accent and no forced black frame.
		if light:
			var gutter := create_tween().set_trans(Tween.TRANS_SINE)
			gutter.tween_property(light, "light_energy", light.light_energy * .36, .15)
			gutter.tween_property(light, "light_energy", 0.0, .30)
			await gutter.finished
		else:
			await get_tree().create_timer(.45, false).timeout
	if light:
		light.light_energy = 0.0
	if desk_candle:
		desk_candle.set_lit(false)
	silhouette_sprite.hide()
	silhouette_sprite.scale = original_scale
	if is_instance_valid(close_light):
		close_light.queue_free()
	_qa_mark("silent-vanished")
	_open_for_passage()
	if is_instance_valid(_door) and _door.has_method("rock_open_leaves"):
		_door.rock_open_leaves()
		_qa_mark("silent-door-settles")
		_sound(_door, "res://assets/audio/foley_b/door_window_creak.ogg", .83, -20.0)
	await get_tree().create_timer(.19, false).timeout
	if cover and _scare_via_look:
		var uncover := create_tween()
		uncover.tween_property(cover, "color:a", old_alpha, .27)
		await uncover.finished
		cover.visible = old_visible
	if _wind:
		_wind.stream_paused = false
	if is_instance_valid(_votive_crackle):
		var recovered := create_tween()
		recovered.tween_property(_votive_crackle, "volume_db", -38.0, 1.1)
	if not _start_dialogue("aftermath"):
		_leave()


func _silent_backlight(feet: Vector3) -> SpotLight3D:
	# A small pool from the passage side, behind the figure. Avoid global
	# exposure, bloom, strobe or an extra shadow-map pass on mobile.
	var backing := Vector3(feet.x - _cam.global_position.x, 0, feet.z - _cam.global_position.z).normalized()
	var side := backing.cross(Vector3.UP)
	var accent := SpotLight3D.new()
	accent.name = "SilentPassageSpill"
	accent.light_color = Color(.84, .79, .68)
	accent.light_energy = 0.0
	accent.spot_range = 3.3
	accent.spot_angle = 47.0
	accent.spot_attenuation = 1.4
	accent.shadow_enabled = false
	add_child(accent)
	accent.global_position = feet + backing * 1.43 + side * .52 + Vector3.UP * 2.06
	accent.look_at(feet + backing * .35 - side * .36 + Vector3.UP * .07)
	var breathe := accent.create_tween().set_trans(Tween.TRANS_SINE)
	breathe.tween_property(accent, "light_energy", .36, .18)
	breathe.tween_property(accent, "light_energy", .09, .36)
	_qa_mark("silent-passage-spill")
	return accent


func _leave_day1() -> void:
	_pose_sequence += 1
	var departed := _current
	if departed.id != DAY1_SILENT:
		if departed.id == DAY1_FEDOR and _chosen_verdict.get("verdict_key", "") == "shelter":
			set_pose("shame")
		elif departed.id != DAY1_FEDOR:
			set_pose("waiting" if departed.id == DAY1_WIDOW else "relief")
		# Keep the stage playable while they walk, but don't summon the next
		# until the previous visitor is actually beyond the door.
		_leave_confession_cam(true)
		if departed.id == DAY1_BOY:
			var bench := _point("Bench")
			var beside := Vector3(_point("Stop").x + walk_lane_offset, 0.02, bench.z)
			var until_bench := silhouette_sprite.global_position.distance_to(beside) / departed.walk_speed
			_walk(silhouette_sprite, beside, until_bench, true)
			await get_tree().create_timer(until_bench, false).timeout
			_day1_mitten = preload("res://scenes/props/mitten.tscn").instantiate() as Node3D
			_day1_mitten.name = "BoyMitten"
			add_child(_day1_mitten)
			_day1_mitten.global_position = bench
			_sound(_day1_mitten, BLESS_FABRIC_SFX, 1.32, -22.0)
		var out := _point("Exit")
		var walking := silhouette_sprite.global_position.distance_to(out) / departed.walk_speed
		_open_for_passage()
		_walk(silhouette_sprite, out, walking, true)
		await get_tree().create_timer(walking + 0.04, false).timeout
		if departed.id == DAY1_FEDOR and is_instance_valid(_day1_log) and _day1_log.get_parent() == silhouette_sprite:
			_day1_log.hide()
			_day1_log.queue_free()
			_day1_log = null
	silhouette_sprite.hide()
	if shadow_sprite:
		shadow_sprite.hide()
	if _cam.current:
		_leave_confession_cam(true)
	var result := "vanished" if departed.id == DAY1_SILENT else str(_chosen_verdict.get("verdict_key", "heard"))
	GameState.record_confession(departed.id, result, int(_chosen_verdict.get("temptation_delta", 0)), int(_chosen_verdict.get("faith_delta", 0)))
	var index := _visit_index
	_visit_index += 1
	_current = null
	visitor_left.emit(index)
	if _visit_index < _queue.size():
		_set_state(State.PAUSE)
		await get_tree().create_timer(2.4 if departed.id == DAY1_BOY else 0.68, false).timeout
		if _is_running:
			if _player_near_queue():
				_call_visitor()
			else:
				_day1_waiting_for_player = true
				_prompt_ui.show_prompt("Вернитесь к аналою: следующий прихожанин ждёт")
		return
	_open_for_passage()
	work_light_pending = false
	_is_running = false
	_queue.clear()
	_set_state(State.IDLE)
	confession_finished.emit()
	queue_finished.emit()



func _player_near_queue() -> bool:
	var player := _get_player() as Node3D
	return player != null and player.global_position.distance_to(cam_base_position) <= 4.0


func _resume_day1_queue() -> void:
	if not _day1_waiting_for_player or not _player_near_queue():
		return
	_day1_waiting_for_player = false
	_prompt_ui.hide_all()
	_call_visitor()


func _qa_mark(label: String) -> void:
	if OS.get_environment("XMAS_QA_CAPTURE") == "1":
		print("QA_MARK ", Engine.get_process_frames(), " ", label)
