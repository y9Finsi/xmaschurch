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
const DAY1_SILENT := "day1_06_silent"
const CONDITIONS := {"candle": "lit", "stool": "moved", "water": "delivered", "door": "closed"}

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
		if _needs_water() and _holds_water():
			return "[E] Подать воду"
		if _condition_met():
			return "[E] Продолжить исповедь"
		return "" if _request.required else "[E] Продолжить без помощи"
	if _is_running or not has_pending_confessions():
		return ""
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
		_return_to_dialogue()
	elif not _is_running:
		_queue = _get_pending_confessions()
		if _queue.is_empty():
			return
		_is_running = true
		_visit_index = 0
		_set_state(State.WAIT_CALL)
		confession_started.emit()
		queue_started.emit()
		_seat_queue()
		_open_for_passage()
		_say_thought("Позвонить в колокольчик, когда буду готов.")


func can_ring() -> bool:
	return _state in [State.WAIT_CALL, State.PAUSE] and _is_phase_allowed() and _visit_index < _queue.size()


func ring_bell() -> void:
	if not can_ring():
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
	if not _current.bell_fails:
		_sound(get_node_or_null("Колокольчик") as Node3D, BELL_SFX, 1.0, -9.0)
	var end := _point(_current.stop_point)
	var start: Vector3
	if _seated.has(_visit_index):
		start = await _rise_and_enter_aisle(_seated[_visit_index])
		_seated.erase(_visit_index)
	else:
		start = _point(_current.entry_point)
	_pose(silhouette_sprite, _current, start)
	var duration := start.distance_to(end) / _current.walk_speed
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
	person.set_meta("seat_feet", seat.stand_position())
	_seated[index] = person


func _rise_and_enter_aisle(person: Sprite3D) -> Vector3:
	var feet: Vector3 = person.get_meta("seat_feet", Vector3(person.global_position.x, 0.02, person.global_position.z - 0.64))
	var aisle := Vector3(signf(feet.x) * aisle_x, feet.y, feet.z)
	var stand := person.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	stand.tween_property(person, "global_position", feet + Vector3.UP * (_current.height * 0.45), 0.52)
	await stand.finished
	person.hide()
	person.queue_free()
	_pose(silhouette_sprite, _current, feet)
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
		person.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		person.global_position = feet
		person.modulate = Color.WHITE
		person.show()
		return
	sprite.texture = data.silhouette_texture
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
		tw.tween_property(sprite, "global_position", near, first)
		tw.tween_property(sprite, "global_position", far, duration - first - last).from(near).set_delay(first)
		tw.tween_property(sprite, "global_position", destination, last).from(far).set_delay(duration - last)
	else:
		tw.tween_property(sprite, "global_position", destination, duration)
	var count := maxi(1, roundi(duration / 0.51))
	var beat := duration / count
	for i in count:
		var delay := i * beat
		tw.tween_callback(_sound.bind(sprite, (STEP_SFX if i % 2 == 0 else "res://assets/audio/foley_b/step_wood_04.ogg"), randf_range(0.96, 1.03), -19.0)).set_delay(delay)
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


func can_use_altar_props() -> bool:
	return is_request_active("stool") and not _condition_met()


func try_light_candle(slot: Node) -> bool:
	if not can_use_candle() or not slot or slot.lit:
		return false
	if _current and _current.candle_fails and not _candle_failed:
		_candle_failed = true
		slot.fail_flicker()
		_sound(slot, CLICK_SFX, 0.75, -20.0)
		return false
	slot.set_lit(true)
	_sound(slot, IGNITE_SFX, 1.15, -13.0)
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
	return _observed.has(_request.kind)


func await_request(index: int) -> void:
	var requests := _current.get_requests()
	_fulfilled = false
	if index < 0 or index >= requests.size():
		return
	_request = requests[index]
	_observed.clear()
	if _request.kind == "water" and _holds_water():
		_get_player().consume_held_item()
		_observed.water = true
		_sound(self, CLICK_SFX, 1.45, -18.0)
	if _condition_met():
		_fulfilled = true
	else:
		_set_state(State.REQUEST)
		_balloon.hide()
		_balloon.will_block_other_input = false
		_leave_confession_cam()
		_update_request()
		await request_returned
		_set_state(State.LISTEN)
		_enter_confession_cam()
		_balloon.will_block_other_input = true
		_balloon.show()
		_prompt_ui.hide_all()
		silhouette_sprite.global_position = _point(_current.stop_point)
	if _fulfilled:
		GameState.apply_deltas(_request.temptation_delta, _request.faith_delta)
		if not _request.action.is_empty():
			_fire_event({"type": _request.action})
	_request = {}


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
	elif _needs_water() and _holds_water():
		prompt = "Вернитесь к аналою и подайте воду"
	elif not _request.required:
		prompt += "  ·  Можно продолжить у аналоя"
	_prompt_ui.show_prompt(prompt)


func _return_to_dialogue() -> void:
	if _needs_water() and _holds_water():
		_get_player().consume_held_item()
		_sound(self, CLICK_SFX, 1.45, -18.0)
		_observed.water = true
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
	# The final disquiet is the full authored 3.6s of silence, not a line
	# to skip through and charge a blessing with a stale button press.
	if GameState.day == 1 and _current.id == DAY1_SILENT and cue == "start":
		_balloon.minimum_silence = 3.6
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
	_chosen_verdict = _current.get_verdicts()[index]


func _enter_verdict() -> void:
	# A story interruption ends this visit without the unselected verdict's blessing.
	if _interrupted:
		_finish_visit()
		return
	if GameState.day == 1 and _current.id == DAY1_SILENT:
		_after_answer()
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
	if _current.hold_on_leave and not _asked_question and _start_dialogue("hold"):
		return
	_leave()


func _leave() -> void:
	_set_state(State.LEAVE)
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
	work_light_pending = GameState.day == 1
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
		_cam_look.x = wrapf(_cam_look.x - event.relative.x * cam_look_sensitivity * TapePreferences.look, -PI, PI)
		_cam_look.y = clampf(_cam_look.y - event.relative.y * cam_look_sensitivity * TapePreferences.look, -1.38, 1.38)


func _process(delta: float) -> void:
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
	_set_player_locked(true, false)
	_set_visit_hud(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_cam_look = Vector2.ZERO
	_cam.global_transform = _visit_view
	_cam.reset_physics_interpolation()
	_cam.current = true


func _leave_confession_cam(_keep_view := false) -> void:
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
