extends Node

## Debug-меню (автозагрузка): F1 — открыть/закрыть.
## Список локаций берётся из data/debug_locations.json (без хардкода координат в коде).
## Позволяет: прыгать в любую точку/сцену (с выставлением дня/фазы GameState),
## мгновенно перезапускать игру в любой точке (▶ — quickstart через user://debug_quickstart.json),
## переключать день/фазу, выбор в бане, спавнить Demon Girl (3D) перед игроком,
## сохранять текущую позицию как точку (user://debug_bookmarks.json) и показывать координаты.

const LOCATIONS_PATH := "res://data/debug_locations.json"
const BOOKMARKS_PATH := "user://debug_bookmarks.json"
const QUICKSTART_PATH := "user://debug_quickstart.json"
const START_MENU := "user://start_in_debug.cfg"
var _tour_index := -1
var _tour_world: WeakRef
var _tour: Array[Dictionary] = []
const STARTUP := "res://scenes/ui/startup.tscn"
const TITLE_SCREEN := "res://scenes/ui/main_menu/main_menu.tscn"
const PAUSE_MENU := "res://scenes/ui/pause_menu.tscn"
var _pause_after_transition := false
var _last_destination: PackedScene
var _loading := Label.new()
var _loading_cover := ColorRect.new()
var _old_mouse := Input.MOUSE_MODE_CAPTURED
var _owns_pause := false
const QUICKSTART_ARG := "--quickstart"
const CHURCH_SCENE := "res://main.tscn"
const DIALOGUE_UI_PREVIEW := "res://scenes/ui/dialogue_ui_preview.gd"
const DEMON_GIRL_3D_SCENE := "res://scenes/characters/demon_girl_3d.tscn"

var _locations: Array[Dictionary] = []
var _bookmarks: Array[Dictionary] = []

var _ui: CanvasLayer = null
var _list_vbox: VBoxContainer = null
var _search: LineEdit = null
var _status_label: Label = null
var _coords_label: Label = null
var _coords_layer: CanvasLayer = null
var _day_buttons: Dictionary = {}
var _phase_buttons: Dictionary = {}
var _coords_check: CheckBox = null
var _demon_girl_check: CheckBox = null
var _demon_girl: Node3D = null
var _menu_open: bool = false
var _prev_can_move: bool = true
var _coords_visible: bool = false
var _jump_in_progress: bool = false
var _sauna_pending := false
var _jump_applies_debug_state := false
var _filter_text: String = ""
var _dialogue_preview: Node
var _camera_lab: Node


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false) # Coordinate HUD is the only per-frame debug task.
	# Do not build the full location catalogue on ordinary startup.
	# Release debug-only resource retention when a story handoff takes over.
	SceneHandoff.destination_drawn.connect(_release_debug_scene_cache)
	var layer := CanvasLayer.new()
	layer.layer = 110
	add_child(layer)
	layer.add_child(_loading_cover)
	_loading_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_cover.color = Color(0.032, 0.042, 0.065)
	_loading_cover.hide()
	_loading_cover.add_child(_loading)
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_loading.mouse_filter = Control.MOUSE_FILTER_STOP
	_loading.add_theme_constant_override("outline_size", 7)
	call_deferred("_start_project")


func _ensure_debug_ui() -> void:
	if _ui != null:
		return
	_load_locations()
	_tour = _locations.filter(func(e: Dictionary): return e.get("cemetery_tour", false))
	_load_bookmarks()
	_build_ui()
	_build_coords_hud()
	_refresh_day_phase_buttons()


func _release_debug_scene_cache(_destination: String) -> void:
	_last_destination = null


func _start_enabled() -> bool:
	var config := ConfigFile.new()
	return config.load(START_MENU) == OK and config.get_value("debug", "open", false)


func _at_start() -> bool:
	var scene := get_tree().current_scene
	return scene != null and scene.scene_file_path == STARTUP


func _start_project() -> void:
	# Explicit scene launches and test runners own their start state.
	if not _at_start():
		return
	if OS.is_debug_build() and (OS.get_cmdline_args() + OS.get_cmdline_user_args()).has(QUICKSTART_ARG) and FileAccess.file_exists(QUICKSTART_PATH):
		var data: Variant = _read_json(QUICKSTART_PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(QUICKSTART_PATH))
		if data is Dictionary and data.get("entry") is Dictionary:
			_go_to(data.entry)
			return
	if OS.is_debug_build() and _start_enabled():
		toggle_menu(true)
	else:
		_go_to({"scene": TITLE_SCREEN, "title": "Главное меню"}, false)


func _input(event: InputEvent) -> void:
	if is_instance_valid(_camera_lab) and _camera_lab.active:
		_camera_lab.route_input(event)
		return
	if is_pause_press(event):
		if _jump_in_progress or SceneHandoff.busy:
			defer_pause_after_transition()
			get_viewport().set_input_as_handled()
		elif _route_pause_press():
			get_viewport().set_input_as_handled()
		return
	if _jump_in_progress:
		get_viewport().set_input_as_handled()
		return
	if SceneHandoff.busy or not OS.is_debug_build():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F1:
		toggle_menu()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode in [KEY_F2,KEY_F3]:
		if _in_tour() and not get_tree().paused:
			var step := 1 if event.keycode == KEY_F3 else -1
			_go_to(_tour[posmod(_tour_index+step,_tour.size())])
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F7:
		_toggle_dialogue_ui_preview()
		get_viewport().set_input_as_handled()


func is_pause_press(event: InputEvent) -> bool:
	return not event.is_echo() and (event.is_action_pressed(&"pause") or (
		event is InputEventKey and event.pressed and (
			event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE)))


func defer_pause_after_transition() -> void:
	# Do not freeze a half-entered scene. Honour the key once the technical
	# loading cover relinquishes input, including a recoverable load failure.
	if _pause_after_transition:
		return
	_pause_after_transition = true
	while _jump_in_progress or SceneHandoff.busy:
		await get_tree().process_frame
	_pause_after_transition = false
	_route_pause_press()


func _route_pause_press() -> bool:
	if _menu_open:
		toggle_menu(false)
		return true
	if is_instance_valid(_dialogue_preview):
		_toggle_dialogue_ui_preview()
		return true
	var menu := get_tree().get_first_node_in_group(&"gameplay_pause_menu")
	if is_instance_valid(menu) and menu.is_pause_open():
		menu.escape_menu()
		return true
	var current := get_tree().current_scene
	if get_tree().paused or _at_start() or (current != null and current.scene_file_path == TITLE_SCREEN):
		return false
	# These reversible controls own Escape as Back, not as an in-world pause.
	for reader in get_tree().get_nodes_in_group(&"reading_modal"):
		if reader.is_open:
			return false
	for overlay in get_tree().get_nodes_in_group(&"local_escape_overlay"):
		if (overlay is CanvasItem and overlay.is_visible_in_tree()) or (overlay is CanvasLayer and overlay.visible):
			return false
	var diary := _find_in_scene("Дневник")
	if is_instance_valid(diary) and diary.is_open:
		diary.close()
		return true
	if not is_instance_valid(menu):
		var scene := get_tree().current_scene
		if not is_instance_valid(scene):
			return false
		# Dreams and endings without a local pause layer use the same menu.
		var packed := load(PAUSE_MENU) as PackedScene
		if not packed:
			return false
		menu = packed.instantiate()
		scene.add_child(menu)
	menu.open_menu()
	return menu.is_pause_open()


func _toggle_dialogue_ui_preview() -> void:
	if not OS.is_debug_build():
		return
	if is_instance_valid(_dialogue_preview):
		_dialogue_preview.queue_free()
		_dialogue_preview = null
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	var preview_script := load(DIALOGUE_UI_PREVIEW) as GDScript
	if not preview_script:
		return
	_dialogue_preview = preview_script.new()
	scene.add_child(_dialogue_preview)
	_dialogue_preview.start_preview()


# ---------------------------------------------------------------- данные

func _load_locations() -> void:
	_locations.clear()
	var data: Variant = _read_json(LOCATIONS_PATH)
	if data is Dictionary and data.has("locations") and data["locations"] is Array:
		for e in data["locations"]:
			if e is Dictionary:
				_locations.append(e)


func _load_bookmarks() -> void:
	_bookmarks.clear()
	var data: Variant = _read_json(BOOKMARKS_PATH)
	if data is Dictionary and data.has("bookmarks") and data["bookmarks"] is Array:
		for e in data["bookmarks"]:
			if e is Dictionary:
				_bookmarks.append(e)


func _save_bookmarks() -> void:
	var f := FileAccess.open(BOOKMARKS_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"bookmarks": _bookmarks}, "\t"))


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	return JSON.parse_string(f.get_as_text())


# ---------------------------------------------------------------- UI

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 105
	_ui.visible = false
	add_child(_ui)

	var dim := ColorRect.new()
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0.0, 0.0, 0.0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_ui.add_child(dim)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.0
	panel.anchor_right = 0.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = 20.0
	panel.offset_right = 660.0
	panel.offset_top = 20.0
	panel.offset_bottom = -20.0
	_ui.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	panel.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	# Заголовок
	var header := HBoxContainer.new()
	root.add_child(header)
	var title := Label.new()
	title.text = "DEBUG — локации  (F1 — открыть/закрыть)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "Закрыть"
	close_btn.pressed.connect(func(): toggle_menu(false))
	header.add_child(close_btn)

	var startup := CheckButton.new()
	startup.text = "При запуске открывать F1 без вступления"
	startup.button_pressed = _start_enabled()
	startup.toggled.connect(func(on: bool):
		var config := ConfigFile.new()
		config.set_value("debug", "open", on)
		if config.save(START_MENU) != OK:
			startup.set_pressed_no_signal(not on)
			_set_status("Не удалось сохранить настройку запуска")
	)
	root.add_child(startup)

	if OS.is_debug_build():
		var photo_btn := Button.new()
		photo_btn.name = "CameraLabButton"
		photo_btn.text = "Фоторежим / Noclip камеры"
		photo_btn.tooltip_text = "Свободный полёт и настройки объектива, без смещения игрока"
		photo_btn.pressed.connect(_open_camera_lab)
		root.add_child(photo_btn)

	# Поиск
	_search = LineEdit.new()
	_search.placeholder_text = "Поиск локации..."
	_search.clear_button_enabled = true
	_search.text_changed.connect(_on_search_changed)
	root.add_child(_search)

	# Список локаций
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)

	_list_vbox = VBoxContainer.new()
	_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_vbox.add_theme_constant_override("separation", 4)
	scroll.add_child(_list_vbox)

	# Статус
	_status_label = Label.new()
	_status_label.text = ""
	_status_label.modulate = Color(1.0, 0.9, 0.6)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_status_label)

	# --- Футер: состояние игры ---
	var state_flow := HFlowContainer.new()
	state_flow.add_theme_constant_override("h_separation", 6)
	state_flow.add_theme_constant_override("v_separation", 4)
	root.add_child(state_flow)

	var day_lbl := Label.new()
	day_lbl.text = "День:"
	state_flow.add_child(day_lbl)
	for d in range(4):
		var b := Button.new()
		b.text = str(d)
		b.custom_minimum_size = Vector2(34, 0)
		b.toggle_mode = true
		b.pressed.connect(_on_day_pressed.bind(d))
		state_flow.add_child(b)
		_day_buttons[d] = b

	var phase_lbl := Label.new()
	phase_lbl.text = "  Фаза:"
	state_flow.add_child(phase_lbl)
	for pname in ["day", "evening", "night"]:
		var pb := Button.new()
		pb.text = _phase_title(pname)
		pb.toggle_mode = true
		pb.pressed.connect(_on_phase_pressed.bind(pname))
		state_flow.add_child(pb)
		_phase_buttons[pname] = pb

	var next_btn := Button.new()
	next_btn.text = "+1 фаза"
	next_btn.pressed.connect(_on_next_phase)
	state_flow.add_child(next_btn)

	# --- Футер: действия ---
	var action_flow := HFlowContainer.new()
	action_flow.add_theme_constant_override("h_separation", 6)
	action_flow.add_theme_constant_override("v_separation", 4)
	root.add_child(action_flow)

	var tasks_btn := Button.new()
	tasks_btn.text = "Все задачи ✓"
	tasks_btn.pressed.connect(_on_complete_all_tasks)
	action_flow.add_child(tasks_btn)

	var reset_btn := Button.new()
	reset_btn.text = "Сброс прогресса"
	reset_btn.pressed.connect(_on_reset_progress)
	action_flow.add_child(reset_btn)

	var save_btn := Button.new()
	save_btn.text = "Запомнить позицию"
	save_btn.pressed.connect(_on_save_bookmark)
	action_flow.add_child(save_btn)

	var launch_here_btn := Button.new()
	launch_here_btn.text = "▶ Запуск отсюда"
	launch_here_btn.tooltip_text = "Мгновенно перезапустить игру в текущей точке (позиция, день, фаза)"
	launch_here_btn.pressed.connect(_on_launch_from_here)
	action_flow.add_child(launch_here_btn)

	_demon_girl_check = CheckBox.new()
	_demon_girl_check.text = "Demon Girl (3D)"
	_demon_girl_check.tooltip_text = "Заспавнить 2.5D-риг Demon Girl в мире перед игроком (билборд, свет, normal map)"
	_demon_girl_check.toggled.connect(_on_demon_girl_toggled)
	action_flow.add_child(_demon_girl_check)

	var emotion_btn := Button.new()
	emotion_btn.text = "Сменить эмоцию"
	emotion_btn.pressed.connect(func() -> void:
		if not is_instance_valid(_demon_girl):
			_demon_girl_check.button_pressed = true
		elif _demon_girl.has_method("next_emotion"):
			_demon_girl.call("next_emotion")
	)
	action_flow.add_child(emotion_btn)

	var dialogue_preview_btn := Button.new()
	dialogue_preview_btn.text = "Тест диалога (F7)"
	dialogue_preview_btn.tooltip_text = "Показать экранно-привязанный HUD рядом с NPC; F8 — варианты ответа"
	dialogue_preview_btn.pressed.connect(_toggle_dialogue_ui_preview)
	action_flow.add_child(dialogue_preview_btn)

	_coords_check = CheckBox.new()
	_coords_check.text = "Координаты"
	_coords_check.toggled.connect(_on_coords_toggled)
	action_flow.add_child(_coords_check)

	var sauna_button := Button.new()
	sauna_button.text = "Выбор в бане (debug)"
	sauna_button.pressed.connect(_on_sauna_pressed)
	action_flow.add_child(sauna_button)

	_rebuild_list()


func _build_coords_hud() -> void:
	_coords_layer = CanvasLayer.new()
	_coords_layer.layer = 59
	add_child(_coords_layer)
	_coords_label = Label.new()
	_coords_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_coords_label.offset_left = 12.0
	_coords_label.offset_top = -32.0
	_coords_label.offset_bottom = -8.0
	_coords_label.offset_right = 520.0
	_coords_label.add_theme_color_override("font_color", Color(0.85, 1.0, 0.85, 0.95))
	_coords_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_coords_label.add_theme_constant_override("outline_size", 4)
	_coords_label.visible = false
	_coords_layer.add_child(_coords_label)


func _rebuild_list() -> void:
	for c in _list_vbox.get_children():
		_list_vbox.remove_child(c)
		c.queue_free()

	var groups: Array = []
	var by_group: Dictionary = {}
	for entry in _locations:
		var g: String = str(entry.get("group", "Разное"))
		if not by_group.has(g):
			by_group[g] = []
			groups.append(g)
		by_group[g].append(entry)

	for g in groups:
		_add_group_header(g)
		for entry in by_group[g]:
			_add_location_button(entry)

	if not _bookmarks.is_empty():
		_add_group_header("Мои точки (сохранённые)")
		for i in range(_bookmarks.size()):
			_add_bookmark_row(i)

	_apply_filter()


func _add_group_header(text: String) -> void:
	var lbl := Label.new()
	lbl.text = "— " + text + " —"
	lbl.modulate = Color(0.75, 0.85, 1.0)
	lbl.add_theme_constant_override("outline_size", 3)
	_list_vbox.add_child(lbl)


func _add_location_button(entry: Dictionary) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_list_vbox.add_child(row)

	var btn := Button.new()
	btn.text = str(entry.get("title", entry.get("id", "?")))
	btn.clip_text = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.tooltip_text = _entry_tooltip(entry)
	btn.pressed.connect(_on_location_pressed.bind(entry))
	row.add_child(btn)

	var launch := Button.new()
	launch.text = "▶"
	launch.tooltip_text = "Мгновенный запуск игры в этой точке"
	launch.custom_minimum_size = Vector2(32, 0)
	launch.pressed.connect(_on_launch_quickstart.bind(entry))
	row.add_child(launch)


func _add_bookmark_row(index: int) -> void:
	var entry: Dictionary = _bookmarks[index]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	_list_vbox.add_child(row)

	var btn := Button.new()
	btn.text = str(entry.get("title", "Точка %d" % (index + 1)))
	btn.clip_text = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.tooltip_text = _entry_tooltip(entry)
	btn.pressed.connect(_on_location_pressed.bind(entry))
	row.add_child(btn)

	var launch := Button.new()
	launch.text = "▶"
	launch.tooltip_text = "Мгновенный запуск игры в этой точке"
	launch.custom_minimum_size = Vector2(32, 0)
	launch.pressed.connect(_on_launch_quickstart.bind(entry))
	row.add_child(launch)

	var del := Button.new()
	del.text = "×"
	del.tooltip_text = "Удалить точку"
	del.custom_minimum_size = Vector2(32, 0)
	del.pressed.connect(_on_delete_bookmark.bind(index))
	row.add_child(del)


func _entry_tooltip(entry: Dictionary) -> String:
	var parts: Array[String] = []
	parts.append(str(entry.get("scene", "")))
	if entry.has("day"):
		parts.append("день %s, %s" % [str(entry.get("day", 0)), _phase_title(str(entry.get("phase", "day")))])
	if entry.has("spawn_node"):
		parts.append("нод: " + str(entry["spawn_node"]))
	if entry.has("ending"):
		parts.append("концовка: " + str(entry["ending"]))
	if entry.has("day0_stage"):
		parts.append("этап Дня 0: " + str(entry["day0_stage"]))
	return "\n".join(parts)


func _on_search_changed(text: String) -> void:
	_filter_text = text.strip_edges().to_lower()
	_apply_filter()


func _apply_filter() -> void:
	# Двухпроходная фильтрация: скрываем кнопки/строки без совпадения,
	# заголовок группы показываем, только если под ним есть видимые кнопки.
	var last_header: Label = null
	var group_has_visible := false
	for c in _list_vbox.get_children():
		if c is Label:
			if last_header != null:
				last_header.visible = group_has_visible
			last_header = c
			last_header.set_meta("is_header", true)
			group_has_visible = false
			continue
		var text := ""
		if c is Button:
			text = (c as Button).text
		elif c is HBoxContainer:
			var first := c.get_child(0) if c.get_child_count() > 0 else null
			if first is Button:
				text = (first as Button).text
		var match := _filter_text.is_empty() or text.to_lower().contains(_filter_text)
		c.visible = match
		if match:
			group_has_visible = true
	if last_header != null:
		last_header.visible = group_has_visible


# ---------------------------------------------------------------- меню

func _open_camera_lab() -> void:
	if not OS.is_debug_build() or not _menu_open or _jump_in_progress or SceneHandoff.busy:
		return
	if _at_start() or get_viewport().get_camera_3d() == null or get_tree().current_scene.scene_file_path.begins_with("res://scenes/ui/"):
		_set_status("Сначала выберите игровую локацию")
		return
	if not is_instance_valid(_camera_lab):
		var lab_script := load("res://scripts/debug_camera_lab.gd") as GDScript
		_camera_lab = lab_script.new()
		_camera_lab.name = "CameraLab"
		add_child(_camera_lab)
		_camera_lab.return_to_locations.connect(func(): toggle_menu(true))
	# Restore the normal input and pause ownership first. No frame or story
	# update occurs between closing F1 and freezing the free camera.
	toggle_menu(false)
	if not _camera_lab.start(_get_player()):
		toggle_menu(true)
		_set_status("Свободная камера пока недоступна")



func toggle_menu(force: Variant = null) -> void:
	if not OS.is_debug_build():
		return
	var want_open: bool = (not _menu_open) if force == null else bool(force)
	if want_open == _menu_open:
		return
	if not want_open and _at_start() and not _jump_in_progress:
		_go_to({"scene": CHURCH_SCENE, "pos": [0.,.1,10.7], "title": "Храм"})
		return
	if want_open:
		_ensure_debug_ui()
	_menu_open = want_open
	_ui.visible = _menu_open
	if _menu_open:
		_old_mouse = Input.mouse_mode
		_owns_pause = not get_tree().paused
		if _owns_pause:
			get_tree().paused = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var player := _get_player()
		if player and "can_move" in player:
			_prev_can_move = bool(player.get("can_move"))
			player.set("can_move", false)
		_refresh_day_phase_buttons()
		_refresh_flag_checks()
		if _search:
			_search.grab_focus()
	else:
		var player := _get_player()
		if player and "can_move" in player:
			player.set("can_move", _prev_can_move)
		if _owns_pause:
			get_tree().paused = false
		_owns_pause = false
		Input.mouse_mode = _old_mouse


func _set_status(text: String) -> void:
	if _status_label:
		_status_label.text = text


# ---------------------------------------------------------------- переходы

func _on_location_pressed(entry: Dictionary) -> void:
	_go_to(entry)


func is_debug_spawn() -> bool:
	return _jump_in_progress and _jump_applies_debug_state


func _in_tour() -> bool:
	return _tour_index >= 0 and GameState.day == 1 and _tour_world != null and _tour_world.get_ref() == get_tree().current_scene and get_tree().current_scene != null


func _load_destination(path: String) -> PackedScene:
	if _last_destination and _last_destination.resource_path == path:
		return _last_destination
	if not ResourceLoader.exists(path,"PackedScene"):
		return null
	# Keep the cover responsive at cold project startup and F1 jumps.
	# A story lead-in may already own a request for this destination.
	var status := ResourceLoader.load_threaded_get_status(path)
	if status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		if ResourceLoader.load_threaded_request(path, "PackedScene", false) != OK:
			return load(path) as PackedScene
		status = ResourceLoader.load_threaded_get_status(path)
	while status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
		status = ResourceLoader.load_threaded_get_status(path)
	if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		var result := ResourceLoader.load_threaded_get(path) as PackedScene
		if result != null:
			return result
	# Keep the known-safe synchronous route for machines/import edge cases
	# where nested preloads occasionally fail in the background loader.
	return load(path) as PackedScene


func _go_to(entry: Dictionary, apply_debug_state := true) -> void:
	if apply_debug_state and not OS.is_debug_build():
		return
	if is_instance_valid(_camera_lab) and _camera_lab.active:
		_camera_lab.stop()
	if _jump_in_progress:
		return
	_jump_in_progress = true
	_jump_applies_debug_state = apply_debug_state

	var target_scene: String = str(entry.get("scene", ""))
	# Старые пользовательские закладки сохраняют исходный путь.
	if target_scene == "res://scenes/church/church_graybox.tscn":
		target_scene = CHURCH_SCENE
	if target_scene.is_empty():
		target_scene = get_tree().current_scene.scene_file_path if get_tree().current_scene else CHURCH_SCENE

	var index := _tour.find(entry)
	if index >= 0 and _in_tour() and _get_player() and (_prev_can_move if _menu_open else _get_player().get("can_move")):
		toggle_menu(false)
		GameState.set_phase(_phase_from_name(entry.phase))
		get_tree().current_scene.get_node("%Небо и туман").snap_to_phase()
	else:
		# Keep the current scene and menu intact until the target is available.
		_loading.text = "Загрузка · " + str(entry.get("title", "Сцена"))
		_loading_cover.show()
		await get_tree().process_frame
		var packed := await _load_destination(target_scene)
		if not packed or not packed.can_instantiate():
			_jump_failed("Не удалось открыть " + target_scene)
			return
		# Instantiate off-tree: if it fails, keep the current world and state.
		var destination := packed.instantiate()
		if not is_instance_valid(destination):
			_jump_failed("Не удалось создать " + target_scene)
			return
		_last_destination = packed
		var tree := get_tree()
		toggle_menu(false)
		tree.unload_current_scene()
		# The detached scene still owns GameState signal listeners until
		# this frame ends. Apply debug state only once those are gone, but
		# before the destination runs _enter_tree/_ready.
		await tree.process_frame
		if apply_debug_state:
			_apply_game_state(entry)
		if tree.change_scene_to_node(destination) != OK:
			destination.queue_free()
			_jump_failed("Не удалось открыть " + target_scene)
			return
		_demon_girl = null
		await get_tree().scene_changed
		await get_tree().process_frame
	_tour_index = index
	_tour_world = weakref(get_tree().current_scene) if index >= 0 else null

	var player := _get_player()
	if player:
		if entry.get("day0_stage","") == "outside":
			player.show_temp_hint("Надо поискать кого-то главного снаружи",3.7)
		if index >= 0:
			player.clear_temp_hint()
			player.set_phase_thoughts_enabled(false)
			player.set_hud_suppressed(true)
		var pos: Variant = _resolve_spawn(entry)
		if pos != null:
			var pos_vec: Vector3 = pos
			if player is CharacterBody3D:
				(player as CharacterBody3D).velocity = Vector3.ZERO
			player.global_position = pos_vec
			player.rotation.y = float(entry.get("yaw", 0.0))
			var head := player.find_child("Head", true, false)
			if head is Node3D:
				(head as Node3D).rotation.x = 0.0
			if player.has_method("reset_physics_interpolation"):
				player.reset_physics_interpolation()
			var tracker := player.get_node_or_null("Head/PlayerPhantomCamera")
			if tracker:
				tracker.teleport_position()

	_apply_flags(entry)
	_refresh_day_phase_buttons()
	_refresh_flag_checks()
	_loading_cover.hide()
	_set_status("")
	_jump_in_progress = false


func _jump_failed(message: String) -> void:
	_loading_cover.hide()
	_jump_in_progress = false
	toggle_menu(true)
	_set_status(message)


func _apply_game_state(entry: Dictionary) -> void:
	if bool(entry.get("reset_progress", false)):
		GameState.reset_game()
	if bool(entry.get("cold_start", false)):
		# отладочный запуск холодного старта снаружи
		GameState.has_entered_church = false
	elif entry.has("pos") or entry.has("spawn_node"):
		# телепорт в точку: стартовая катсцена не нужна
		GameState.has_entered_church = true
	if entry.has("day"):
		GameState.day = int(entry["day"])
	if entry.has("phase"):
		GameState.phase = _phase_from_name(str(entry["phase"]))
	if entry.has("day") or entry.has("phase"):
		GameState._load_tasks_for_day(GameState.day)
	if entry.get("day3_roof_jobs",false) and GameState.day==3:
		GameState.day3_routine.merge({"white_read":true,"cross_news":true,"metal_cued":true,"gate_cleared":true,"axe":true,"litter":[0,1,2,3],"split":["Log1","Log2","Log3","Log4"],"toys":{0:0,1:1,2:2,3:3,4:4,5:5},"wire":4,"tree_done":true},true)
		GameState._load_tasks_for_day(3)
	for task_id in entry.get("done_tasks", []):
		GameState.complete_task(task_id)
	if entry.get("day2_pilgrimage",false) and GameState.day==2:
		# F1 reproduces only the known state after the morning and service.
		# The crawl, ring, moving statues, gate, bath and bed remain live.
		GameState.day2_story_active=true
		GameState.day2_stage=GameState.Day2Stage.PILGRIMAGE
		for task in GameState.current_tasks: GameState.current_tasks[task]=true
	# Дни 1+: телепорт из отладки — DayFlow не должен перебрасывать в спальню.
	if GameState.day >= 1 and (entry.has("pos") or entry.has("spawn_node")):
		GameState.skip_day_spawn = true
	else:
		GameState.skip_day_spawn = false
	# День 0: этап знакомства в храме (см. GameState.Day0Stage). Без явного значения —
	# для телепорта в интерьер Дня 0 начинаем с самого начала.
	if entry.has("day0_stage"):
		GameState.day0_stage = _stage_from_name(str(entry["day0_stage"]))
	elif GameState.day == 0 and (entry.has("pos") or entry.has("spawn_node")):
		GameState.day0_stage = GameState.Day0Stage.ARRIVED
	if entry.has("ending"):
		GameState.last_ending = str(entry["ending"])
	GameState.state_changed.emit()


func _resolve_spawn(entry: Dictionary) -> Variant:
	var offset := Vector3.ZERO
	if entry.has("offset") and entry["offset"] is Array and entry["offset"].size() >= 3:
		var o: Array = entry["offset"]
		offset = Vector3(float(o[0]), float(o[1]), float(o[2]))

	if entry.has("spawn_node"):
		var node := _find_in_scene(str(entry["spawn_node"]))
		if node is Node3D:
			return (node as Node3D).global_position + offset

	if entry.has("pos") and entry["pos"] is Array and entry["pos"].size() >= 3:
		var p: Array = entry["pos"]
		return Vector3(float(p[0]), float(p[1]), float(p[2]))
	return null


func _apply_flags(entry: Dictionary) -> void:
	if not entry.has("flags") or not (entry["flags"] is Dictionary):
		return
	var flags: Dictionary = entry["flags"]
	for node_name in flags.keys():
		var node := _find_in_scene(str(node_name))
		if node == null:
			continue
		var props: Variant = flags[node_name]
		if props is Dictionary:
			for prop in props.keys():
				if prop in node:
					node.set(str(prop), props[prop])
		if node.has_method("_check_start"):
			node.call("_check_start")


# ---------------------------------------------------------------- мгновенный запуск (quickstart)

func _on_launch_quickstart(entry: Dictionary) -> void:
	if not _write_quickstart(entry):
		return
	_set_status("Мгновенный запуск: " + str(entry.get("title", entry.get("id", "?"))))
	_restart_process()


func _on_launch_from_here() -> void:
	var player := _get_player()
	if player == null:
		_set_status("Игрок не найден — запуск отсюда невозможен")
		return
	var p: Vector3 = player.global_position
	var phase_name := _phase_to_name(GameState.phase)
	var entry := {
		"id": "quickstart_here",
		"title": "Отсюда — (%.1f, %.1f, %.1f) Д%d %s" % [p.x, p.y, p.z, GameState.day, _phase_title(phase_name)],
		"scene": get_tree().current_scene.scene_file_path if get_tree().current_scene else CHURCH_SCENE,
		"day": GameState.day,
		"phase": phase_name,
		"pos": [p.x, p.y, p.z],
		"yaw": player.rotation.y,
	}
	if GameState.day == 0:
		entry["day0_stage"] = _stage_to_name(GameState.day0_stage)
	_on_launch_quickstart(entry)


func _stage_to_name(stage: int) -> String:
	match stage:
		GameState.Day0Stage.NAVE:
			return "nave"
		GameState.Day0Stage.ALTAR:
			return "altar"
		GameState.Day0Stage.ENTERING:
			return "entering"
		GameState.Day0Stage.WALKING:
			return "walking"
		GameState.Day0Stage.PARISHIONER_WAITING:
			return "parishioner_waiting"
		GameState.Day0Stage.OUTSIDE:
			return "outside"
		GameState.Day0Stage.BACK_GATE:
			return "back_gate"
		GameState.Day0Stage.WATCHMAN:
			return "watchman"
		GameState.Day0Stage.BEDROOM:
			return "bedroom"
		_:
			return "arrived"


func _write_quickstart(entry: Dictionary) -> bool:
	var f := FileAccess.open(QUICKSTART_PATH, FileAccess.WRITE)
	if f == null:
		_set_status("Не удалось записать точку быстрого запуска")
		return false
	f.store_string(JSON.stringify({"entry": entry}, "\t"))
	f.close()
	return true


func _restart_process() -> void:
	# Перезапуск игры с флагом --quickstart: новый процесс стартует сразу в нужной точке.
	var args := PackedStringArray()
	if OS.has_feature("editor"):
		args.append("--path")
		args.append(ProjectSettings.globalize_path("res://"))
	args.append("--")
	args.append(QUICKSTART_ARG)
	if OS.create_process(OS.get_executable_path(), args) < 0:
		_set_status("Не удалось перезапустить игру")
		return
	get_tree().quit()


# ---------------------------------------------------------------- Demon Girl (3D)

func _on_demon_girl_toggled(on: bool) -> void:
	if on:
		_spawn_demon_girl()
	else:
		_despawn_demon_girl()
	_refresh_flag_checks()


func _spawn_demon_girl() -> void:
	if is_instance_valid(_demon_girl):
		return
	var scene := get_tree().current_scene
	if scene == null:
		_set_status("Нет активной сцены — Demon Girl некуда добавить")
		return
	var player := _get_player()
	if player == null:
		_set_status("Игрок не найден — Demon Girl некуда поставить")
		return
	var demon_scene := load(DEMON_GIRL_3D_SCENE) as PackedScene
	if not demon_scene:
		_set_status("Не удалось загрузить Demon Girl")
		return
	_demon_girl = demon_scene.instantiate()
	scene.add_child(_demon_girl)
	# Ставим перед камерой (а не просто по forward игрока): камера может быть
	# вынесена PhantomCamera-хостом, так персонаж гарантированно в кадре.
	var cam := get_viewport().get_camera_3d()
	var dir := Vector3.FORWARD
	var base := player.global_position
	if cam != null:
		dir = -cam.global_transform.basis.z
		dir.y = 0.0
		base = Vector3(cam.global_position.x, player.global_position.y, cam.global_position.z)
	if dir.length() < 0.01:
		dir = -player.global_transform.basis.z
		dir.y = 0.0
	dir = dir.normalized()
	_demon_girl.global_position = base + dir * 2.2
	_set_status("Demon Girl (3D) перед игроком: (%.1f, %.1f, %.1f)" % [
		_demon_girl.global_position.x, _demon_girl.global_position.y, _demon_girl.global_position.z])


func _despawn_demon_girl() -> void:
	if is_instance_valid(_demon_girl):
		_demon_girl.queue_free()
	_demon_girl = null
	_set_status("Demon Girl (3D) убрана")


# ---------------------------------------------------------------- состояние игры (кнопки)

func _on_day_pressed(d: int) -> void:
	GameState.day = d
	GameState._load_tasks_for_day(d)
	GameState.state_changed.emit()
	_refresh_day_phase_buttons()
	_set_status("День %d — %s" % [d, GameState.get_phase_name()])


func _on_phase_pressed(pname: String) -> void:
	GameState.phase = _phase_from_name(pname)
	GameState.state_changed.emit()
	_refresh_day_phase_buttons()
	_set_status("День %d — %s" % [GameState.day, GameState.get_phase_name()])


func _on_next_phase() -> void:
	GameState.advance_phase()
	_refresh_day_phase_buttons()
	_refresh_flag_checks()
	_set_status("День %d — %s" % [GameState.day, GameState.get_phase_name()])


func _on_complete_all_tasks() -> void:
	for id in GameState.current_tasks.keys():
		GameState.complete_task(str(id))
	_set_status("Все задачи дня %d отмечены выполненными" % GameState.day)


func _on_reset_progress() -> void:
	GameState.reset_game()
	_refresh_day_phase_buttons()
	_set_status("Прогресс сброшен (День 0 — День)")


func _refresh_day_phase_buttons() -> void:
	for d in _day_buttons.keys():
		(_day_buttons[d] as Button).set_pressed_no_signal(d == GameState.day)
	for pname in _phase_buttons.keys():
		(_phase_buttons[pname] as Button).set_pressed_no_signal(_phase_from_name(pname) == GameState.phase)


func _refresh_flag_checks() -> void:
	if _demon_girl_check:
		_demon_girl_check.set_pressed_no_signal(is_instance_valid(_demon_girl))


func _on_sauna_pressed() -> void:
	if not OS.is_debug_build() or _sauna_pending or SceneHandoff.busy:
		return
	if GameState.washed_night_two:
		_set_status("Выбор уже сделан. Для нового прохождения сбросьте прогресс.")
		return
	var world := get_tree().current_scene
	if not is_instance_valid(world) or not world.has_method("ensure_sauna_ready"):
		_set_status("Баня недоступна в этой сцене")
		return
	if get_tree().paused and not _owns_pause:
		_set_status("Сначала снимите игровую паузу")
		return
	_sauna_pending = true
	# The F1 menu owns a pause. Release it before the streamed room waits
	# for physics registration, and never close another scene's menu.
	var was_open := _menu_open
	if was_open:
		toggle_menu(false)
	var wash := await DebugTour.prepare_sauna_target(world)
	_sauna_pending = false
	if not is_instance_valid(world) or world != get_tree().current_scene or SceneHandoff.busy:
		return
	if is_instance_valid(wash):
		if _menu_open:
			toggle_menu(false)
		wash.debug_start()
	else:
		if was_open and not _menu_open and not get_tree().paused:
			toggle_menu(true)
		_set_status("Баню не удалось подготовить. Попробуйте ещё раз.")


# ---------------------------------------------------------------- координаты и закладки

func _on_coords_toggled(on: bool) -> void:
	_coords_visible = on
	set_process(on)
	if _coords_label:
		_coords_label.visible = on


func _on_save_bookmark() -> void:
	var player := _get_player()
	if player == null:
		_set_status("Игрок не найден — сохранить позицию нельзя")
		return
	var scene_path: String = get_tree().current_scene.scene_file_path if get_tree().current_scene else CHURCH_SCENE
	var p: Vector3 = player.global_position
	var phase_name := _phase_to_name(GameState.phase)
	var entry := {
		"id": "bookmark_%d" % Time.get_unix_time_from_system(),
		"group": "Мои точки",
		"title": "%s — (%.1f, %.1f, %.1f) Д%d %s" % [scene_path.get_file().get_basename(), p.x, p.y, p.z, GameState.day, _phase_title(phase_name)],
		"scene": scene_path,
		"day": GameState.day,
		"phase": phase_name,
		"pos": [p.x, p.y, p.z],
		"yaw": player.rotation.y,
	}
	_bookmarks.append(entry)
	_save_bookmarks()
	_rebuild_list()
	_set_status("Точка сохранена: " + str(entry["title"]))


func _on_delete_bookmark(index: int) -> void:
	if index < 0 or index >= _bookmarks.size():
		return
	_bookmarks.remove_at(index)
	_save_bookmarks()
	_rebuild_list()
	_set_status("Точка удалена")


# ---------------------------------------------------------------- утилиты

func _process(_delta: float) -> void:
	if not _coords_visible or _coords_label == null:
		return
	var player := _get_player()
	if player == null:
		_coords_label.text = "координаты: игрок не найден"
		return
	var p: Vector3 = player.global_position
	_coords_label.text = "pos: (%.2f, %.2f, %.2f)  yaw: %.2f рад (%.0f°)  |  День %d — %s" % [
		p.x, p.y, p.z, player.rotation.y, rad_to_deg(player.rotation.y),
		GameState.day, GameState.get_phase_name(),
	]


func _get_player() -> Node3D:
	var player := get_tree().get_first_node_in_group("player")
	if player == null and get_tree().current_scene:
		player = get_tree().current_scene.get_node_or_null("%Игрок")
		if not player:
			player = get_tree().current_scene.find_child("Player", true, false)
	return player as Node3D


func _find_in_scene(node_name: String) -> Node:
	var root := get_tree().current_scene
	if root == null:
		return null
	return root if root.name == node_name else root.find_child(node_name, true, false)


func _phase_from_name(pname: String) -> int:
	match pname.to_lower():
		"evening":
			return GameState.Phase.EVENING
		"night":
			return GameState.Phase.NIGHT
		_:
			return GameState.Phase.DAY


func _stage_from_name(sname: String) -> int:
	match sname.to_lower():
		"nave":
			return GameState.Day0Stage.NAVE
		"altar":
			return GameState.Day0Stage.ALTAR
		"entering":
			return GameState.Day0Stage.ENTERING
		"walking":
			return GameState.Day0Stage.WALKING
		"parishioner_waiting":
			return GameState.Day0Stage.PARISHIONER_WAITING
		"outside":
			return GameState.Day0Stage.OUTSIDE
		"back_gate":
			return GameState.Day0Stage.BACK_GATE
		"watchman":
			return GameState.Day0Stage.WATCHMAN
		"bedroom":
			return GameState.Day0Stage.BEDROOM
		_:
			return GameState.Day0Stage.ARRIVED


func _phase_to_name(phase: int) -> String:
	match phase:
		GameState.Phase.EVENING:
			return "evening"
		GameState.Phase.NIGHT:
			return "night"
		_:
			return "day"


func _phase_title(pname: String) -> String:
	match pname.to_lower():
		"evening":
			return "Вечер"
		"night":
			return "Ночь"
		_:
			return "День"
