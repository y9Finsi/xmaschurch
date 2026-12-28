extends CanvasLayer

## Дневник по Tab: бумажный лист со строками записки и списком дел дня.
## На Дне 0 заменяет постоянный HUD-чеклист (StatusLabel скрыт).

const UI := preload("res://scenes/ui/tape_ui.gd")
const Paper := preload("res://scenes/ui/note_paper.gd")

var is_open: bool = false

var _root: Control
var _dim: ColorRect
var _sheet: Panel
var _margin: MarginContainer
var _content: VBoxContainer
var _title: Label
var _body: VBoxContainer
var _scroll: ScrollContainer
var _footer: BoxContainer
var _close_button: Button
var _hint: Label
var _density := 1.0
var _prior_focus_id := 0
var _old_mouse := Input.MOUSE_MODE_CAPTURED
var _was_looking := true
var _interaction_was_hidden := false
var _player: Node = null
var _player_was_movable: bool = true
var _sfx: AudioStreamPlayer
var _tween: Tween


func _ready() -> void:
	layer = 24
	_build_ui()


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "DiaryRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)

	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.color = Color(0.0, 0.0, 0.0, 0.7)
	_root.add_child(_dim)

	_sheet = Panel.new()
	_sheet.name = "Sheet"
	_sheet.set_anchors_preset(Control.PRESET_CENTER)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_theme_stylebox_override("panel", Paper.sheet(Paper.Kind.JOURNAL))
	_root.add_child(_sheet)

	_margin = MarginContainer.new()
	_margin.name = "Margin"
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_child(_margin)

	_content = VBoxContainer.new()
	_content.name = "Content"
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(_content)

	_title = Label.new()
	_title.name = "Title"
	_title.text = "Дневник"
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_title)
	_content.add_child(Paper.rule())

	_scroll = ScrollContainer.new()
	_scroll.name = "DiaryScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.mouse_force_pass_scroll_events = false
	Paper.style_scroll(_scroll)
	_content.add_child(_scroll)
	_body = VBoxContainer.new()
	_body.name = "Body"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_body)
	_content.add_child(Paper.rule())

	_footer = BoxContainer.new()
	_footer.name = "Controls"
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(_footer)

	_close_button = Button.new()
	_close_button.name = "CloseButton"
	_close_button.text = "Закрыть"
	_close_button.tooltip_text = "Tab / Esc · геймпад B"
	_close_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_close_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close_button.pressed.connect(close)
	_footer.add_child(_close_button)

	_hint = UI.label("Tab / Esc", 16)
	_hint.name = "CloseHint"
	_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_footer.add_child(_hint)
	_root.resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()

	_sfx = AudioStreamPlayer.new()
	_sfx.name = "SfxPaper"
	if ResourceLoader.exists(Day0Data.SFX_PAPER_OPEN):
		_sfx.stream = load(Day0Data.SFX_PAPER_OPEN) as AudioStream
	add_child(_sfx)


func _fit() -> void:
	var viewport_size := _root.size
	if viewport_size.x < 1.0 or viewport_size.y < 1.0:
		return
	_density = UI.reading_density(_root)
	var frame := Paper.size_sheet(_sheet, viewport_size, Paper.JOURNAL_SIZE, _density)
	Paper.fit_margins(_margin, frame, Paper.Kind.JOURNAL)
	_content.add_theme_constant_override("separation", roundi(10.0 * _density))
	_body.add_theme_constant_override("separation", roundi(10.0 * _density))
	_footer.vertical = frame.x < 520.0 * _density
	_footer.add_theme_constant_override("separation", roundi(12.0 * _density) if not _footer.vertical else 4)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if _footer.vertical else HORIZONTAL_ALIGNMENT_RIGHT
	Paper.type(_title, roundi(42.0 * _density), Paper.INK, true)
	Paper.type(_hint, roundi(16.0 * _density), Paper.MUTED)
	Paper.button(_close_button, _density, TapePreferences.text_scale)
	for child in _body.get_children():
		var lbl := child as Label
		lbl.add_theme_font_size_override("font_size", roundi(float(lbl.get_meta("paper_pt")) * _density * TapePreferences.text_scale))
		lbl.add_theme_constant_override("line_spacing", roundi(5.0 * _density))


func _input(event: InputEvent) -> void:
	if not is_open:
		return
	# The existing global Escape handler still routes Escape here, not to pause.
	# Tab must close before a focused control consumes it for GUI focus navigation.
	if _is_toggle_event(event) or Paper.is_pad_back(event) or (event is InputEventKey and event.is_action_pressed(&"ui_cancel")):
		get_viewport().set_input_as_handled()
		close()
	elif Paper.is_pad_accept(event):
		get_viewport().set_input_as_handled()
		close()
	elif Paper.scroll_with(event, _scroll.get_v_scroll_bar(), _density):
		get_viewport().set_input_as_handled()
		_hint.text = "A / B" if event is InputEventJoypadButton or event is InputEventJoypadMotion else "Tab / Esc"


func _is_toggle_event(event: InputEvent) -> bool:
	if InputMap.has_action("diary") and event.is_action_pressed("diary"):
		return true
	return event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB


func _unhandled_input(event: InputEvent) -> void:
	if is_open or not _is_toggle_event(event):
		return
	var player := _get_player()
	if player and (not player.can_process() or ("can_move" in player and not player.can_move)):
		return
	get_viewport().set_input_as_handled()
	open()


func open() -> void:
	if is_open:
		return
	var player := _get_player()
	_player_was_movable = true
	if player and "can_move" in player:
		_player_was_movable = player.can_move
		player.can_move = false
	if player and player.has_method("set_interaction_hidden"):
		_interaction_was_hidden = player._interaction_hidden
		player.set_interaction_hidden(true)
		_was_looking = player._look_enabled
		player.set_look_enabled(false)
		player.mask_world_hud(true, get_instance_id())
	_old_mouse = Input.mouse_mode
	var previous_focus := get_viewport().gui_get_focus_owner()
	_prior_focus_id = previous_focus.get_instance_id() if previous_focus else 0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	is_open = true
	_fill()
	_fit()
	_scroll.scroll_vertical = 0
	_hint.text = "Tab / Esc" if Input.get_connected_joypads().is_empty() else "A / B"
	_root.visible = true
	_close_button.disabled = false
	UI.focus_if_live.call_deferred(_close_button.get_instance_id())
	_dim.modulate.a = 0.0
	_sheet.modulate.a = 0.0
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_dim, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(_sheet, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_SINE)
	_play_paper(0.9, -16.0)


func close() -> void:
	if not is_open:
		return
	is_open = false
	_close_button.disabled = true
	var player := _get_player()
	if player:
		if "can_move" in player:
			player.can_move = _player_was_movable
		if player.has_method("set_interaction_hidden"):
			player.set_interaction_hidden(_interaction_was_hidden)
			player.set_look_enabled(_was_looking)
	Input.mouse_mode = _old_mouse
	_play_paper(1.05, -18.0)
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_dim, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(_sheet, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_SINE)
	_tween.chain().tween_callback(func():
		_root.visible = false
		if _prior_focus_id != 0:
			UI.focus_if_live(_prior_focus_id)
			_prior_focus_id = 0
		var current := _get_player()
		if current and current.has_method("mask_world_hud"):
			current.mask_world_hud(false, get_instance_id())
	)


func _fill() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	if GameState.day == 0:
		_add_section("День 0")
		var goal := GameState.day0_objective()
		_add_line(goal if goal else "Страницы пока пусты.", 26)
		return
	_add_section("День %d · %s" % [GameState.day, GameState.get_phase_name()])
	if GameState.day == 1:
		if not GameState.day1_routine.get("schedule_read", false):
			_add_line("Страницы пока пусты.", 26)
		else:
			_fill_day1()
		return
	if GameState.day == 3:
		if GameState.day3_routine.get("white_read",false):
			_add_section("Записка кухарки")
			for id in GameState.current_tasks:
				_add_line(("▪  " if GameState.current_tasks[id] else "▫  ")+str(GameState.DAY_TASKS[3].get(id,id)),26)
		if GameState.day3_routine.get("red_read",false):
			_add_section("Красная записка · по желанию")
			for row in GameState.day3_requests(): _add_line(("▪  " if row[0] else "▫  ")+row[1],26)
		if not GameState.day3_routine.get("white_read",false) and not GameState.day3_routine.get("red_read",false):
			_add_line("Страницы пока пусты.",26)
		return
	if GameState.DAY_TASKS.has(GameState.day):
		for task_id in GameState.DAY_TASKS[GameState.day].keys():
			var done: bool = GameState.current_tasks.get(task_id, false)
			_add_line(("▪  " if done else "▫  ") + str(GameState.DAY_TASKS[GameState.day][task_id]), 26)
	if GameState.day == 2:
		_fill_day2()


func _fill_day2() -> void:
	const Stage := GameState.Day2Stage
	var step := GameState.day2_stage
	var campaign := GameState.day2_story_active
	if campaign:
		_add_line(("▪  " if step >= Stage.PILGRIMAGE else "▫  ") + "Провести молебен", 26)
		# The grave becomes an objective only after the parishioner asks.
		if step != Stage.MORNING:
			_add_line(("▪  " if step >= Stage.SEARCH else "▫  ") + "Отслужить литию у Самуила Игнатовича Надеждина", 26)
	if GameState.phase != GameState.Phase.NIGHT:
		return
	var next := GameState.day2_evening_goal()
	if GameState.washed_night_two:
		_add_line("▪  Отмыться в бане", 26)
		if next.is_empty():
			next = "Вернуться в комнату и лечь спать"
	elif next.is_empty():
		# An unavailable bath is not a finished bath. The earlier campaign
		# objectives still matter on the cemetery route.
		match step:
			Stage.SEARCH:
				if campaign: next = "Найти выход с кладбища"
			Stage.ESCAPED, Stage.CHASE:
				if campaign: next = "Добраться до калитки храма"
		if next.is_empty() and GameState.needs_wash():
			next = "Отмыться в бане за храмом"
	if not next.is_empty():
		_add_line("▫  " + next, 26)


func _fill_day1() -> void:
	var routine := get_tree().get_first_node_in_group("day1_yard")
	for task_id in GameState.DAY_TASKS[1].keys():
		var done: bool = GameState.current_tasks.get(task_id, false)
		_add_line(("▪  " if done else "▫  ") + str(GameState.DAY_TASKS[1][task_id]), 26)
		if not done and routine and routine.has_method("journal_progress"):
			for detail: String in routine.journal_progress(task_id):
				_add_line("    " + detail, 18)
	var confessed: bool = GameState.day1_routine.get("confession_queue", false)
	_add_line(("▪  " if confessed else "▫  ") + GameState.DAY1_CONFESSION_TASK, 26)


func _add_section(text: String) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.set_meta("paper_pt", 20)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	Paper.type(lbl, 20, Paper.MUTED, true)
	_body.add_child(lbl)


func _add_line(text: String, size: int) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pt := mini(size, 24)
	lbl.set_meta("paper_pt", pt)
	Paper.type(lbl, pt, Paper.MUTED if text.begins_with("▪") else Paper.INK)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_child(lbl)


func _get_player() -> Node:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	return _player


func _play_paper(pitch: float, db: float) -> void:
	if _sfx and _sfx.stream:
		_sfx.pitch_scale = pitch
		_sfx.volume_db = db
		_sfx.play()
