extends CanvasLayer

const UI := preload("res://scenes/ui/tape_ui.gd")
var _page := "main"
var _owns_pause := false
var _previous_mouse := Input.MOUSE_MODE_CAPTURED
var _previous_focus_id := 0
var _slot: VBoxContainer
var _heading: Label
var _kicker: Label
var _scrim: ColorRect
var _panel: PanelContainer
var _click_guard := false
var _masked_player: Node
var _navigation: Array[Control] = []


func _ready() -> void:
	hide()
	_build()


func _build() -> void:
	_scrim = ColorRect.new()
	_scrim.name = "PauseScrim"
	_scrim.color = Color(0,0,0,.55)
	_scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_scrim)
	_panel = PanelContainer.new()
	_panel.name = "PauseContents"
	_panel.anchor_left = .13
	_panel.anchor_right = .65
	_panel.anchor_top = .13
	_panel.anchor_bottom = .86
	_panel.grow_vertical = Control.GROW_DIRECTION_END
	_panel.add_theme_stylebox_override("panel", UI.panel(Color.BLACK, Color.TRANSPARENT, Vector2(22,18)))
	add_child(_panel)
	var contents := VBoxContainer.new()
	contents.add_theme_constant_override("separation", 14)
	_panel.add_child(contents)
	_kicker = UI.label("XMASCHURCH  /  01", 14, UI.EMPHASIS)
	_heading = UI.label("Пауза", 54, UI.INK, true)
	contents.add_child(_kicker)
	contents.add_child(_heading)
	_slot = VBoxContainer.new()
	_slot.add_theme_constant_override("separation", 6)
	contents.add_child(_slot)


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed("pause") or event.is_echo():
		return
	if _owns_pause:
		get_viewport().set_input_as_handled()
		escape_menu()
		return
	# The note owns Escape even when opened by a fixture or script without
	# going through the player's movement lock first.
	for reader in get_tree().get_nodes_in_group("reading_modal"):
		if reader.is_open:
			return
	var diary := get_parent().get_node_or_null("Дневник")
	if diary and diary.is_open:
		get_viewport().set_input_as_handled()
		diary.close()
		return
	var player := get_tree().get_first_node_in_group("player")
	# Cinematics and explicit choices own their controls. The ladder is
	# different: its entire clock runs in pausable physics.
	var roof := get_parent().get_parent().get_node_or_null("Двор/Леса")
	var ladder_active: bool = roof != null and roof.stage != roof.Stage.IDLE
	var scene := get_parent()
	var local_pause: bool = scene != null and scene.has_method("allows_locked_pause") and scene.allows_locked_pause()
	local_pause = local_pause or (is_instance_valid(player) and player.has_method("allows_scripted_pause") and player.allows_scripted_pause())
	if not player or not player.can_process() or (not player.can_move and not ladder_active and not local_pause) or player.is_fading or get_tree().paused:
		return
	get_viewport().set_input_as_handled()
	open_menu()


func open_menu() -> void:
	if _owns_pause or get_tree().paused or _click_guard:
		return
	_owns_pause = true
	_previous_mouse = Input.mouse_mode
	var focus: Control = get_viewport().gui_get_focus_owner()
	_previous_focus_id = focus.get_instance_id() if focus else 0
	_masked_player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(_masked_player):
		_masked_player.mask_world_hud(true)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()
	_set_page("main")


func escape_menu() -> void:
	if _page != "main":
		_set_page("main")
	else:
		close_menu()


func close_menu() -> void:
	if not _owns_pause:
		return
	_owns_pause = false
	hide()
	if is_instance_valid(_masked_player):
		_masked_player.mask_world_hud(false)
	_masked_player = null
	get_tree().paused = false
	Input.mouse_mode = _previous_mouse
	# Pause owns focus temporarily; return it to a surviving dialogue option.
	if _previous_focus_id != 0:
		UI.focus_if_live(_previous_focus_id)
		_previous_focus_id = 0


func _set_page(page: String) -> void:
	_page = page
	_kicker.text = "XMASCHURCH  /  ДЕНЬ %02d" % GameState.day
	_navigation.clear()
	for child in _slot.get_children():
		_slot.remove_child(child)
		child.queue_free()
	var first: Control
	match page:
		"settings":
			_heading.text = "Настройки"
			first = _slider("Громкость", 0, 1, .05, TapePreferences.sound, func(v): TapePreferences.sound = v, "%")
			_slider("Чувствительность мыши", .5, 1.75, .05, TapePreferences.look, func(v): TapePreferences.look = v, "×")
			_slider("Размер субтитров", .85, 1.30, .05, TapePreferences.text_scale, func(v): TapePreferences.text_scale = v, "×")
			var speed := _slider("Скорость печати", TapePreferences.TEXT_SPEED_MIN, TapePreferences.TEXT_SPEED_MAX,
				.05, TapePreferences.text_speed, func(v): TapePreferences.text_speed = v, "%")
			speed.name = "TextSpeed"
			speed.tooltip_text = "Темп появления реплик и мыслей. На ручное переключение не влияет."
			var aim := _add_button("Точка прицела: " + ("вкл." if TapePreferences.aim else "выкл."), Callable())
			aim.pressed.connect(func():
				TapePreferences.aim = not TapePreferences.aim
				TapePreferences.save()
				aim.text = "Точка прицела: " + ("вкл." if TapePreferences.aim else "выкл.")
			)
			_add_button("Назад", _set_page.bind("main"))
		"controls":
			_heading.text = "Управление"
			for text in ["W A S D   Ходить", "Мышь   Смотреть", "E / ЛКМ   Взаимодействовать", "Tab   Дневник", "↑ / ↓ и Enter   Выбор", "Esc   Назад / пауза"]:
				_slot.add_child(UI.label(text,19,UI.INK))
			first = _add_button("Назад", _set_page.bind("main"))
		"quit":
			_heading.text = "Выйти из игры?"
			_slot.add_child(UI.label("Несохранённый прогресс текущего сеанса будет потерян.",18,UI.DIM))
			first = _add_button("Остаться", _set_page.bind("main"))
			_add_button("Выйти", _quit)
		_:
			_heading.text = "Пауза"
			first = _add_button("Продолжить", close_menu)
			_add_button("Настройки", _set_page.bind("settings"))
			_add_button("Управление", _set_page.bind("controls"))
			_add_button("Выйти", _set_page.bind("quit"))
	UI.vertical_navigation(_navigation)
	if first:
		UI.focus_if_live.call_deferred(first.get_instance_id())


func _add_button(text: String, callback: Callable) -> Button:
	var btn := Button.new()
	btn.text = text
	UI.button(btn, 20)
	_slot.add_child(btn)
	_navigation.append(btn)
	if callback.is_valid():
		btn.pressed.connect(callback)
	return btn


func _slider(title: String, min_value: float, max_value: float, step: float, active: float, set_value: Callable, unit: String) -> HSlider:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 4)
	_slot.add_child(group)
	var row := HBoxContainer.new()
	group.add_child(row)
	var caption := UI.label(title,18,UI.DIM)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value := UI.label(_format(active, unit),18,UI.EMPHASIS)
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	value.custom_minimum_size.x = 94
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(caption)
	row.add_child(value)
	var slider := HSlider.new()
	slider.min_value = min_value
	slider.max_value = max_value
	slider.step = step
	slider.value = active
	slider.custom_minimum_size = Vector2(100,24)
	slider.add_theme_stylebox_override("slider", UI.panel(Color("#3b3b3b"), Color.TRANSPARENT, Vector2(0,2)))
	slider.add_theme_stylebox_override("grabber_area", UI.panel(Color("#8b8b8b")))
	slider.add_theme_stylebox_override("grabber_area_highlight", UI.panel(UI.EMPHASIS))
	slider.value_changed.connect(func(v: float):
		value.text = _format(v, unit)
		set_value.call(v)
		TapePreferences.save()
	)
	group.add_child(slider)
	_navigation.append(slider)
	return slider


func _format(value: float, unit: String) -> String:
	return str(roundi(value*100)) + "%" if unit == "%" else "%.2f×" % value


func _quit() -> void:
	_click_guard = true
	get_tree().quit()


func _exit_tree() -> void:
	if _owns_pause and get_tree():
		get_tree().paused = false
