extends Node
## Actual gameplay scenes plus an oversized text fixture. No save writes.
const Probe := preload("res://tools/tape_mcp_probe.gd")
const UI := preload("res://scenes/ui/tape_ui.gd")
var _prefix := ""
var _window := Vector2i(960, 540)
var _baseline := false
var _probe
var _failures := 0
var _checks := 0
var _headless := false
var _choice := -1


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("shots="):
			_prefix = arg.trim_prefix("shots=")
		elif arg.begins_with("window="):
			var pair := arg.trim_prefix("window=").split("x")
			_window = Vector2i(pair[0].to_int(), pair[1].to_int())
		elif arg == "baseline":
			_baseline = true
	TapePreferences.text_scale = 1.0
	get_tree().create_timer(75.0).timeout.connect(func(): get_tree().quit(3))
	_headless = DisplayServer.get_name() == "headless"
	if not _headless:
		get_window().unresizable = true
		get_window().size = _window
		await _frames()
		_check(get_window().size == _window, "real window dimensions")
	if not _prefix.is_empty() and not _headless:
		_probe = Probe.new()
		_check(await _probe.open(self), "read-only Runtime MCP handshake")

	GameState.reset_game()
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	var world := load("res://main.tscn").instantiate() as Node
	add_child(world)
	var actor := world.get_node("Игрок") as CharacterBody3D
	var paper := world.get_node("Храм/Мебель/Аналой/Записка вступления/Записка") as Node3D
	actor.global_position = world.get_node("Дни/День 0/Начальная сцена").INTERIOR_SPAWN
	await get_tree().create_timer(.25).timeout
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var sample: Array[String] = ["День 0.", "Здесь тепло…", "Надо попроситься остаться.", "Где батюшка?", "Пора спать."]
	var note = world.get_node("Дни/День 0/Вступление/NoteUI")
	note.open(sample)
	_check(note.is_open and actor.is_world_hud_masked(), "note preview masks the HUD")
	if _baseline:
		await get_tree().create_timer(4.4).timeout
		_check(note._all_shown, "baseline full reveal")
		await _capture("note", note._sheet)
		get_tree().quit(0 if _failures == 0 else 1)
		return

	await get_tree().create_timer(.60).timeout
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and note._action.has_focus(), "note exposes cursor and focuses the action")
	_check(not note._all_shown and note._labels[0].modulate.a > 0.0 and note._labels[-1].modulate.a == 0.0, "found note keeps its timed reveal")
	await _key(KEY_E)
	_check(note.is_open and note._all_shown, "E reveals rather than dismissing unread lines")
	await get_tree().create_timer(.52).timeout
	_check(note._labels[-1].text == sample[-1] and note._labels[-1].modulate.a > .99, "last warning survives")
	_check(_inside(note._sheet) and _inside(note._action), "letter and its focused action stay in frame")
	await _capture("note", note._sheet)
	await _click(note._action.get_global_rect().get_center())
	await get_tree().create_timer(.25).timeout
	_check(not note.is_open and actor.can_move and actor._look_enabled and (_headless or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED), "real mouse close restores play and camera capture")
	_check(GameState.day0_stage == GameState.Day0Stage.ARRIVED and not paper.available, "note preview leaves Day 0 unchanged")

	TapePreferences.text_scale = 1.30
	var long_note: Array[String] = ["День 0."]
	for i in 14:
		long_note.append("Это проверочная строка %02d. Длинный текст должен переноситься, а низ записки должен оставаться доступным." % i)
	long_note.append(sample[-1])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	note.open(long_note)
	await get_tree().create_timer(.37).timeout
	await _key(KEY_ENTER)
	await _frames()
	var bar: VScrollBar = note._scroll.get_v_scroll_bar()
	_check(note._labels[2].size.y > 40.0 and bar.max_value > bar.page, "+30% large text wraps and scrolls instead of clipping")
	await _key(KEY_PAGEDOWN)
	_check(note._scroll.scroll_vertical > 0 and _inside(note._action), "Page Down works without moving the footer")
	await _wheel(note._scroll.get_global_rect().get_center())
	_check(note._scroll.scroll_vertical > int(bar.page * .9), "mouse wheel scrolls the note")
	await _key(KEY_END)
	_check(is_equal_approx(bar.value, bar.max_value - bar.page), "End reaches last content")
	await _capture("overflow", note._sheet)
	await _key(KEY_ESCAPE)
	await get_tree().create_timer(.24).timeout
	_check(not note.is_open and not get_tree().paused and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Esc closes without pausing and restores a previously visible cursor")
	if get_tree().paused:
		get_tree().paused = false

	actor.can_move = false
	actor.set_look_enabled(false)
	actor.mask_world_hud(true)
	var choices := UI.choices(self, "Демоница: «Кем ты останешься?»", [
		["Отвергнуть тьму и вернуться к семье", func(): _choice = 0],
		["Принять её и остаться в храме. Это более длинная проверка переноса строки для контролируемого теста.", func(): _choice = 1],
	])
	await _frames()
	var option := choices.get_node("ChoiceRoot/BlackBacking/Choices/Response01") as Button
	_check(_inside(option) and option.custom_minimum_size.y > 55.0, "long enlarged choice wraps with real hitbox")
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check(_choice == 1 and not choices.visible, "keyboard commits selected longer choice once")
	choices.queue_free()

	TapePreferences.text_scale = 1.0
	var dialogue := DialogueManager.create_resource_from_text("~ ui_review\nПосетитель: Я шёл через лес. В окне долго горел свет.\n- Выслушать\n- Спросить, откуда он пришёл\n=> END")
	var ballot := preload("res://scenes/ui/confession_balloon.tscn").instantiate() as ConfessionBalloon
	ballot.prepare_keyboard_choices()
	add_child(ballot)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	ballot.dialogue_label.seconds_per_step = .005
	ballot.start(dialogue, "ui_review")
	for frame in 120:
		if ballot.responses_menu.visible:
			break
		await get_tree().process_frame
	_check(ballot.responses_menu.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and ballot._eligible[0].has_focus(), "confession focuses first option and exposes cursor")
	await _capture("dialogue", ballot.dialogue_label)
	await _click(ballot._eligible[-1].get_global_rect().get_center())
	await _frames()
	_check((_headless or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED), "mouse choice restores capture")
	if is_instance_valid(ballot):
		ballot.queue_free()
	await _frames()

	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState._load_tasks_for_day(2)
	GameState.state_changed.emit()
	var organ = world.get_node("Храм/Мебель/Орган")
	actor.global_position = organ.global_position + Vector3(.42, .12, 1.23)
	actor.head.look_at(organ.global_position + Vector3(0,1,0), Vector3.UP)
	actor.can_move = true
	actor.set_look_enabled(true)
	actor.mask_world_hud(false)
	organ.interact(actor)
	var bench = organ._minigame
	await get_tree().create_timer(1.23).timeout
	_check(bench.visible and _inside(bench.get_node("Panel")) and _inside(bench.leave)
		and bench.leave.size.x >= 100.0 and bench.leave.size.y <= bench.leave.custom_minimum_size.y * 1.25,
		"real organ fits with the full-width, one-line clickable exit")
	_check(bench.score._marks[0] >= 0 and bench.score._marks[-1] < 0, "organ only draws notes already heard")
	await _capture("organ", bench.score)
	for i in 70:
		if bench._accepting_input:
			break
		await get_tree().create_timer(.038).timeout
	_check(bench._accepting_input and bench.score._marks[0] < 0, "organ resets score before repetition")
	await _key(KEY_A)
	_check(bench.score._marks[0] == 0 and bench.score._marks[1] == -1, "physical A plays only current beat")
	await _click(bench._buttons[2].get_global_rect().get_center())
	_check(bench.score._marks[1] == 2 and bench.score._marks[2] == -1, "mouse key plays Mi-flat without revealing the third")
	await _click(bench.leave.get_global_rect().get_center())
	_check(not bench.visible and (_headless or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED) and actor.can_move, "organ mouse exit restores movement and capture")

	world.queue_free()
	await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree(), true)
	print("UI_POLISH_RESULT physical=", get_window().size, " checks=", _checks, " failures=", _failures)
	get_tree().quit(0 if _failures == 0 else 1)


func _frames() -> void:
	for i in 4:
		await get_tree().process_frame


func _key(code: Key) -> void:
	for down in [true,false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame
	await _frames()


func _click(point: Vector2) -> void:
	for i in 2:
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		get_viewport().push_input(motion, true)
		await _frames()
	for down in [true,false]:
		var click := InputEventMouseButton.new()
		click.position = point
		click.global_position = point
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		get_viewport().push_input(click, true)
		await _frames()


func _wheel(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = MOUSE_BUTTON_WHEEL_DOWN
	event.pressed = true
	get_viewport().push_input(event, true)
	await _frames()


func _inside(control: Control) -> bool:
	return get_viewport().get_visible_rect().grow(-4.0).encloses(control.get_global_rect())


func _check(ok: bool, message: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("UI_POLISH ", "OK " if ok else "FAIL ", message)


func _capture(tag: String, control: Control) -> void:
	if _prefix.is_empty() or _headless:
		return
	for i in 3:
		RenderingServer.force_draw(true, 0.0)
		await get_tree().process_frame
	if _probe:
		var state: Dictionary = await _probe.read_node(control)
		var shot: Image = await _probe.screenshot()
		if shot != null and shot.get_size() == _window:
			_check(state.get("name", "") == str(control.name) and state.get("properties", {}).get("visible", false), "MCP confirms " + tag)
			_check(shot.save_png(_prefix + "-" + tag + ".png") == OK, "MCP saves " + tag)
			return
	_check(false, "Runtime MCP capture: " + tag)
	get_viewport().get_texture().get_image().save_png(_prefix + "-" + tag + ".png")
