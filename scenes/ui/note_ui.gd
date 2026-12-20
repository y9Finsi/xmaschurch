extends CanvasLayer

## Found note. The last line still gets its original wind and knock sting.
signal closed

const UI := preload("res://scenes/ui/tape_ui.gd")
const FIRST_LINE_DELAY := 0.36
const LINE_INTERVAL := 0.78
const MIN_OPEN_TIME := 0.28
const PAPER := Color("#ede1c4")
const PAPER_EDGE := Color("#8b795b")
const NOTE_INK := Color("#272017")
const NOTE_MUTE := Color("#584b38")
const RULE := Color("#b5a482")

## Ordinary documents reuse the sheet without the Day 0 warning presentation.
@export var document_type := "НАЙДЕННАЯ ЗАПИСКА"
@export var dramatic_reveal := true

var is_open := false
var _root: Control
var _dim: ColorRect
var _sheet: Panel
var _margin: MarginContainer
var _content: VBoxContainer
var _kicker: Label
var _scroll: ScrollContainer
var _lines_box: VBoxContainer
var _action: Button
var _hint: Label
var _labels: Array[Label] = []
var _warning_rule: ColorRect
var _next_line := 0
var _line_timer := 0.0
var _all_shown := false
var _open_time := 0.0
var _closing := false
var _prior_mouse := Input.MOUSE_MODE_CAPTURED
var _density := 1.0
var _transition: Tween
var _shake_tween: Tween
var _sfx: Dictionary = {}


func _ready() -> void:
	layer = 26
	add_to_group("reading_modal")
	_build_ui()
	set_process(false)
	set_process_input(false)


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "NoteRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.hide()
	add_child(_root)

	_dim = ColorRect.new()
	_dim.name = "Dim"
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dim.color = Color(0.0, 0.0, 0.0, 0.65)
	_root.add_child(_dim)

	_sheet = Panel.new()
	_sheet.name = "Sheet"
	_sheet.set_anchors_preset(Control.PRESET_CENTER)
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.add_theme_stylebox_override("panel", UI.panel(PAPER, PAPER_EDGE))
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

	_kicker = UI.label(document_type, 15, NOTE_MUTE)
	_kicker.name = "DocumentType"
	_content.add_child(_kicker)
	_content.add_child(_make_rule())

	_scroll = ScrollContainer.new()
	_scroll.name = "NoteScroll"
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.mouse_force_pass_scroll_events = false
	var bar := _scroll.get_v_scroll_bar()
	bar.add_theme_stylebox_override("scroll", UI.panel(Color("#d9cbaa"), Color.TRANSPARENT, Vector2(4,0)))
	bar.add_theme_stylebox_override("grabber", UI.panel(Color("#79684c"), Color.TRANSPARENT, Vector2(4,0)))
	bar.add_theme_stylebox_override("grabber_highlight", UI.panel(NOTE_INK, Color.TRANSPARENT, Vector2(4,0)))
	bar.add_theme_stylebox_override("grabber_pressed", UI.panel(NOTE_INK, Color.TRANSPARENT, Vector2(4,0)))
	bar.changed.connect(_sync_hint)
	_content.add_child(_scroll)

	_lines_box = VBoxContainer.new()
	_lines_box.name = "Lines"
	_lines_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lines_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_lines_box)
	_content.add_child(_make_rule())

	var footer := HBoxContainer.new()
	footer.name = "Controls"
	footer.alignment = BoxContainer.ALIGNMENT_BEGIN
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_theme_constant_override("separation", 12)
	_content.add_child(footer)

	_action = Button.new()
	_action.name = "ReadAction"
	_action.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_action.pressed.connect(_read_action)
	footer.add_child(_action)
	_hint = UI.label("", 16, NOTE_MUTE)
	_hint.name = "KeyboardShortcuts"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	footer.add_child(_hint)

	_root.resized.connect(_fit)
	get_viewport().size_changed.connect(_fit)
	_fit()

	_add_sfx("open", Day0Data.SFX_PAPER_OPEN)
	_add_sfx("close", Day0Data.SFX_PAPER_CLOSE)
	_add_sfx("draft", Day0Data.SFX_DRAFT)
	_add_sfx("knock", Day0Data.SFX_KNOCK)


func _make_rule() -> ColorRect:
	var rule := ColorRect.new()
	rule.color = RULE
	rule.custom_minimum_size.y = 1.0
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rule


func _fit() -> void:
	var viewport_size := _root.size
	if viewport_size.x < 1.0 or viewport_size.y < 1.0:
		return
	# canvas_items/expand keeps the logical width at 1280 on narrow windows.
	# Compensate for its downscaling rather than letting the note become tiny.
	_density = UI.reading_density(_root)
	var available := (viewport_size - Vector2(40.0, 40.0)).max(Vector2.ZERO)
	var frame := (Vector2(626.0, 438.0) * _density).min(available)
	_sheet.offset_left = -frame.x * .5
	_sheet.offset_right = frame.x * .5
	_sheet.offset_top = -frame.y * .5
	_sheet.offset_bottom = frame.y * .5
	_sheet.pivot_offset = frame * .5
	for side in ["left","right"]:
		_margin.add_theme_constant_override("margin_" + side, roundi(34 * _density))
	for side in ["top","bottom"]:
		_margin.add_theme_constant_override("margin_" + side, roundi(21 * _density))
	_content.add_theme_constant_override("separation", roundi(10 * _density))
	_lines_box.add_theme_constant_override("separation", roundi(8 * _density))
	UI.type(_kicker, roundi(16 * _density), NOTE_MUTE, true, false)
	UI.type(_hint, roundi(17 * _density), NOTE_MUTE, false, false)
	UI.button(_action, roundi(20 * _density))
	_action.add_theme_constant_override("outline_size", 0)
	_action.add_theme_color_override("font_color", NOTE_INK)
	_action.add_theme_color_override("font_focus_color", NOTE_INK)
	_action.add_theme_color_override("font_hover_color", NOTE_INK)
	_action.add_theme_color_override("font_pressed_color", NOTE_INK)
	for state in ["normal", "hover", "pressed"]:
		var warm := Color("#dfcfaa") if state == "normal" else Color("#cdb88d")
		_action.add_theme_stylebox_override(state, UI.panel(warm, PAPER_EDGE, Vector2(9, 4)))
	var focus := UI.panel(Color.TRANSPARENT, NOTE_INK, Vector2(9, 4))
	focus.set_border_width_all(2)
	_action.add_theme_stylebox_override("focus", focus)
	_action.custom_minimum_size.y = roundi(43 * _density)
	for index in _labels.size():
		var label := _labels[index]
		var first := index == 0
		var last := dramatic_reveal and index == _labels.size() - 1
		var base_size := 47 if first else 25
		if last and not first:
			base_size = 28
		UI.type(label, roundi(base_size * _density * TapePreferences.text_scale), NOTE_INK, first or last, false)
		label.add_theme_constant_override("line_spacing", roundi(4 * _density))


func open(lines: Array[String]) -> void:
	if is_open:
		return
	is_open = true
	_closing = false
	_open_time = 0.0
	_next_line = 0
	_all_shown = not dramatic_reveal or lines.is_empty()
	_line_timer = FIRST_LINE_DELAY
	_kill_shake()
	_sheet.rotation_degrees = 0.0
	_labels.clear()
	for child in _lines_box.get_children():
		_lines_box.remove_child(child)
		child.queue_free()
	_warning_rule = null
	for index in lines.size():
		if dramatic_reveal and index > 0 and index == lines.size() - 1:
			_warning_rule = _make_rule()
			_warning_rule.name = "FinalLineRule"
			_warning_rule.modulate.a = 0.0
			_lines_box.add_child(_warning_rule)
		var label := UI.label(lines[index], 25)
		label.name = "Line%02d" % index
		label.modulate.a = 0.0 if dramatic_reveal else 1.0
		_lines_box.add_child(label)
		_labels.append(label)
	_fit()
	_scroll.scroll_vertical = 0
	_root.show()
	_mask_world_hud(true)
	_prior_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	set_process(true)
	set_process_input(true)
	_dim.modulate.a = 0.0
	_sheet.modulate.a = 0.0
	_action.disabled = false
	_sync_hint()
	UI.focus_if_live.call_deferred(_action.get_instance_id())
	_transition = create_tween().set_parallel(true)
	_transition.tween_property(_dim, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_SINE)
	_transition.tween_property(_sheet, "modulate:a", 1.0, 0.30).set_trans(Tween.TRANS_SINE)
	_play("open", 0.85, -12.0)


func _process(delta: float) -> void:
	_open_time += delta
	if _all_shown or _closing:
		return
	_line_timer -= delta
	if _line_timer > 0.0:
		return
	_reveal_line(_next_line, false)
	_next_line += 1
	_line_timer = LINE_INTERVAL
	if _next_line >= _labels.size():
		_all_shown = true
		_sync_hint()


func _reveal_line(index: int, immediate: bool) -> void:
	if index < 0 or index >= _labels.size():
		return
	var label := _labels[index]
	var duration := 0.08 if immediate else 0.34
	var fade := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	fade.tween_property(label, "modulate:a", 1.0, duration)
	if index == _labels.size() - 1:
		if is_instance_valid(_warning_rule):
			fade.tween_property(_warning_rule, "modulate:a", 1.0, duration)
		_play("draft", 0.7, -10.0)
		_play("knock", 0.78, -15.0)
		_shake_sheet()


func _sync_hint() -> void:
	if not is_instance_valid(_hint):
		return
	_action.text = "Закрыть" if _all_shown else "Показать целиком"
	var bar := _scroll.get_v_scroll_bar()
	var keys := "E / Enter / Esc" if _all_shown else "E / Enter    ·    Esc — закрыть"
	_hint.text = ("↑ ↓   ·   " if bar.max_value > bar.page + 1.0 else "") + keys


func _shake_sheet() -> void:
	_kill_shake()
	_shake_tween = create_tween()
	_shake_tween.tween_property(_sheet, "rotation_degrees", 0.55, 0.09)
	_shake_tween.tween_property(_sheet, "rotation_degrees", -0.30, 0.12)
	_shake_tween.tween_property(_sheet, "rotation_degrees", 0.0, 0.2)


func _kill_shake() -> void:
	if _shake_tween and _shake_tween.is_valid():
		_shake_tween.kill()
	_shake_tween = null


func _input(event: InputEvent) -> void:
	if not is_open or not event is InputEventKey or not event.pressed:
		return
	# The journal must not be opened under this full-screen reader.
	if event.keycode == KEY_TAB or event.physical_keycode == KEY_TAB or (InputMap.has_action("diary") and event.is_action("diary")):
		get_viewport().set_input_as_handled()
		return
	var dismiss := event.is_action_pressed("ui_cancel", true) or event.is_action_pressed("pause", true)
	if dismiss or event.is_action_pressed("interact", true) or event.is_action_pressed("ui_accept", true):
		get_viewport().set_input_as_handled()
		if not event.echo and _open_time >= MIN_OPEN_TIME and not _closing:
			if dismiss:
				close()
			else:
				_read_action()
		return
	var bar := _scroll.get_v_scroll_bar()
	match event.keycode:
		KEY_UP: bar.value -= 35 * _density
		KEY_DOWN: bar.value += 35 * _density
		KEY_PAGEUP: bar.value -= bar.page * .9
		KEY_PAGEDOWN: bar.value += bar.page * .9
		KEY_HOME: bar.value = bar.min_value
		KEY_END: bar.value = bar.max_value - bar.page
		_: return
	get_viewport().set_input_as_handled()


func _read_action() -> void:
	if not is_open or _closing or _open_time < MIN_OPEN_TIME:
		return
	if _all_shown:
		close()
		return
	for index in range(_next_line, _labels.size()):
		_reveal_line(index, true)
	_next_line = _labels.size()
	_all_shown = true
	_sync_hint()


func close() -> void:
	if not is_open or _closing:
		return
	_closing = true
	_action.disabled = true
	_kill_shake()
	if _transition and _transition.is_valid():
		_transition.kill()
	_play("close", 1.0, -16.0)
	_transition = create_tween().set_parallel(true)
	_transition.tween_property(_dim, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_SINE)
	_transition.tween_property(_sheet, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_SINE)
	await _transition.finished
	_root.hide()
	_mask_world_hud(false)
	_sheet.rotation_degrees = 0.0
	Input.mouse_mode = _prior_mouse
	is_open = false
	_closing = false
	set_process(false)
	set_process_input(false)
	closed.emit()


func _exit_tree() -> void:
	if is_open:
		_mask_world_hud(false)
		Input.mouse_mode = _prior_mouse


func _mask_world_hud(active: bool) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if is_instance_valid(player) and player.has_method("mask_world_hud"):
		player.mask_world_hud(active, get_instance_id())


func _add_sfx(key: String, path: String) -> void:
	var player := AudioStreamPlayer.new()
	player.name = "Sfx_" + key
	if ResourceLoader.exists(path):
		player.stream = load(path) as AudioStream
	add_child(player)
	_sfx[key] = player


func _play(key: String, pitch: float, db: float) -> void:
	var player: AudioStreamPlayer = _sfx.get(key)
	if player == null or player.stream == null:
		return
	player.pitch_scale = pitch
	player.volume_db = db
	player.play()
