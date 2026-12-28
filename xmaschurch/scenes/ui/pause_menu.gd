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
var _graphics_rows: VBoxContainer


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Above story/choice overlays, below the scene loading cover and F1.
	layer = 95
	add_to_group(&"gameplay_pause_menu")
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


func is_pause_open() -> bool:
	return _owns_pause


func open_menu() -> void:
	if _owns_pause or get_tree().paused or _click_guard:
		return
	_owns_pause = true
	_previous_mouse = Input.mouse_mode
	var focus: Control = get_viewport().gui_get_focus_owner()
	_previous_focus_id = focus.get_instance_id() if focus else 0
	_masked_player = get_tree().get_first_node_in_group("player")
	if is_instance_valid(_masked_player) and _masked_player.has_method("mask_world_hud"):
		_masked_player.mask_world_hud(true, get_instance_id())
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	show()
	_set_page("main")


func escape_menu() -> void:
	if _page == "graphics":
		_set_page("settings")
	elif _page != "main":
		_set_page("main")
	else:
		close_menu()


func close_menu() -> void:
	if not _owns_pause:
		return
	_owns_pause = false
	hide()
	if is_instance_valid(_masked_player) and _masked_player.has_method("mask_world_hud"):
		_masked_player.mask_world_hud(false, get_instance_id())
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
	_graphics_rows = null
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
			var graphics := _add_button("Графика", _set_page.bind("graphics"))
			graphics.name = "GraphicsSettings"
			_add_button("Назад", _set_page.bind("main"))
		"graphics":
			_heading.text = "Графика"
			_slot.add_child(UI.label("PSX-фильтр меняет только вид камеры, не разрешение.", 16, UI.DIM))
			var scroll := ScrollContainer.new()
			scroll.name = "GraphicsOptionsScroll"
			scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
			scroll.follow_focus = true
			scroll.custom_minimum_size.y = clampf(get_viewport().get_visible_rect().size.y * .37, 180.0, 300.0)
			scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_slot.add_child(scroll)
			_graphics_rows = VBoxContainer.new()
			_graphics_rows.add_theme_constant_override("separation", 6)
			_graphics_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			scroll.add_child(_graphics_rows)
			var profiles_ok := TapePreferences.supports_render_profiles()
			var profile := _graphics_option("RenderProfile", "Качество 3D",
				TapePreferences.render_profile_labels() if profiles_ok else [TapePreferences.RENDER_PROFILE_UNAVAILABLE],
				TapePreferences.render_profile_choices().find(TapePreferences.render_profile) if profiles_ok else 0, TapePreferences.set_render_profile)
			profile.disabled = not profiles_ok
			profile.tooltip_text = TapePreferences.RENDER_PROFILE_HINT if profiles_ok else TapePreferences.RENDER_PROFILE_UNAVAILABLE_HINT
			if profiles_ok:
				first = profile
			else:
				_navigation.erase(profile)
			var experiments_ok := TapePreferences.supports_temporal_experiments()
			var unavailable_hint := TapePreferences.temporal_experiment_unavailable_hint()
			var temporal := _graphics_option("TemporalAA", "Временное сглаживание",
				TapePreferences.TEMPORAL_AA_LABELS if experiments_ok else ["Недоступно"],
				int(TapePreferences.temporal_aa) if experiments_ok else 0, func(index: int):
					TapePreferences.set_temporal_aa(index == 1))
			temporal.disabled = not experiments_ok
			temporal.tooltip_text = TapePreferences.TEMPORAL_AA_HINT if experiments_ok else unavailable_hint
			var blur := _graphics_option("MotionBlur3D", "Размытие в движении",
				TapePreferences.MOTION_BLUR_LABELS if experiments_ok else ["Недоступно"],
				int(TapePreferences.motion_blur_3d) if experiments_ok else 0, func(index: int):
					TapePreferences.set_motion_blur_3d(index == 1))
			blur.disabled = not experiments_ok
			blur.tooltip_text = TapePreferences.MOTION_BLUR_HINT if experiments_ok else unavailable_hint
			if not experiments_ok:
				# Explicit focus links must skip unavailable controls.
				_navigation.erase(temporal)
				_navigation.erase(blur)
			var screen := _graphics_option("ScreenMode", "Режим окна", ["Как в игре", "Оконный", "Полноэкранный"],
				TapePreferences.screen_mode, func(index: int):
					TapePreferences.set_graphics(index, TapePreferences.vsync_mode, TapePreferences.frame_cap))
			if first == null:
				first = screen
			_graphics_option("VSyncMode", "Вертикальная синхронизация", ["Как в игре", "Включена", "Выключена"],
				TapePreferences.vsync_mode, func(index: int):
					TapePreferences.set_graphics(TapePreferences.screen_mode, index, TapePreferences.frame_cap))
			var fps_labels: Array[String] = ["Как в игре"]
			for fps: int in TapePreferences.FRAME_CAPS.slice(1):
				fps_labels.append("%d FPS" % fps)
			_graphics_option("FrameCap", "Ограничение частоты кадров", fps_labels,
				TapePreferences.FRAME_CAPS.find(TapePreferences.frame_cap), func(index: int):
					TapePreferences.set_graphics(TapePreferences.screen_mode, TapePreferences.vsync_mode,
						TapePreferences.FRAME_CAPS[index]))
			_graphics_option("ShadowMode", "Тени от источников света", ["Как в сцене", "Выключены"],
				TapePreferences.shadow_mode, func(index: int):
					TapePreferences.set_graphics_quality(&"shadow_mode", index))
			_graphics_option("FogPercent", "Плотность тумана", ["Как в сцене", "125%", "150%", "175%", "200%"],
				TapePreferences.FOG_LEVELS.find(TapePreferences.fog_percent), func(index: int):
					TapePreferences.set_graphics_quality(&"fog_percent", TapePreferences.FOG_LEVELS[index]))
			_graphics_option("CharacterMaterialMode", "Эффекты шейдеров персонажей", ["Как в игре", "Выключены"],
				TapePreferences.character_material_mode, func(index: int):
					TapePreferences.set_graphics_quality(&"character_material_mode", index))
			_graphics_option("PSXCamera", "PSX-фильтр камеры", ["Включён", "Выключен"],
				0 if TapePreferences.psx_camera_enabled else 1, func(index: int):
					TapePreferences.set_psx_camera(index == 0))
			var loading := _graphics_option("SceneLoadingMode", "Загрузка уровней", TapePreferences.LOAD_MODE_LABELS,
				TapePreferences.scene_loading_mode, TapePreferences.set_scene_loading_mode)
			loading.tooltip_text = TapePreferences.LOAD_MODE_HINT
			var tree_textures := _graphics_option("TreeTextureStreaming", "Потоковые текстуры деревьев",
				TapePreferences.TREE_STREAMING_LABELS, int(TapePreferences.tree_texture_streaming),
				func(index: int): TapePreferences.set_tree_texture_streaming(index == 1))
			tree_textures.tooltip_text = TapePreferences.TREE_STREAMING_HINT
			var reset := _add_button("Восстановить настройки графики", func():
				TapePreferences.reset_graphics()
				_set_page("graphics")
			)
			reset.name = "ResetGraphics"
			_add_button("Назад", _set_page.bind("settings"))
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


func _graphics_option(node_name: String, title: String, choices: Array, active: int, callback: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_graphics_rows.add_child(row)
	var caption := UI.label(title, 18, UI.DIM)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(caption)
	var option := OptionButton.new()
	option.name = node_name
	option.tooltip_text = title
	UI.button(option, 18)
	for choice: String in choices:
		option.add_item(choice)
	option.select(maxi(active, 0))
	option.item_selected.connect(callback)
	row.add_child(option)
	_navigation.append(option)
	return option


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
		if is_instance_valid(_masked_player) and _masked_player.has_method("mask_world_hud"):
			_masked_player.mask_world_hud(false, get_instance_id())
		get_tree().paused = false
