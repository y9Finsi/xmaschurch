extends Node

## Real main-game evening entry (actual lectern, Dialogue Manager and props).
## godot --headless --audio-driver Dummy --path . res://tools/smoke_day1.tscn
## The four runs intentionally cross both independent Fedor choices.

const State = preload("res://scenes/events/confession/confessional.gd").State
const SMOKE_IDS := ["day1_01_oldwoman", "day1_02_man", "day1_03_boy", "day1_06_silent"]
const CHURCH := "res://main.tscn"

@export var standalone := true
var church: Node
var queue: Node
var player: Node
var fails: Array[String] = []
var _accept_log := false
var _offer_wood := false
var _accept_water := false
var _turn := false
var _candle_slot := 1
var _started: Array[String] = []
var _arrived: Array[int] = []
var _left: Array[int] = []
var _scares: Array[String] = []
var _finished := 0
var _completed_requests: Array[String] = []
var _said: Array[String] = []
var _last_line := ""
var _dialogue_owner: int = -1
var _visible_id := ""
var _look_state := 0
var _finished_door_open := false
var _saw_reach := false
var _saw_steady_silent := false
var _wrong_request_tested := false
var _exercise_occupied_offer := ""
var _offer_occupant: Node3D


func _ready() -> void:
	if not standalone:
		return
	var args := OS.get_cmdline_user_args()
	var capture := OS.get_environment("XMAS_QA_CAPTURE") == "1"
	Engine.time_scale = 1.0 if capture else 7.0
	var cases: Array = [[true, true]] if capture else [[false, false], [false, true], [true, false], [true, true]]
	if not capture and args.has("occupied-log"):
		cases = [[true, false], [true, true]]
	for options: Array in cases:
		_accept_log = options[0]
		_offer_wood = options[1]
		_accept_water = _accept_log != _offer_wood
		_turn = _accept_log and _offer_wood and not args.has("silent-no-turn")
		_candle_slot = 2 if _offer_wood else 1
		if args.has("occupied-log") and _accept_log:
			_exercise_occupied_offer = "scripted" if _offer_wood else "ordinary"
		await _run()
		if is_instance_valid(church):
			church.queue_free()
			await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree(), true)
		if not fails.is_empty():
			break
	print("SMOKE_RESULT fails=", fails.size(), " results=", GameState.confession_results, " routine=", GameState.day1_routine)
	get_tree().quit(1 if not fails.is_empty() else 0)


func _expect(ok: bool, failure: String) -> void:
	if not ok and failure not in fails:
		fails.append(failure)
		print("FAIL: ", failure)


func _reset_trace() -> void:
	_started.clear()
	_arrived.clear()
	_left.clear()
	_scares.clear()
	_finished = 0
	_completed_requests.clear()
	_said.clear()
	_last_line = ""
	_dialogue_owner = -1
	_visible_id = ""
	_look_state = 0
	_finished_door_open = false
	_saw_reach = false
	_saw_steady_silent = false
	_wrong_request_tested = false
	_offer_occupant = null


func _run() -> void:
	_reset_trace()
	if standalone:
		GameState.reset_game()
		GameState.day = 1
		GameState._load_tasks_for_day(1)
		GameState.day1_routine["schedule_read"] = true
		GameState.day1_routine["morning_step"] = "ready"
		GameState.phase = GameState.Phase.EVENING
		GameState.skip_day_spawn = true
		church = load(CHURCH).instantiate()
		add_child(church)
		await get_tree().process_frame
		await get_tree().physics_frame
	queue = church.get_node_or_null("Храм/Мебель/Аналой")
	player = church.get_node_or_null("Игрок")
	_expect(queue != null and player != null, "main entry has no playable queue")
	if not fails.is_empty():
		return
	_observe()
	var point := queue.global_position as Vector3
	# In front of the actual nave desk, not a fabricated queue instance.
	_put_player(Vector3(point.x - 1.25, 0.04, point.z + 0.13), point + Vector3.UP)
	_expect(queue.get_prompt().contains("исповед"), "lectern interaction is missing")
	_expect(queue._seated.size() == 4, "visitors are not staged in view before the player starts")
	_expect(not queue.can_ring(), "Day 1 still requires a manual hand bell")
	if queue._seated.size() == 4:
		var still := queue._seated[3] as CharacterSprite
		_saw_steady_silent = still.animation == "none" and still.pose == "head_down"
		var fedor := queue._seated[1] as CharacterSprite
		_expect(fedor.get_node_or_null("FedorLog") == queue._day1_log, "Fedor has no visible log while seated")
	player._call_interact(queue)
	var deadline := get_tree().create_timer(190.0, false)
	while _finished == 0 and deadline.time_left > 0.0 and fails.is_empty():
		_tick(queue.get_state())
		await get_tree().process_frame
	_expect(_finished == 1, "confession queue timed out in state %s, visit %s" % [queue.get_state(), queue._visit_index])
	if not fails.is_empty():
		return
	await get_tree().create_timer(4.0, false).timeout
	_check_finish()
	print("DAY1_CASE log=", _accept_log, " wood=", _offer_wood, " water=", _accept_water, " turn=", _turn,
		" requests=", _completed_requests, " candle=", _candle_slot, " fails=", fails.size())


func _observe() -> void:
	queue.visitor_changed.connect(func(data: ConfessionData): _started.append(data.id))
	queue.visitor_arrived.connect(func(index: int): _arrived.append(index))
	queue.visitor_left.connect(func(index: int): _left.append(index))
	queue.blessing_scare.connect(func(id: String): _scares.append(id))
	queue.queue_finished.connect(func():
		_finished += 1
		_finished_door_open = queue._door.is_open
	)


func _tick(st: int) -> void:
	match st:
		State.REQUEST:
			_request()
			return
		State.BLESS:
			_expect(false, "obsolete blessing gate is still reachable on Day 1")
			return
		State.LEAVE:
			_maybe_look()
	var balloon := queue.get("_balloon") as ConfessionBalloon
	if not is_instance_valid(balloon):
		_last_line = ""
		_dialogue_owner = -1
		return
	var line := balloon.dialogue_line
	if line == null:
		return
	if _dialogue_owner != balloon.get_instance_id():
		_last_line = ""
		_visible_id = ""
		_dialogue_owner = balloon.get_instance_id()
	if _visible_id != line.id:
		_visible_id = line.id
		if not line.text.is_empty():
			_said.append(line.text)
	if _last_line == line.id:
		return
	if line.responses.size() > 0 and balloon.responses_menu.is_visible_in_tree():
		_last_line = line.id
		var index := 0
		if line.responses[0].text.begins_with("Принять полено"):
			index = 0 if _accept_log else 1
			if index == 0 and not _exercise_occupied_offer.is_empty():
				_offer_occupant = queue.get_node_or_null("%Стакан воды") as Node3D
				var occupied: bool = player.hold_item(_offer_occupant) if _exercise_occupied_offer == "ordinary" \
						else player.claim_scripted_hands(_offer_occupant)
				_expect(occupied, "test must occupy the real player hand before accepting Fedor's offer")
		elif line.responses[0].text.begins_with("Возьми дрова"):
			index = 0 if _offer_wood else 1
		elif line.responses[0].text.begins_with("Принести воды"):
			index = 0 if _accept_water else 1
		balloon._on_responses_menu_response_selected(line.responses[index])
	elif balloon.is_waiting_for_input:
		_last_line = line.id
		balloon._advance_from_input()


func _request() -> void:
	var kind: String = queue._request.get("kind", "")
	if kind in _completed_requests:
		return
	match kind:
		"candle":
			if not _wrong_request_tested:
				var desk := queue.get_node("Свеча на аналое")
				_expect(desk.get_prompt().is_empty(), "wrong candle can satisfy the widow")
				desk.interact()
				queue.interact()
				_expect(queue.is_request_active("candle"), "request passed without lighting a votive")
				_wrong_request_tested = true
			var slot := queue.get_node("%Свеча слева" if _candle_slot == 1 else "%Свеча справа")
			_put_player(slot.global_position + Vector3(0.6, -0.88, 0.3), slot.global_position)
			_expect(not slot.get_prompt().is_empty(), "selected votive is not interactable")
			player._call_interact(slot)
			_expect(slot.lit and int(GameState.day1_routine.get("day1_widow_candle", 0)) == _candle_slot, "votive location was not stored")
			_return_to_lectern()
			_completed_requests.append(kind)
		"log":
			_expect(_accept_log, "the log was given after refusal")
			var log_item: Node3D = queue._day1_log
			if is_instance_valid(_offer_occupant):
				_expect(is_instance_valid(log_item) and log_item.get_parent() == queue.silhouette_sprite \
						and not is_instance_valid(queue._log_marker), "rejected Fedor offer leaves exactly one original log with Fedor and no marker")
				if _exercise_occupied_offer == "ordinary":
					_expect(player.held_item == _offer_occupant, "refused offer must not discard the ordinary item")
					player.drop_held_item()
				else:
					_expect(player.has_scripted_hands() and not is_instance_valid(player.held_item), "refused offer must not evict scripted occupancy")
					player.release_scripted_hands(_offer_occupant)
				var at := queue.global_position as Vector3
				_put_player(Vector3(at.x - 1.25, 0.04, at.z + 0.13), at + Vector3.UP)
				_expect(queue.get_prompt().contains("Взять полено"), "free hands expose a visible retry through the lectern")
				player._call_interact(queue)
				_expect(queue._day1_log == log_item and not player.hold_item(_offer_occupant), "retry takes the original log and protects placement-only custody")
				print("DAY1_FEDOR_HANDS scenario=", _exercise_occupied_offer, " retry_log=", queue._day1_log == log_item)
				_offer_occupant = null
			_expect(is_instance_valid(log_item) and log_item == player.held_item and log_item.get_parent() == player.hand_slot,
				"accepted log does not exist in exactly one place (the player hand)")
			_expect(not GameState.day1_routine.has("fedor_gave_wood"), "taking the log incorrectly decided the firewood branch")
			if not is_instance_valid(log_item):
				return
			var mark: Vector3 = queue._log_destination()
			_put_player(mark + Vector3(0.4, -0.07, -0.5), mark)
			_expect(log_item.can_place(player), "marked placement will not let the player put the log down")
			player.drop_held_item()
			_expect(not is_instance_valid(player.held_item) and log_item.get_parent() == queue, "placing the log did not free the hand")
			_completed_requests.append(kind)
		"water":
			_expect(_accept_water, "water interaction started after refusal")
			var glass: Node3D = queue.get_node_or_null("%Стакан воды")
			_expect(is_instance_valid(glass), "kitchen has no playable glass")
			if not glass:
				return
			var at := glass.global_position
			_put_player(at + Vector3(0.0, -0.84, 0.7), at)
			_expect(not glass.get_prompt().is_empty() and glass.has_node("Water"), "kitchen glass is not interactive water")
			player._call_interact(glass)
			_expect(player.held_item == glass, "the player did not physically collect the glass")
			_return_to_lectern()
			_saw_reach = queue._boy_glass == glass and glass.get_parent() == queue.silhouette_sprite
			_expect(not is_instance_valid(player.held_item) and _saw_reach, "glass did not transfer to the boy")
			_completed_requests.append(kind)
		_:
			_expect(false, "unexpected physical request: " + kind)


func _return_to_lectern() -> void:
	var at := queue.global_position as Vector3
	_put_player(Vector3(at.x - 1.25, 0.04, at.z + 0.13), at + Vector3.UP)
	_expect(not queue.get_prompt().is_empty(), "no continuation prompt for finished request")
	player._call_interact(queue)


func _put_player(position: Vector3, target: Vector3) -> void:
	player.global_position = position
	player.velocity = Vector3.ZERO
	var head := player.get_node("Head") as Node3D
	var aim := (target - head.global_position).normalized()
	if aim.length_squared() > 0.0:
		player.global_rotation.y = atan2(-aim.x, -aim.z)
		head.rotation.x = asin(aim.y)
	player.reset_physics_interpolation()


func _maybe_look() -> void:
	if not _turn or not queue._current or queue._current.id != "day1_06_silent":
		return
	if _look_state == 0 and is_instance_valid(queue.find_child("SilentDroppedObject", false, false)):
		var original: Vector2 = queue._cam_look
		queue._cam_look.x += PI
		_look_state = 1
		get_tree().create_timer(0.48, false).timeout.connect(func(): queue._cam_look = original)


func _check_finish() -> void:
	_expect(_started == SMOKE_IDS and _arrived == [0, 1, 2, 3] and _left == [0, 1, 2, 3], "wrong visit order or duplicate visitor")
	_expect(_scares == (["day1_06_silent"] if _turn else []) and queue._scare_accent_count == int(_turn), "loud Silent accent only plays after a visible return")
	_expect(queue._scare_via_look == _turn, "look/fallback branch was not reached as requested")
	_expect(_saw_steady_silent, "silent silhouette moved while seated")
	_expect(_finished_door_open and not queue.work_light_pending, "door or obsolete light gate still blocks queue finish")
	_expect(not queue.get_prompt().contains("свет"), "manual light prompt remains")
	_expect(GameState.phase == GameState.Phase.NIGHT and GameState.day1_routine.get("confession_queue", false), "journal or night transition did not resolve")
	_expect(GameState.day1_routine.get("fedor_gave_wood", null) == _offer_wood, "wood remains tied to accepting the log")
	_expect(GameState.confession_results.get("day1_06_silent", "") == "vanished", "silent visitor result is not persisted")
	_expect(not queue.silhouette_sprite.visible, "last figure remained visible")
	_expect(is_instance_valid(queue._day1_mitten) and queue._day1_mitten.visible, "boy's mitten did not stay on the bench")
	var slot := queue.get_node("%Свеча слева" if _candle_slot == 1 else "%Свеча справа")
	_expect(slot.lit and not queue.get_node("Свеча на аналое").lit, "blackout killed the widow's flame or missed the work candle")
	_expect(not is_instance_valid(player.held_item), "the queue left an item in the protagonist's hands")
	_expect(("log" in _completed_requests) == _accept_log and ("water" in _completed_requests) == _accept_water, "optional branch did not match the chosen physical requests")
	if _accept_water:
		_expect(_saw_reach and is_instance_valid(queue._boy_glass) and queue._boy_glass.get_parent() == queue, "delivered glass does not rest on the lectern")
	else:
		_expect(not is_instance_valid(queue._boy_glass), "refusing water created a glass")
	_expect(_said.has("Пойду я. Вдруг он уже дома.") and _said.has("Я пришёл, потому что вчера слышал, как мама плакала."), "the revised authored dialogue was not played")
	if _offer_wood:
		_expect(_said.has("Да как же я… Это ж ваши дрова, отче."), "wood reply did not reach the matching performance")
	else:
		_expect(_said.has("Да… Правы вы, батюшка. Чо уж теперь делать…"), "refusal did not reach the matching performance")
