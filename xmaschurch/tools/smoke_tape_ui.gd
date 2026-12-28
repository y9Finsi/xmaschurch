extends Node

const UI := preload("res://scenes/ui/tape_ui.gd")
const TextReveal := preload("res://scenes/ui/tape_text_reveal.gd")
var _fails := PackedStringArray()
var _assertions := 0
var _world: Node
var _actor: CharacterBody3D
var _shots := ""
var _required_size := Vector2i.ZERO
var _simulated := false
var _use_mcp := false
var _probe
var _choice := -1
var _last_settings: Array


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(65.0).timeout.connect(func(): get_tree().quit(3))
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("shots="):
			_shots = arg.trim_prefix("shots=")
		elif arg == "mcp":
			_use_mcp = true
		elif arg.begins_with("window="):
			var parts := arg.trim_prefix("window=").split("x")
			if parts.size() == 2:
				_required_size = Vector2i(int(parts[0]), int(parts[1]))
	_simulated = DisplayServer.get_name() == "headless"
	if not _simulated and _required_size != Vector2i.ZERO:
		_keep_window()
		await _frames(4)
		_check(get_window().size == _required_size, "actual tested window dimensions")
	_last_settings = [TapePreferences.storage_path, TapePreferences.sound, TapePreferences.look,
		TapePreferences.text_scale, TapePreferences.aim, TapePreferences.text_speed]
	TapePreferences.storage_path = "user://xmaschurch-ui-qa-%d.cfg" % OS.get_process_id()
	TapePreferences.text_speed = TapePreferences.TEXT_SPEED_DEFAULT
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(2)
	_world = preload("res://main.tscn").instantiate()
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	_actor = _world.get_node("Игрок")
	_actor.global_position = Vector3(.55,.02,3.68)
	_actor.head.look_at(Vector3(.1,1.85,-9.75),Vector3.UP)
	await get_tree().create_timer(.28).timeout
	if _use_mcp and not _simulated:
		await _mcp_open()
	_check(not _actor.status_label.visible, "persistent checklist absent")
	_check(not _actor.status_label.has_node("PlainBlack"), "objective has no backing")
	_check(font_has_cyrillic(UI.DISPLAY) and font_has_cyrillic(UI.BODY), "fonts include Cyrillic")
	var pause := _world.get_node("Системы/Пауза")
	var diary := _world.get_node("Системы/Дневник")
	var prior_mouse := Input.mouse_mode
	await _key(KEY_ESCAPE)
	_check(get_tree().paused and pause.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,"Escape pauses and releases mouse")
	_check(get_viewport().gui_get_focus_owner() is Button, "pause keyboard focus")
	var frozen := _actor.global_position
	Input.action_press("move_forward")
	await get_tree().create_timer(.18).timeout
	Input.action_release("move_forward")
	_check(frozen.is_equal_approx(_actor.global_position),"player does not move while paused")
	await _shot("pause")
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check(pause._page == "settings","keyboard selects Settings")
	print("TAPE_SETTINGS page=",pause._page," focus=",get_viewport().gui_get_focus_owner())
	var slider := get_viewport().gui_get_focus_owner() as HSlider
	_check(slider != null, "settings volume has keyboard focus")
	var settings := pause._slot as VBoxContainer
	for child in settings.get_children():
		if child is Control:
			_check(_inside(child), "each settings row fits")
	var old_text: float = TapePreferences.text_scale
	if slider:
		var old: float = TapePreferences.sound
		if old > .2:
			await _key(KEY_LEFT)
		else:
			await _key(KEY_RIGHT)
		_check(not is_equal_approx(old, TapePreferences.sound) and FileAccess.file_exists(TapePreferences.storage_path),
			"keyboard edits and persists a settings value to isolated fixture")
	_check(is_equal_approx(old_text, TapePreferences.text_scale),"other preference stays intact")
	var speed := settings.find_child("TextSpeed", true, false) as HSlider
	_check(speed != null and speed.min_value == .50 and speed.max_value == 1.50,
		"typing speed slider exposes 50–150%")
	if speed:
		speed.grab_focus()
		var speech_base := TextReveal.duration_for(70)
		var thought_base := TextReveal.duration_for(70, TextReveal.MAX_SECONDS, true)
		await _key(KEY_RIGHT)
		_check(is_equal_approx(TapePreferences.text_speed, 1.05), "keyboard edits the shared speed")
		_check(TextReveal.duration_for(70) < speech_base
			and TextReveal.duration_for(70, TextReveal.MAX_SECONDS, true) < thought_base,
			"speed affects both dialogue and thoughts")
		TapePreferences.text_speed = .50
		TapePreferences.load_preferences()
		_check(is_equal_approx(TapePreferences.text_speed, 1.05), "typing speed loads from saved preferences")
		speed.value = .50
		_check(is_equal_approx(TextReveal.duration_for(500), TextReveal.MAX_SECONDS * 2.0),
			"slowest speed still applies to long bounded lines")
		speed.value = TapePreferences.TEXT_SPEED_DEFAULT
	await _shot("settings")
	await _key(KEY_ESCAPE)
	_check(pause._page == "main" and get_tree().paused, "Escape backs out of Settings")
	await _key(KEY_ESCAPE)
	_check(not get_tree().paused and not pause.visible and Input.mouse_mode == prior_mouse,"Escape resumes and recaptures mouse")
	if "speed-only" in OS.get_cmdline_user_args():
		_restore()
		print("TAPE_SPEED_RESULT checks=", _assertions, " fails=", _fails.size())
		get_tree().quit(0 if _fails.is_empty() else 1)
		return
	await _key(KEY_TAB)
	_check(diary.is_open and not _actor.can_move and not _actor._look_enabled,"Tab opens journal and locks move/look")
	await _shot("diary")
	await _key(KEY_ESCAPE)
	_check(not diary.is_open and _actor.can_move and not get_tree().paused,"Escape closes diary without simultaneously pausing")
	await get_tree().create_timer(.24).timeout
	_check(UI.BACKING.phrase_ranges("Раз два три четыре пять") == [Vector2i(0,7),Vector2i(8,18),Vector2i(19,23)],
		"two words per backing with a final odd word")
	var thought := "Я не слышу шагов. Но кто-то всё ещё там. Надо вернуться к двери, пока она ещё открыта."
	_actor.show_temp_hint(thought, 3.8)
	_check(_actor.hint_label.visible_characters == 0 and not _actor.hint_label.get_node("PlainBlack").visible,
		"hero thought starts hidden without caption backing")
	for i in 7:
		await get_tree().physics_frame
	var count: int = _actor.hint_label.visible_characters
	_check(count > 0 and count < thought.length(), "hero thought reveals across real physics frames")
	var first_char: Rect2 = _actor.hint_label.get_character_bounds(0)
	var last_char: Rect2 = _actor.hint_label.get_character_bounds(count - 1)
	_check(absf(first_char.merge(last_char).get_center().x - _actor.hint_label.size.x * .5) < 5., "partial thought expands from the center")
	await get_tree().create_timer(TextReveal.duration_for(thought.length(), TextReveal.MAX_SECONDS, true)).timeout
	_check(_actor.hint_label.visible and _inside(_actor.hint_label)
		and _actor.hint_label.visible_characters == thought.length(), "slower hero thought holds, and fits without HUD panel")
	_check(_actor.hint_label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "thought stays centered")
	await _shot("whole-thought")
	var old_lifetime: float = _actor._hint_timer
	_actor.mask_world_hud(true)
	await _frames(5)
	_check(is_equal_approx(_actor._hint_timer, old_lifetime) and not _actor.hint_label.visible,
		"modal UI pauses a timed thought without reducing its readable time")
	_actor.mask_world_hud(false)
	_check(old_lifetime > 4.0 and is_equal_approx(_actor._hint_fade_seconds, .85),
		"thought stays readable and gets the longer fade")
	_actor.can_move = false
	_actor.show_temp_hint(thought, 3.8)
	await _click_caption()
	_check(_actor.hint_label.visible_characters == thought.length(), "click completes a locked cutscene thought")
	_actor.can_move = true
	_actor.show_temp_hint(thought, 3.8)
	await _click_caption()
	_check(_actor.hint_label.visible_characters < thought.length(), "free-play click is not stolen by a thought")
	_actor.show_temp_hint("Техническая подсказка", 2.0, false, "")
	_check(not _actor._hint_uses_reveal, "technical cues retain their existing presentation")
	_actor.show_temp_hint(thought, 3.8)
	await get_tree().create_timer(.90).timeout
	await _shot("thought")
	_actor.hint_label.hide()
	_actor.set_interaction_hidden(true)
	_actor.can_move = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var layer := UI.choices(self, "Демоница: «Кем ты останешься?»",[
		["Отвергнуть тьму и вернуться к семье", func(): _choice = 0],
		["Принять её и остаться в храме", func(): _choice = 1],
	])
	await _frames(2)
	var box := layer.get_node("ChoiceRoot/BlackBacking/Choices") as Control
	_check(_inside(box), "choice replies stay within visible safe frame")
	var first := layer.get_node("ChoiceRoot/BlackBacking/Choices/Response00") as Button
	_check(first.disabled, "narrative choice is not selectable while its question is typing")
	await _key(KEY_ENTER)
	_check(_choice == -1 and layer.visible and not first.disabled, "first Enter completes the question but does not choose")
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		_check(first.get_theme_stylebox(state) is StyleBoxEmpty, "transparent answer " + state)
	_check_choice_spacing(box.get_node("Caption"), [first, box.get_node("Response01")], 18.0)
	await _shot("choice")
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check(_choice == 1 and not layer.visible,"arrow + Enter selects actual second choice once")
	layer.queue_free()
	_choice = -1
	layer = UI.choices(self, "Демоница: «Кем ты останешься?»",[
		["Отвергнуть тьму и вернуться к семье", func(): _choice = 0],
		["Принять её и остаться в храме", func(): _choice = 1],
	])
	await _frames(2)
	var target := layer.get_node("ChoiceRoot/BlackBacking/Choices/Response00") as Button
	await _click_caption(target.get_global_rect().get_center())
	_check(_choice == -1 and layer.visible and not target.disabled, "first click reveals all, including over the same choice")
	await _mouse(target)
	_check(_choice == 0 and not layer.visible,"mouse selects actual first choice once")
	layer.hide()
	layer.queue_free()
	_choice = -1
	layer = UI.choices(self, "Демоница: «Кем ты останешься?»",[
		["Отвергнуть тьму и вернуться к семье", func(): _choice = 0],
		["Принять её и остаться в храме", func(): _choice = 1],
	])
	await _frames(2)
	target = layer.get_node("ChoiceRoot/BlackBacking/Choices/Response00") as Button
	var touch_point := target.get_global_rect().get_center()
	await _touch_emulated_click(touch_point)
	_check(_choice == -1 and layer.visible and not target.disabled,
		"touch and its synthetic mouse click together only reveal the question")
	await _touch_emulated_click(touch_point)
	_check(_choice == 0 and not layer.visible, "a new tap selects the revealed choice")
	layer.queue_free()
	await _frames(2)
	await _check_confession_balloon()
	await _check_house_interactions()
	await _check_roof_prompt()
	_world.queue_free()
	await _frames(2)
	for result in ["angel","demon","bad"]:
		GameState.last_ending = result
		var end := preload("res://scenes/ui/ending_screen.tscn").instantiate()
		add_child(end)
		await _frames(2)
		var title := end.get_node("Center/VBox/TitleLabel") as Label
		var btn := end.get_node("Center/VBox/RetryButton") as Button
		_check(_inside(title) and _inside(btn) and btn.has_focus(), result + " ending fits, retry focused")
		if result == "angel":
			await _shot("ending")
		end.queue_free()
		await _frames(2)
	_restore()
	for message in _fails: push_error(message)
	print("TAPE_UI_RESULT size=",get_viewport().get_visible_rect().size, " checks=", _assertions, " fails=", _fails.size())
	if not _simulated and _shots.is_empty():
		RenderingServer.force_draw(true, 0.0)
		RenderingServer.force_sync()
		await _frames(2)
	get_tree().quit(0 if _fails.is_empty() else 1)


func font_has_cyrillic(font: Font) -> bool:
	for code in "ДневникЁЩ":
		if not font.has_char(code.unicode_at(0)):
			return false
	return true


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


func _key(code: Key) -> void:
	for down: bool in [true,false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		if code == KEY_E:
			Input.parse_input_event(e)
			# Interaction reads the press in the player's physics update.
			await get_tree().physics_frame
			await get_tree().physics_frame
		else:
			get_viewport().push_input(e, true)
		await get_tree().process_frame
	await _frames(2)


func _mouse(target: Button) -> void:
	var point := target.get_global_rect().get_center()
	var vp := get_viewport()
	var move := InputEventMouseMotion.new()
	move.position = point
	move.global_position = point
	vp.push_input(move, true)
	await _frames(3)
	move = InputEventMouseMotion.new()
	move.position = point
	move.global_position = point
	vp.push_input(move, true)
	await _frames(2)
	for down: bool in [true,false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = point
		e.global_position = point
		vp.push_input(e, true)
		await get_tree().process_frame
	await _frames(2)


func _click_caption(point := Vector2(100, 100)) -> void:
	for down: bool in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		click.global_position = point
		get_viewport().push_input(click, true)
		await get_tree().process_frame


func _touch_emulated_click(point: Vector2) -> void:
	var vp := get_viewport()
	for down: bool in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.pressed = down
		tap.position = point
		vp.push_input(tap, true)
		var click := InputEventMouseButton.new()
		click.device = InputEvent.DEVICE_ID_EMULATION
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = down
		click.position = point
		click.global_position = point
		vp.push_input(click, true)
		await get_tree().process_frame
	await _frames(2)


func _touch_caption() -> void:
	for down: bool in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.pressed = down
		tap.position = Vector2(100, 100)
		get_viewport().push_input(tap, true)
		await get_tree().process_frame


func _check_confession_balloon() -> void:
	var text := "~ ui_qa\nПосетитель: Я шёл через лес. В окне долго горел свет. Дорогу больше не помню. [next=2.50]\nГГ: Иногда и я не помню, как оказался в этом месте.\nПосетитель: Пауза. [wait=1.0] Теперь вы меня слышите?\nПосетитель: Я видел там человека. Он стоял под окнами и не двигался. Сначала мне казалось, что он просто ждёт кого-то, но всё это время он смотрел прямо сюда.\n- Выслушать\n- Спросить, откуда он пришёл\n=> END"
	var res := DialogueManager.create_resource_from_text(text)
	var ballot := preload("res://scenes/ui/confession_balloon.tscn").instantiate() as ConfessionBalloon
	ballot.prepare_keyboard_choices()
	add_child(ballot)
	ballot.start(res, "ui_qa")
	await _frames(2)
	var first := ballot.dialogue_line
	var dialogue := ballot.dialogue_label
	_check(dialogue.is_reveal_pending() and not ballot.responses_menu.visible and ballot.character_label.visible,
		"confession starts with speaker and a progressive, wrapped reveal")
	await _click_caption()
	_check(ballot.dialogue_line == first and dialogue.visible_ratio >= 1.0 and not ballot.responses_menu.visible,
		"first click completes a legacy timed line without advancing")
	await get_tree().create_timer(2.8, false).timeout
	_check(ballot.dialogue_line == first and ballot.is_waiting_for_input,
		"legacy [next] cannot advance without input, even after the old timeout")
	await _touch_caption()
	var second := ballot.dialogue_line
	_check(second != first and second.character == "ГГ" and not ballot.character_label.visible,
		"second click advances to the hero with no speaker badge")
	await _key(KEY_E)
	_check(ballot.dialogue_line == second and dialogue.visible_ratio >= 1.0, "E in dialogue completes current line")
	await _key(KEY_ENTER)
	var waiting_line := ballot.dialogue_line
	_check(waiting_line != second, "next valid key advances")
	for i in 200:
		if dialogue._is_awaiting_mutation:
			break
		await get_tree().process_frame
	_check(dialogue._is_awaiting_mutation and dialogue.is_reveal_pending(), "authored hesitation is retained")
	await _click_caption()
	_check(ballot.dialogue_line == waiting_line and dialogue.visible_ratio >= 1.0,
		"click can finish typing even during an authored hesitation")
	var started := Time.get_ticks_msec()
	await _click_caption()
	_check(ballot.dialogue_line != waiting_line and dialogue.is_reveal_pending() and not dialogue._is_awaiting_mutation,
		"next line starts immediately, independent of the skipped hesitation")
	while Time.get_ticks_msec() - started < 5200 and not ballot.responses_menu.visible:
		await get_tree().process_frame
	var elapsed := Time.get_ticks_msec() - started
	print("TAPE_LONG_REVEAL_MS ", elapsed)
	_check(elapsed > 2200 and elapsed < 5100, "unclicked long dialogue uses the slower cadence")
	_check(ballot.responses_menu.visible and dialogue.visible and _inside(dialogue),
		"confession line and actual dialogue choices are in frame")
	_check(not ballot.character_label.has_node("PlainBlack") and not _actor._hint_speaker.has_node("PlainBlack"), "speaker names have no strips")
	_check(dialogue.get_theme_font("normal_font").variation_opentype.get("weight") == 600, "semibold speech")
	_check_choice_spacing(dialogue, ballot.responses_menu.get_children(), 16.0)
	await _shot("confession")
	await _mcp_inspect("confession", ballot.dialogue_label)
	if is_instance_valid(ballot):
		ballot.queue_free()
	await _frames(2)


func _check_house_interactions() -> void:
	_actor.set_interaction_hidden(false)
	_actor.can_move = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var before := Input.mouse_mode
	var toaster = _world.get_node("Жилое крыло/Кухня/Стол с тостером/Toaster")
	await _pose_actor(Vector3(12.38,.04,-1.00), toaster.global_position + Vector3.UP * .12)
	var raw := toaster.toast_scene.instantiate() as Node3D
	if not _actor.give_new_item(raw):
		raw.free()
		_check(false, "the real toaster fixture requires free hands for its bread")
		return
	toaster.interact(_actor)
	await get_tree().physics_frame
	_check(toaster.state == toaster.State.TOASTING and _actor.toast_bar.visible
		and _actor.toast_bar.color == Color.BLACK and _mono(_actor.toast_sweet_spot.color), "real toaster uses flat neutral timing marks")
	toaster.set_process(false)
	toaster.progress = (toaster.sweet_spot_min + toaster.sweet_spot_max) * .5
	_actor.update_toast_bar(toaster.progress, toaster.sweet_spot_min, toaster.sweet_spot_max, true)
	await _shot("toaster")
	toaster.interact(_actor)
	_check(toaster.state == toaster.State.READY and not _actor.toast_bar.visible, "toaster validates original timing then hides UI")
	var organ = _world.get_node("Храм/Мебель/Орган")
	await _pose_actor(Vector3(-2.62,.24,-8.62), organ.global_position + Vector3.UP * 1.0)
	organ.interact(_actor)
	await _frames(4)
	_check(organ._minigame.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not _actor.can_move, "actual organ opens with mouse")
	await get_tree().create_timer(1.17).timeout
	_check(organ._minigame.score._marks.size() == 3
		and organ._minigame.score._marks[0] >= 0 and organ._minigame.score._marks[-1] < 0,
		"organ score shows heard notes, not the remaining answer")
	await _shot("organ")
	await _mcp_inspect("organ", organ._minigame.score)
	await _key(KEY_ESCAPE)
	_check(not organ._minigame.visible and Input.mouse_mode == before and _actor.can_move, "organ Esc restores capture and movement")
	GameState.phase = GameState.Phase.NIGHT
	GameState.state_changed.emit()
	var wash = _world.get_node("Двор/Баня/WashInteract")
	await _pose_actor(Vector3(2.34,-59.84,-49.82), wash.global_position + Vector3.UP * .3)
	wash._show_choice(_actor)
	await _frames(4)
	_check(wash._choice_ui != null and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not _actor.can_process(),
		"bath choice reveals cursor and locks control")
	await _shot("bath")
	await _key(KEY_ESCAPE)
	_check(wash._choice_ui == null and _actor.can_process() and Input.mouse_mode == before,
		"bath Escape cancels then recaptures mouse")
	wash._show_choice(_actor)
	await _frames(4)
	var button := wash._choice_ui.get_node("ChoiceRoot/BlackBacking/Choices/Response00") as Button
	await _click_caption(button.get_global_rect().get_center())
	await _mouse(button)
	_check(wash._choice_ui == null and _actor.can_process() and Input.mouse_mode == before and GameState.washed_night_two,
		"bath mouse choice completes then recaptures mouse")


func _mono(color: Color) -> bool:
	return is_equal_approx(color.r,color.g) and is_equal_approx(color.r,color.b)


func _check_roof_prompt() -> void:
	GameState.day = 3
	GameState.phase = GameState.Phase.DAY
	# Start this UI probe after the story conversation unlocks the roof.
	GameState.day3_routine["white_read"] = true
	GameState.day3_routine["cross_news"] = true
	GameState._load_tasks_for_day(3)
	for task in ["clean_yard", "chop_wood", "decorate_tree"]:
		GameState.current_tasks[task] = true
	GameState.state_changed.emit()
	var roof = _world.get_node("Двор/Леса")
	_check(roof.is_open(), "roof route is unlocked after the cross warning")
	var prompt := _actor.get_node("CanvasLayer/LadderClimbPrompt") as Label
	_actor.can_move = true
	_actor.set_interaction_hidden(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_actor.global_position = roof.get_node("ScaffoldFoot").global_position
	_actor.rotation.y = PI
	await get_tree().physics_frame
	var handle := roof.get_node("LadderUp") as Node3D
	_actor.head.look_at(handle.global_position, Vector3.UP)
	await get_tree().physics_frame
	_actor.raycast.force_raycast_update()
	_check(_actor.raycast.get_collider() == handle, "real ladder interaction available")
	await _key(KEY_E)
	for i in 250:
		if roof.stage == roof.Stage.CLIMB:
			break
		if roof.stage == roof.Stage.REVEAL and prompt.visible:
			_check(false, "climb hint visible during reveal")
			break
		await get_tree().physics_frame
	_check(roof.stage == roof.Stage.CLIMB and prompt.visible and _inside(prompt) and not _actor.hold_bar.visible
		and not _actor.crosshair.visible, "ladder uses only contextual E, without QTE or aim dot")
	if roof.stage == roof.Stage.CLIMB:
		await _shot("ladder")
		var pause := _world.get_node("Системы/Пауза")
		await _key(KEY_ESCAPE)
		var frozen := _actor.global_position
		await get_tree().create_timer(.18).timeout
		_check(pause.visible and get_tree().paused and not prompt.visible and frozen.is_equal_approx(_actor.global_position),
			"pause freezes climb without resetting it")
		await _key(KEY_ESCAPE)
		# Preserve the simulated held state across macOS's unrelated window
		# focus notifications; E was sent through real input to mount above.
		for i in 470:
			if roof.stage == roof.Stage.IDLE:
				break
			if not Input.is_action_pressed("interact"):
				Input.action_press("interact")
			await get_tree().physics_frame
		Input.action_release("interact")
		print("TAPE_ROOF final stage=",roof.stage," p=",_actor.global_position)
		_check(roof.stage == roof.Stage.IDLE and not prompt.visible and _actor.can_move
			and _actor.global_position.y > 18.2, "holding E reaches roof and relinquishes UI")
		var initial_mouse := Input.mouse_mode
		var cross = _world.find_child("CrossRepairInteract", true, false)
		await _pose_actor(roof.get_node("CrossWorkPoint").global_position, cross.global_position)
		cross.interact(_actor)
		await get_tree().physics_frame
		_check(cross._playing and _actor.toast_bar.visible and _actor.toast_bar.color == Color.BLACK,
			"actual cross uses same neutral timing, not ladder")
		await _shot("cross")
		cross._finish_repair()
		await _frames(4)
		var visit = get_tree().get_first_node_in_group("day3_director").visit
		_check(cross._staging_choice and visit.locked and not is_instance_valid(visit._choice),
			"cross stages the encounter before offering a choice")
		await _advance_roof_dialogue(func() -> bool: return is_instance_valid(visit._choice))
		var choice_open := is_instance_valid(visit._choice)
		_check(choice_open and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "cross choice opens mouse")
		if not choice_open:
			return
		if visit._choice.get_node("ChoiceRoot/BlackBacking/Choices/Response00").disabled:
			await _key(KEY_ENTER)
		await _key(KEY_ENTER)
		await _advance_roof_dialogue(func() -> bool: return not cross._staging_choice)
		_check(not is_instance_valid(visit._choice) and Input.mouse_mode == initial_mouse and _actor.can_move,
			"cross Enter resolves choice and restores capture")
		_check(GameState.current_tasks.get("fix_cross", false), "cross encounter completes the repair task")


func _advance_roof_dialogue(done: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 12000
	while not done.call() and Time.get_ticks_msec() < deadline:
		if _actor._hint_manual and _actor.hint_label.is_visible_in_tree():
			await _key(KEY_ENTER)
		await get_tree().create_timer(.1).timeout


func _pose_actor(p: Vector3, gaze: Vector3) -> void:
	_actor.global_position = p
	_actor.velocity = Vector3.ZERO
	_actor.reset_physics_interpolation()
	_actor.head.look_at(gaze)
	await _frames(6)


func _check_choice_spacing(caption: Control, buttons: Array, above: float) -> void:
	if buttons.size() < 2:
		_check(false, "two actual choice rows for " + caption.name)
		return
	var top: Control = buttons[0]
	var next: Control = buttons[1]
	_check(_inside(top) and _inside(next), "both choice rows fit for " + caption.name)
	_check(top.get_global_rect().position.y - caption.get_global_rect().end.y >= above - .1,
		"extra room below " + caption.name)
	_check(next.get_global_rect().position.y - top.get_global_rect().end.y >= 8.9,
		"extra room between choices for " + caption.name)


func _inside(control: Control) -> bool:
	return get_viewport().get_visible_rect().grow(-4).encloses(control.get_global_rect())


func _shot(label: String) -> void:
	if _shots.is_empty() or _simulated:
		return
	_keep_window()
	for i in 5:
		await get_tree().process_frame
		RenderingServer.force_draw(true,0.0)
	RenderingServer.force_sync()
	var img := get_viewport().get_texture().get_image()
	if _required_size != Vector2i.ZERO:
		_check(img.get_size() == _required_size, "frame size " + label + " " + str(img.get_size()))
	_check(img.save_png(_shots + "-" + label + ".png") == OK, "render " + label)


func _keep_window() -> void:
	if _required_size == Vector2i.ZERO:
		return
	var window := get_window()
	if window.mode != Window.MODE_WINDOWED:
		window.mode = Window.MODE_WINDOWED
	if not window.unresizable:
		window.unresizable = true
	if window.size != _required_size:
		window.size = _required_size


func _mcp_open() -> void:
	_probe = preload("res://tools/tape_mcp_probe.gd").new()
	if not await _probe.open(self):
		_probe = null
		_check(false, "read-only bridge to own Godot runtime")
	else:
		_check(true, "read-only bridge to own Godot runtime")


func _mcp_inspect(tag: String, target: Control) -> void:
	if not _probe:
		return
	var info: Dictionary = await _probe.read_node(target)
	var properties: Dictionary = info.get("properties",{})
	_check(properties.get("visible",false) and info.get("name","") == str(target.name),
		"MCP inspected real " + tag)
	print("TAPE_MCP ",tag," ",info.get("class","")," size=",properties.get("size",""))
	var image: Image = await _probe.screenshot()
	_check(image != null and image.get_size() == _required_size
		and image.save_png(_shots+"-mcp-"+tag+".png") == OK, "MCP screenshot " + tag)


func _restore() -> void:
	var qa_path: String = TapePreferences.storage_path
	TapePreferences.storage_path = _last_settings[0]
	TapePreferences.sound = _last_settings[1]
	TapePreferences.look = _last_settings[2]
	TapePreferences.text_scale = _last_settings[3]
	TapePreferences.aim = _last_settings[4]
	TapePreferences.text_speed = _last_settings[5]
	TapePreferences._apply_audio()
	if FileAccess.file_exists(qa_path):
		DirAccess.remove_absolute(qa_path)


func _check(ok: bool, message: String) -> void:
	_assertions += 1
	print("TAPE_UI ", "OK " if ok else "FAIL ", message)
	if not ok:
		_fails.append(message)
