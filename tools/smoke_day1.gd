extends Node

## Прогон Дня 1: сцена храма, четыре прихожанина через Dialogue Manager,
## пропсы у алтаря, просьбы, благословение, исчезновение, ночь.
## Запуск: godot --headless --path . res://tools/smoke_day1.tscn

const State = preload("res://scenes/events/confession/confessional.gd").State

var standalone := true
var church: Node
var queue: Node
var fails: Array[String] = []
var _last_line_id: String = ""
var _last_menu_id: String = ""
var _cur_idx: int = 0
var _stress := false
var _refuse := false
var _light_first := false
var _shot_dir := ""
var _scare_ids: Array[String] = []
var _queue_end_count := 0
var _observing := false
var _probed_busy: Array[int] = []
var _probed_requests: Array[String] = []
var _request_scores: Dictionary = {}
var _checked_requests: Array[String] = []
var _visit_starts: Dictionary = {}
var _visit_leaves: Dictionary = {}
var _last_states: Array[int] = []


func _ready() -> void:
	if not standalone:
		return
	var args := OS.get_cmdline_user_args()
	_stress = args.has("stress-queue")
	_refuse = args.has("refuse")
	if args.size() > 1 and args[0] == "shots":
		_shot_dir = args[1]
	Engine.time_scale = 4.0 if _shot_dir.is_empty() else 1.0
	for light_first in ([false, true] if _stress else [false]):
		_light_first = light_first
		GameState.reset_game()
		GameState.day = 1
		GameState._load_tasks_for_day(1)
		GameState.day1_routine["schedule_read"] = true
		GameState.day1_routine["morning_step"] = "ready"
		GameState.phase = GameState.Phase.EVENING
		GameState.skip_day_spawn = true
		church = load("res://main.tscn").instantiate()
		add_child(church)
		await get_tree().process_frame
		await get_tree().process_frame
		queue = church.get_node_or_null("Храм/Мебель/Аналой")
		if queue == null:
			_fail("нет AltarInteract")
			break
		_check_scene()
		_probed_busy.clear()
		_probed_requests.clear()
		_request_scores.clear()
		_checked_requests.clear()
		if not fails.is_empty():
			break
		await _run()
		if fails.is_empty():
			await _check_night_requirements()
		if _stress and fails.is_empty():
			_check_stress_result()
		church.queue_free()
		await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree(),true)
		if not fails.is_empty():
			break
	_finish()


func _fail(msg: String) -> void:
	fails.append(msg)
	print("FAIL: ", msg)


func _finish() -> void:
	Input.action_release("interact")
	print("SMOKE_RESULT fails=", fails.size(), " results=", GameState.confession_results, " interrupted=", GameState.confession_interrupted, " faith=", GameState.faith, " temptation=", GameState.temptation, " phase=", GameState.get_phase_name())
	for f in fails:
		print("  - ", f)
	get_tree().quit(1 if fails.size() > 0 else 0)


func _check_scene() -> void:
	for id in ["day1_01_oldwoman", "day1_02_man", "day1_03_boy"]:
		var card := load("res://data/confessions/%s.tres" % id) as ConfessionData
		var exported := FileAccess.get_file_as_string("res://data/dialogues/%s.dialogue" % id)
		if ConfessionExporter.build_dialogue_text(card) != exported:
			_fail("расхождение экспорта с карточкой " + id)
	if church.get_node_or_null("Храм/Мебель/Аналой/Screen") != null:
		_fail("Screen всё ещё в сцене")
	var bell: Node = queue.get_node_or_null("Колокольчик")
	var swinging_bell := bell.get_node_or_null("Mesh/Bronze handbell") if bell else null
	if not _contains_visual_mesh(swinging_bell) or not bell.has_node("Col"):
		_fail("Колокольчик без импортированной модели, подвеса или интерактивной коллизии")
	var stool: Node = queue.get_node_or_null("%Табурет")
	var stool_model := stool.get_node_or_null("WoodenChair") if stool else null
	if not _contains_visual_mesh(stool_model) or not stool.has_node("Col"):
		_fail("Табурет без импортированной модели или интерактивной коллизии")
	var glass: Node = queue.get_node_or_null("%Стакан воды")
	if glass == null or glass.get_node_or_null("Glass") == null or glass.get_node_or_null("Water") == null:
		_fail("стакан без мешей")
	for i in range(1, 4):
		var c: Node = queue.get_node_or_null(["%Свеча на аналое", "%Свеча слева", "%Свеча справа"][i - 1])
		if c == null or c.get_node_or_null("Stand") == null or c.get_node_or_null("Candle") == null or c.get_node_or_null("Flame") == null or c.get_node_or_null("Light") == null:
			_fail("подсвечник Candle%d неполный" % i)
	print("scene props ok, fails=", fails.size())



func _contains_visual_mesh(node: Node) -> bool:
	if not node:
		return false
	if node is MeshInstance3D and node.mesh != null:
		return true
	for mesh: MeshInstance3D in node.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null:
			return true
	return false


func _drive(targets: Array, timeout: float = 60.0) -> bool:
	var t := 0.0
	while t < timeout:
		var st: int = queue.get_state()
		if _stress and st in [State.APPROACH, State.GREET, State.LISTEN, State.VERDICT, State.BLESS, State.LEAVE, State.PAUSE]:
			_probe_busy(st)
		if st in targets:
			Input.action_release("interact")
			return true
		_tick(st)
		await get_tree().process_frame
		t += get_process_delta_time()
	Input.action_release("interact")
	_fail("таймаут ожидания состояний %s (сейчас %d, визит %d)" % [str(targets), queue.get_state(), _cur_idx])
	return false


func _tick(st: int) -> void:
	if st == State.REQUEST:
		if _refuse and queue._request.kind in ["stool", "water"]:
			_fail("явный отказ запустил просьбу " + str(queue._request.kind))
		var player = church.get_node("Игрок")
		var request: Dictionary = queue._request
		var before := Vector2i(GameState.faith, GameState.temptation)
		var kind := str(request.kind)
		var probe := _stress and kind not in _probed_requests
		if probe:
			_probed_requests.append(kind)
			_request_scores[kind] = before
			if not queue._condition_met() and not (request.kind == "water" and queue._holds_water()):
				for i in 3:
					queue.interact()
					queue.ring_bell()
				if queue.get_state() != State.REQUEST or Vector2i(GameState.faith, GameState.temptation) != before:
					_fail("повтор E продвинул невыполненную просьбу %s" % request.kind)
		if queue.is_request_active("candle"):
			queue.try_light_candle(queue.get_node("Свеча на аналое"))
		elif queue.is_request_active("water"):
			var glass := church.get_node("Жилое крыло/Кухня/Стол с тостером/Стакан воды")
			if glass.get_prompt().is_empty() and not is_instance_valid(player.held_item):
				_fail("Кухонный стакан мальчика недоступен вечером")
			glass.interact(player)
		elif queue.is_request_active("stool"):
			player.global_position = church.get_node("Исповедь/Точки движения/StoolPlace").global_position + Vector3.RIGHT
			queue.get_node("%Табурет").interact(player)
			player.drop_held_item()
		elif queue.is_request_active("door") and queue._door.is_open:
			queue._door.interact()
		queue.interact()
		if _stress and _request_scores.has(kind) and queue.get_state() == State.LISTEN:
			var start_score: Vector2i = _request_scores[kind]
			_request_scores.erase(kind)
			_checked_requests.append(kind)
			for i in 3:
				queue.interact()
				queue.ring_bell()
			var expected := start_score + Vector2i(request.faith_delta, request.temptation_delta)
			if Vector2i(GameState.faith, GameState.temptation) != expected:
				_fail("награда за просьбу %s не начислена ровно один раз" % kind)
		return
	if st == State.BLESS:
		Input.action_press("interact")
		return
	Input.action_release("interact")
	var b = queue.get("_balloon")
	if b == null or not is_instance_valid(b):
		_last_line_id = ""
		_last_menu_id = ""
		return
	var line = b.dialogue_line
	if line == null:
		return
	if b.responses_menu.is_visible_in_tree() and line.responses.size() > 0:
		if _last_menu_id != line.id:
			_last_menu_id = line.id
			var resp = _pick_response(st, line)
			if resp != null:
				print("  menu pick: ", resp.text)
				b._on_responses_menu_response_selected(resp)
		return
	if b.is_waiting_for_input and line.responses.size() == 0:
		if _last_line_id != line.id:
			_last_line_id = line.id
			b.next(line.next_id)


func _pick_response(st: int, line):
	var responses: Array = line.responses
	if responses.is_empty():
		return null
	# Второй прогон проверяет отказы и альтернативные вердикты.
	if st == State.LISTEN and responses[0].text == "Выслушать":
		return responses[0 if _refuse else 1]
	if _refuse:
		return responses[responses.size() - 1]
	return responses[0]


func _observe_queue() -> void:
	_visit_starts.clear()
	_visit_leaves.clear()
	_scare_ids.clear()
	_queue_end_count = 0
	if _observing:
		return
	_observing = true
	queue.state_changed.connect(func(st: int): _last_states.append(st))
	queue.visitor_changed.connect(func(data: ConfessionData):
		_visit_starts[data.id] = int(_visit_starts.get(data.id, 0)) + 1
	)
	queue.visitor_left.connect(func(index: int):
		_visit_leaves[index] = int(_visit_leaves.get(index, 0)) + 1
	)
	queue.blessing_scare.connect(func(id: String):
		if queue._scare.shake_left <= 0.0:
			_fail("скример не запустил настоящий ScareHelper")
		_scare_ids.append(id)
	)
	queue.queue_finished.connect(func(): _queue_end_count += 1)


func _run() -> void:
	_observing = false
	_observe_queue()
	var previous_results := GameState.confession_results.size()
	var expected: Array[String] = ["day1_01_oldwoman", "day1_02_man", "day1_03_boy", "day1_06_silent"]
	print("--- queue start")
	if bool(GameState.day1_routine.get("confession_queue", false)):
		_fail("исповедь отмечена до запуска очереди")
	queue.interact()
	if not await _drive([State.WAIT_CALL], 5.0):
		return
	var actual: Array[String] = []
	for card: ConfessionData in queue._queue:
		actual.append(card.id)
	if actual != expected:
		_fail("неверный порядок: %s" % [actual])
		return
	if not _shot_dir.is_empty():
		await _free_view_shot("stage3-seats", Vector3(-.20,.08,-3.2), Vector3(.20,1.30,3.10))

	for idx in expected.size():
		_cur_idx = idx
		_last_states.clear()
		_last_line_id = ""
		_last_menu_id = ""
		if idx > 0:
			if not await _drive([State.PAUSE], 5.0):
				return
		var bell_count := _hand_bell_count()
		queue.ring_bell()
		if _stress:
			for i in 3:
				queue.ring_bell()
		if not await _drive([State.APPROACH, State.GREET, State.LISTEN], 8.0):
			return
		print("visitor ", idx, " approach ok ", expected[idx])
		if idx == expected.size() - 1:
			if _hand_bell_count() != bell_count:
				_fail("четвёртый звонок не дал ожидаемый сбой")
			await _silent()
			continue
		if not await _drive([State.LISTEN], 20.0):
			return
		if not await _drive([State.VERDICT], 65.0):
			return
		if not await _drive([State.PAUSE], 60.0):
			return
		var verdict := str(["speak", "shelter", "comfort"][idx]) if _refuse else "forgiven"
		if str(GameState.confession_results.get(expected[idx], "")) != verdict:
			_fail("вердикт %s не %s" % [expected[idx], verdict])
		if bool(GameState.day1_routine.get("confession_queue", false)):
			_fail("журнал уже отметил очередь после %d визитов" % (idx + 1))

	if not await _drive([State.IDLE], 5.0):
		return
	var t := 0.0
	while GameState.phase != GameState.Phase.NIGHT and t < 5.0:
		await get_tree().process_frame
		t += get_process_delta_time()
	if GameState.phase != GameState.Phase.NIGHT:
		_fail("фаза не перешла в NIGHT: %s" % GameState.get_phase_name())
	var new_results := GameState.confession_results.size() - previous_results
	if new_results != 4 or _queue_end_count != 1 or _scare_ids != ["day1_06_silent"]:
		_fail("неверные итоги: визиты=%d queue_finished=%d scare=%s" % [new_results,_queue_end_count,_scare_ids])
	if _visit_starts.size() != 4 or _visit_leaves.size() != 4:
		_fail("нет ровно четырёх уникальных визитов")
	for count in _visit_starts.values() + _visit_leaves.values():
		if count != 1:
			_fail("повторно вызван или завершён посетитель")
	if not bool(GameState.day1_routine.get("confession_queue", false)):
		_fail("не отмечена общая исповедь в журнале")
	if GameState.has_confession("day1_04_woman") or GameState.has_confession("day1_05_knows") or not GameState.confession_interrupted.is_empty():
		_fail("исключённые прихожане повлияли на проход")
	print("queue finished, phase=", GameState.get_phase_name())


func _hand_bell_count() -> int:
	var bell := queue.get_node_or_null("Колокольчик") as Node3D
	if not bell:
		return 0
	var count := 0
	for child in bell.get_children():
		if child is AudioStreamPlayer3D and child.stream and child.stream.resource_path.ends_with("bell_hand.ogg"):
			count += 1
	return count


func _silent() -> void:
	if not await _drive([State.LISTEN], 15.0):
		return
	var before := Vector2i(GameState.faith, GameState.temptation)
	var wait := 0.0
	while wait < 2.5:
		var balloon = queue.get("_balloon")
		if is_instance_valid(balloon) and balloon.dialogue_line and balloon._silence_pending:
			break
		await get_tree().process_frame
		wait += get_process_delta_time()
	var ball := queue.get("_balloon") as ConfessionBalloon
	if not is_instance_valid(ball) or not ball.dialogue_line or ball.dialogue_line.text.strip_edges() != "…" or not is_equal_approx(ball.dialogue_line.time.to_float(), 3.6):
		var info: Array = [wait, queue.get_state()]
		if is_instance_valid(ball) and ball.dialogue_line:
			info.append_array([ball.dialogue_line.text, ball.dialogue_line.time])
		_fail("пропала авторская пауза Молчащего: %s" % [info])
		return
	ball._advance_from_input()
	if queue.get_state() != State.LISTEN or not is_instance_valid(queue.get("_balloon")):
		_fail("пауза Молчащего пропущена кнопкой")
		return
	# Do this before an optional GPU readback, whose wait may run the full
	# timed line in a second native Godot window.
	Input.action_press("interact")
	var press_state: int = queue.get_state()
	var press_seen := Input.is_action_pressed("interact")
	await _shot("stage3-silent-pause")
	var listen_timeout := get_tree().create_timer(7.0, false)
	while is_instance_valid(ball) and not ball.is_waiting_for_input and listen_timeout.time_left > 0.0:
		await get_tree().process_frame
	if not is_instance_valid(ball) or queue.get_state() != State.LISTEN or not ball.is_waiting_for_input:
		_fail("пауза Молчащего не дождалась ручного продолжения")
		Input.action_release("interact")
		return
	ball._advance_from_input()
	while queue.get_state() == State.LISTEN and listen_timeout.time_left > 0.0:
		await get_tree().process_frame
	if queue.get_state() != State.BLESS:
		_fail("Молчащий не дошёл до благословения")
		Input.action_release("interact")
		return
	var at_bless_gate: bool = queue._bless_waiting_for_release
	var at_bless_held := Input.is_action_pressed("interact")
	await get_tree().create_timer(.40, false).timeout
	if queue._bless_progress > .01 or not _scare_ids.is_empty():
		_fail("благословение проглотило E из паузы: press_state=%d press_seen=%s at_bless_gate=%s at_bless_held=%s gate_now=%s held_now=%s progress=%.3f scare=%s" % [
			press_state, press_seen, at_bless_gate, at_bless_held, queue._bless_waiting_for_release,
			Input.is_action_pressed("interact"), queue._bless_progress, _scare_ids])
	Input.action_release("interact")
	await get_tree().create_timer(.12, false).timeout
	if not await _drive([State.LEAVE, State.IDLE], 8.0):
		return
	await _shot("stage3-blessing-scare")
	if not await _drive([State.IDLE], 10.0):
		return
	if str(GameState.confession_results.get("day1_06_silent", "")) != "vanished":
		_fail("Молчащий не записан как vanished")
	if State.VERDICT in _last_states or not queue._chosen_verdict.is_empty():
		_fail("Молчащему выдан обычный вердикт")
	if Vector2i(GameState.faith,GameState.temptation) != before:
		_fail("Молчащий изменил веру или искушение")
	if queue.silhouette_sprite.is_visible_in_tree():
		_fail("фигура Молчащего осталась в кадре после исчезновения")
	await _shot("stage3-silent-empty")
	print("  silent hold/scare/vanish ok")


func _shot(name: String) -> void:
	if _shot_dir.is_empty():
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image:
		print("DAY1_EVENING_SHOT ", name, " ", image.save_jpg(_shot_dir.path_join(name+".jpg"), .87))


func _free_view_shot(name: String, position: Vector3, look: Vector3) -> void:
	var player := church.get_node("Игрок") as CharacterBody3D
	player.global_position = position
	var view := look - (player.global_position + Vector3.UP * 1.7)
	player.rotation.y = atan2(-view.x,-view.z)
	player.get_node("Head").rotation.x = atan2(view.y,Vector2(view.x,view.z).length())
	player.reset_physics_interpolation()
	await get_tree().create_timer(.28, false).timeout
	await _shot(name)


func _probe_busy(st: int) -> void:
	if st in _probed_busy:
		return
	_probed_busy.append(st)
	var i: int = queue._visit_index
	var score := Vector2i(GameState.faith, GameState.temptation)
	for attempt in 3:
		queue.interact() # E at the lectern, not an intentional dialogue response.
		if st != State.PAUSE:
			queue.ring_bell()
	if queue.get_state() != st or queue._visit_index != i or Vector2i(GameState.faith, GameState.temptation) != score:
		_fail("повтор вызова/взаимодействия сменил состояние %d" % st)


func _check_stress_result() -> void:
	for request_kind in ["candle", "stool", "water"]:
		if request_kind not in _probed_requests or request_kind not in _checked_requests:
			_fail("не проверена просьба %s и её однократная награда" % request_kind)
	print("QUEUE_STRESS light_first=", _light_first, " states=", _probed_busy,
		" requests=", _checked_requests, " visits=", _visit_starts.size())


func _check_night_requirements() -> void:
	var bed = church.get_node("Жилое крыло/Спальня/Кровать")
	var door = queue._door
	door.set_open_immediate(true)
	if bed.can_sleep() or not queue.work_light_pending:
		_fail("сон открыт до закрытия входа и гашения")
	if _light_first:
		if queue.get_prompt() != "[E] Погасить рабочий свет":
			_fail("аналог блокирует гашение при открытом входе")
		queue.interact()
		if queue.work_light_pending or bed.can_sleep():
			_fail("первое гашение не прошло или пропустило вход")
		door.interact()
	else:
		door.interact()
		if bed.can_sleep() or not queue.work_light_pending:
			_fail("закрытие входа пропустило рабочий свет")
		queue.interact()
	await get_tree().create_timer(.38, false).timeout
	if queue.work_light_pending or not bed.can_sleep():
		_fail("сон не открыт после двух действий")
	print("NIGHT_PRECONDITIONS light_first=", _light_first, " bed_ready=", bed.can_sleep())
