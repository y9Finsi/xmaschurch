@tool
extends VBoxContainer

## Confession Studio — док-редактор карточек прихожан (ConfessionData).
## Слева/сверху список data/confessions/*.tres, ниже — форма со всеми полями:
## основные, особенности, реплики, вопрос, вердикты, просьбы, события паузы.
## «Сохранить» пишет .tres и сразу экспортирует .dialogue (Dialogue Manager)
## в data/dialogues/<id>.dialogue — его и читает рантайм через ConfessionBalloon.

const DataScript := preload("res://scripts/confession_data.gd")
const Exporter := preload("res://scripts/confession_exporter.gd")

const CONF_DIR := "res://data/confessions"
const DLG_DIR := "res://data/dialogues"

const ANOMALIES: Array[String] = ["", "no_cross", "wrong_shadow", "long_pause", "knows_too_much", "silent"]
const REQUEST_KINDS: Array[String] = ["water", "stool", "candle", "door"]
const EVENT_TYPES: Array[String] = ["steps", "candle_out", "door_slam", "figure_bench", "whisper", "candle_flicker", "floor_creak", "mitten"]
const EVENT_WHEN: Array[String] = ["pause", "listen"]
const ANIMATIONS: Array[String] = ["none", "breathing", "tremble", "float"]
const EMOTIONS: Array[String] = ["", "neutral", "sad", "angry", "scared", "hopeful", "smile"]

const COL_ACCENT := Color(0.95, 0.78, 0.46)
const COL_MUTED := Color(0.62, 0.64, 0.68)
const COL_WARN := Color(0.96, 0.72, 0.36)
const COL_ERROR := Color(1.0, 0.45, 0.4)

var _entries: Array[Dictionary] = []
var _current = null
var _current_path: String = ""
var _current_index: int = -1
var _dirty: bool = false
var _pending_action: Callable = Callable()
var _preview_dialog: AcceptDialog

var _list: ItemList
var _status: Label
var _save_btn: Button
var _scroll: ScrollContainer
var _form: VBoxContainer
var _dialog: ConfirmationDialog
var _tex_dialog: EditorFileDialog
var _expr_dialog: EditorFileDialog
var _expr_key: String = ""


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_ui()
	_build_dialogs()
	_scan()


# ---------------------------------------------------------------- каркас UI

func _build_ui() -> void:
	var header := HBoxContainer.new()
	add_child(header)
	var title := Label.new()
	title.text = "Confession Studio"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", COL_ACCENT)
	title.add_theme_font_size_override("font_size", 15)
	header.add_child(title)
	var refresh := Button.new()
	refresh.text = "⟳"
	refresh.tooltip_text = "Пересканировать data/confessions"
	refresh.pressed.connect(func(): _confirm_leave(_scan))
	header.add_child(refresh)

	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(0, 118)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.max_text_lines = 1
	_list.item_selected.connect(_on_item_selected)
	add_child(_list)

	var btns := HBoxContainer.new()
	add_child(btns)
	var new_btn := Button.new()
	new_btn.text = "＋ Новый"
	new_btn.tooltip_text = "Создать новую карточку прихожанина"
	new_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_btn.pressed.connect(func(): _confirm_leave(_create_new))
	btns.add_child(new_btn)
	var dup_btn := Button.new()
	dup_btn.text = "Копия"
	dup_btn.tooltip_text = "Дублировать выбранного прихожанина"
	dup_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dup_btn.pressed.connect(func(): _confirm_leave(_duplicate_current))
	btns.add_child(dup_btn)
	_save_btn = Button.new()
	_save_btn.text = "Сохранить"
	_save_btn.tooltip_text = "Сохранить изменения в .tres"
	_save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_btn.disabled = true
	_save_btn.pressed.connect(func(): _save())
	btns.add_child(_save_btn)
	var exp_btn := Button.new()
	exp_btn.text = "Экспорт"
	exp_btn.tooltip_text = "Сохранить и экспортировать .dialogue в data/dialogues"
	exp_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	exp_btn.pressed.connect(_on_export_pressed)
	btns.add_child(exp_btn)
	var preview_btn := Button.new()
	preview_btn.text = "Просмотр"
	preview_btn.tooltip_text = "Показать собранную последовательность диалога без запуска дня"
	preview_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_btn.pressed.connect(_show_preview)
	btns.add_child(preview_btn)

	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 10)
	_status.add_theme_color_override("font_color", COL_MUTED)
	add_child(_status)

	add_child(HSeparator.new())

	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_form = VBoxContainer.new()
	_form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_form)


func _build_dialogs() -> void:
	_preview_dialog = AcceptDialog.new()
	_preview_dialog.title = "Предпросмотр последовательности"
	_preview_dialog.dialog_text = ""
	_preview_dialog.min_size = Vector2i(760, 560)
	add_child(_preview_dialog)

	_dialog = ConfirmationDialog.new()
	_dialog.title = "Несохранённые изменения"
	_dialog.dialog_text = "Сохранить изменения перед переходом?"
	_dialog.ok_button_text = "Сохранить"
	_dialog.add_button("Не сохранять", true, "discard")
	_dialog.confirmed.connect(_on_dialog_confirmed)
	_dialog.custom_action.connect(_on_dialog_custom_action)
	_dialog.canceled.connect(_on_dialog_canceled)
	add_child(_dialog)

	if Engine.is_editor_hint():
		_tex_dialog = EditorFileDialog.new()
		_tex_dialog.title = "Текстура силуэта"
		_tex_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_tex_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_tex_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Изображения")
		_tex_dialog.file_selected.connect(_on_texture_selected)
		add_child(_tex_dialog)

		_expr_dialog = EditorFileDialog.new()
		_expr_dialog.title = "Текстура эмоции"
		_expr_dialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		_expr_dialog.access = EditorFileDialog.ACCESS_RESOURCES
		_expr_dialog.add_filter("*.png, *.jpg, *.jpeg, *.webp", "Изображения")
		_expr_dialog.file_selected.connect(_on_expr_selected)
		add_child(_expr_dialog)


func _show_preview() -> void:
	if _current == null:
		return
	_preview_dialog.dialog_text = Exporter.build_dialogue_text(_current)
	_preview_dialog.popup_centered()


# ---------------------------------------------------------------- список и загрузка

func _scan() -> void:
	var prev_path := _current_path
	_entries.clear()
	var dir := DirAccess.open(CONF_DIR)
	if dir:
		for f in dir.get_files():
			if not f.ends_with(".tres"):
				continue
			var path := "%s/%s" % [CONF_DIR, f]
			var res = load(path)
			if res == null:
				continue
			_entries.append({
				"path": path,
				"id": str(res.get("id")),
				"name": str(res.get("penitent_name")),
				"day": int(res.get("day")),
				"order": int(res.get("order")),
			})
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.day) != int(b.day):
			return int(a.day) < int(b.day)
		if int(a.order) != int(b.order):
			return int(a.order) < int(b.order)
		return str(a.path) < str(b.path))
	_list.clear()
	for e in _entries:
		_list.add_item(_entry_label(e))
	var sel := -1
	for i in range(_entries.size()):
		if str(_entries[i].path) == prev_path:
			sel = i
			break
	if sel < 0 and not _entries.is_empty():
		sel = 0
	if sel >= 0:
		_load_index(sel)
	else:
		_current = null
		_current_path = ""
		_current_index = -1
		_dirty = false
		_update_status()
		_rebuild()


func _entry_label(e: Dictionary) -> String:
	var nm := str(e.name) if not str(e.name).is_empty() else str(e.id)
	return "Д%d · %d · %s" % [int(e.day), int(e.order), nm]


func _load_index(index: int) -> void:
	if index < 0 or index >= _entries.size():
		return
	var path := str(_entries[index].path)
	_current = load(path)
	_current_path = path
	_current_index = index
	_dirty = false
	_list.select(index)
	_update_status()
	_rebuild()


func _on_item_selected(index: int) -> void:
	if index == _current_index:
		return
	_confirm_leave(func(): _load_index(index))


func _refresh_entry_meta(path: String) -> void:
	for i in range(_entries.size()):
		if str(_entries[i].path) == path:
			_entries[i].id = str(_current.id)
			_entries[i].name = str(_current.penitent_name)
			_entries[i].day = int(_current.day)
			_entries[i].order = int(_current.order)
			_list.set_item_text(i, _entry_label(_entries[i]))
			return


# ---------------------------------------------------------------- сохранение / экспорт

func _mark_dirty() -> void:
	if _dirty:
		return
	_dirty = true
	_update_status()


func _update_status() -> void:
	if _status == null:
		return
	if _current == null:
		_status.text = ""
		_save_btn.disabled = true
		return
	_save_btn.disabled = not _dirty
	if _dirty:
		_status.text = "● Есть несохранённые изменения"
		_status.add_theme_color_override("font_color", COL_WARN)
	else:
		_status.text = "Сохранено · " + _current_path.get_file()
		_status.add_theme_color_override("font_color", COL_MUTED)


func _dialogue_path() -> String:
	var fname := str(_current.id) + ".dialogue"
	if str(_current.id).is_empty():
		fname = _current_path.get_file().get_basename() + ".dialogue"
	return "%s/%s" % [DLG_DIR, fname]


func _validate_current_card() -> String:
	if str(_current.id).strip_edges().is_empty():
		return "У карточки должен быть устойчивый ID."
	for entry in _entries:
		if str(entry.path) == _current_path:
			continue
		if str(entry.id) == str(_current.id):
			return "ID «%s» уже используется в %s." % [_current.id, entry.path]
		if int(entry.day) == int(_current.day) and int(entry.order) == int(_current.order):
			return "Порядок %d уже занят в Дне %d карточкой %s." % [int(_current.order), int(_current.day), str(entry.name)]
	for request in _current.get_requests():
		if str(request.id).strip_edges().is_empty():
			return "У каждой просьбы должен быть устойчивый ID."
		if int(request.after_line) < 0 or int(request.after_line) >= _current.get_listen_lines().size():
			return "Просьба «%s» привязана к отсутствующей реплике." % str(request.id)
	for event in _current.get_pause_events():
		if event.when == "listen" and (int(event.after_line) < 0 or int(event.after_line) >= _current.get_listen_lines().size()):
			return "Событие «%s» привязано к отсутствующей реплике." % str(event.type)
	return ""


func _save() -> bool:
	if _current == null or _current_path.is_empty():
		return false
	var validation_error := _validate_current_card()
	if not validation_error.is_empty():
		_status.text = validation_error
		_status.add_theme_color_override("font_color", COL_ERROR)
		return false
	if _current.day > 0 and _current.dialogue and _current.dialogue.resource_path != _dialogue_path():
		_current.dialogue = null
	var err := ResourceSaver.save(_current, _current_path)
	if err != OK:
		_status.text = "Ошибка сохранения (%d)" % err
		_status.add_theme_color_override("font_color", COL_ERROR)
		return false
	var dlg_path := _dialogue_path()
	var dlg_err: int = Exporter.export_dialogue(_current, dlg_path)
	if dlg_err != OK:
		_status.text = "Ошибка экспорта .dialogue (%d)" % dlg_err
		_status.add_theme_color_override("font_color", COL_ERROR)
		return false
	_dirty = false
	_refresh_entry_meta(_current_path)
	_update_status()
	_fs_update(_current_path)
	_fs_update(dlg_path)
	return true


func _discard_changes() -> void:
	if not _current_path.is_empty():
		ResourceLoader.load(_current_path, "", ResourceLoader.CACHE_MODE_REPLACE)
	_dirty = false


func _on_export_pressed() -> void:
	if _current == null:
		return
	if not _save():
		return
	_status.text = "Сохранено и экспортировано · " + _dialogue_path().get_file()
	_status.add_theme_color_override("font_color", COL_MUTED)


func _fs_update(path: String) -> void:
	if Engine.is_editor_hint():
		EditorInterface.get_resource_filesystem().update_file(path)


# ---------------------------------------------------------------- диалог подтверждения

func _confirm_leave(action: Callable) -> void:
	if not _dirty or _current == null:
		action.call()
		return
	_pending_action = action
	_dialog.popup_centered()


func _on_dialog_confirmed() -> void:
	var action := _pending_action
	_pending_action = Callable()
	if not action.is_valid():
		return
	if _save():
		action.call()
	else:
		_list.select(_current_index)


func _on_dialog_custom_action(action_name: StringName) -> void:
	if action_name != &"discard":
		return
	var action := _pending_action
	_pending_action = Callable()
	_discard_changes()
	if action.is_valid():
		action.call()


func _on_dialog_canceled() -> void:
	_pending_action = Callable()
	_list.select(_current_index)


# ---------------------------------------------------------------- создание / копия

func _create_new() -> void:
	var data = DataScript.new()
	data.day = 1 if _current == null else int(_current.day)
	data.order = 1
	for e in _entries:
		if int(e.day) == int(data.day) and int(e.order) >= int(data.order):
			data.order = int(e.order) + 1
	var base := "new_parishioner"
	var n := 1
	var path := "%s/%s.tres" % [CONF_DIR, base]
	while FileAccess.file_exists(path):
		n += 1
		path = "%s/%s_%d.tres" % [CONF_DIR, base, n]
	data.id = base if n == 1 else "%s_%d" % [base, n]
	data.penitent_name = "Новый прихожанин"
	if ResourceSaver.save(data, path) != OK:
		return
	_fs_update(path)
	_current_path = path
	_scan()


func _duplicate_current() -> void:
	if _current == null:
		return
	var copy = _current.duplicate(true)
	copy.id = str(_current.id) + "_copy"
	var base := _current_path.get_file().get_basename() + "_copy"
	var path := "%s/%s.tres" % [CONF_DIR, base]
	var n := 1
	while FileAccess.file_exists(path):
		n += 1
		path = "%s/%s_%d.tres" % [CONF_DIR, base, n]
	copy.id = path.get_file().get_basename()
	copy.dialogue = null
	if ResourceSaver.save(copy, path) != OK:
		return
	_fs_update(path)
	_current_path = path
	_scan()


# ---------------------------------------------------------------- перестройка формы

func _rebuild() -> void:
	var keep_scroll := _scroll.scroll_vertical if _scroll else 0
	for c in _form.get_children():
		_form.remove_child(c)
		c.queue_free()
	if _current == null:
		var empty := Label.new()
		empty.text = "Нет выбранного прихожанина.\nНажмите «＋ Новый», чтобы создать карточку."
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty.add_theme_color_override("font_color", COL_MUTED)
		_form.add_child(empty)
	else:
		_build_form()
	call_deferred("_restore_scroll", keep_scroll)


func _restore_scroll(v: int) -> void:
	if _scroll:
		_scroll.scroll_vertical = v


# ---------------------------------------------------------------- виджеты

func _section(title: String) -> void:
	_form.add_child(HSeparator.new())
	var l := Label.new()
	l.text = title
	l.add_theme_color_override("font_color", COL_ACCENT)
	l.add_theme_font_size_override("font_size", 13)
	_form.add_child(l)


func _hint(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", COL_MUTED)
	l.add_theme_font_size_override("font_size", 10)
	_form.add_child(l)


func _add_row(box: VBoxContainer, label_text: String, control: Control, label_width: float = 96.0) -> void:
	var h := HBoxContainer.new()
	var l := Label.new()
	l.text = label_text
	l.custom_minimum_size = Vector2(label_width, 0)
	l.add_theme_color_override("font_color", COL_MUTED)
	l.add_theme_font_size_override("font_size", 11)
	h.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(control)
	box.add_child(h)


func _row(label_text: String, control: Control) -> void:
	_add_row(_form, label_text, control)


func _card_row(box: VBoxContainer, label_text: String, control: Control) -> void:
	_add_row(box, label_text, control, 88.0)


func _line_edit(value: String, on_change: Callable, placeholder: String = "") -> LineEdit:
	var e := LineEdit.new()
	e.text = value
	e.placeholder_text = placeholder
	e.text_changed.connect(func(t: String):
		on_change.call(t)
		_mark_dirty())
	return e


func _spin(value: float, min_v: float, max_v: float, step: float, on_change: Callable, integer: bool = false) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.rounded = integer
	s.value = value
	s.custom_minimum_size = Vector2(74, 0)
	s.value_changed.connect(func(v: float):
		on_change.call(v)
		_mark_dirty())
	return s


func _check(text: String, value: bool, on_change: Callable, tooltip: String = "") -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = value
	if not tooltip.is_empty():
		c.tooltip_text = tooltip
	c.toggled.connect(func(v: bool):
		on_change.call(v)
		_mark_dirty())
	return c


func _enum(values: Array, current: String, on_change: Callable) -> OptionButton:
	var opts: Array = values.duplicate()
	if not opts.has(current):
		opts.append(current)
	var ob := OptionButton.new()
	for i in range(opts.size()):
		var v := str(opts[i])
		ob.add_item(v if not v.is_empty() else "— нет —", i)
		if v == current:
			ob.select(i)
	ob.item_selected.connect(func(idx: int):
		on_change.call(str(opts[idx]))
		_mark_dirty())
	return ob


func _vec3_editor(value: Vector3, on_change: Callable) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var vals: Array[float] = [value.x, value.y, value.z]
	var names: Array[String] = ["X", "Y", "Z"]
	for i in range(3):
		var sp := SpinBox.new()
		sp.min_value = -5.0
		sp.max_value = 5.0
		sp.step = 0.05
		sp.value = vals[i]
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sp.tooltip_text = names[i]
		sp.value_changed.connect(func(v: float):
			vals[i] = v
			on_change.call(Vector3(vals[0], vals[1], vals[2]))
			_mark_dirty())
		box.add_child(sp)
	return box


func _card(title: String, on_remove: Callable) -> VBoxContainer:
	var pc := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.5, 0.5, 0.5, 0.10)
	sb.border_color = Color(0.5, 0.5, 0.5, 0.22)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	pc.add_theme_stylebox_override("panel", sb)
	_form.add_child(pc)
	var box := VBoxContainer.new()
	pc.add_child(box)
	var head := HBoxContainer.new()
	box.add_child(head)
	var l := Label.new()
	l.text = title
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 12)
	head.add_child(l)
	var del := Button.new()
	del.text = "Удалить"
	del.pressed.connect(on_remove)
	head.add_child(del)
	return box


func _add_button(box: VBoxContainer, text: String, on_press: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.pressed.connect(on_press)
	box.add_child(b)


func _ensure(d: Dictionary, defaults: Dictionary) -> void:
	for k in defaults.keys():
		if not d.has(k):
			d[k] = defaults[k]


func _ensure_array(d: Dictionary, key: String) -> Array:
	if not (d.get(key) is Array):
		d[key] = []
	return d[key]


func _move_line(arr: Array, index: int, delta: int, monologue: bool) -> void:
	var target := index + delta
	if target < 0 or target >= arr.size():
		return
	if monologue:
		for binding in _current.requests + _current.pause_events:
			var line := int(binding.get("after_line", 0))
			if line == index:
				binding.after_line = target
			elif line == target:
				binding.after_line = index
		if int(_current.question_after_line) == index:
			_current.question_after_line = target
		elif int(_current.question_after_line) == target:
			_current.question_after_line = index
	var moved = arr[index]
	arr[index] = arr[target]
	arr[target] = moved
	_mark_dirty()
	_rebuild()


func _lines_editor(box: VBoxContainer, arr: Array, default_pause: float, title: String, monologue := false) -> void:
	var head := Label.new()
	head.text = "%s · пауза после реплики, сек" % title
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_theme_color_override("font_color", COL_MUTED)
	head.add_theme_font_size_override("font_size", 10)
	box.add_child(head)
	for i in range(arr.size()):
		var item: Dictionary = arr[i]
		if not item.has("text"):
			item["text"] = ""
		var row := HBoxContainer.new()
		box.add_child(row)
		if monologue:
			var number := Label.new()
			number.text = str(i)
			row.add_child(number)
			_card_row(box, "Задача", _line_edit(str(item.get("condition", "")), func(t): item.condition = t, "ID выполненной задачи (необязательно)"))
			_card_row(box, "Иначе", _line_edit(str(item.get("fallback", "")), func(t): item.fallback = t, "Реплика, если задача не выполнена"))
		var le := LineEdit.new()
		le.text = str(item.get("text", ""))
		le.placeholder_text = "Текст реплики"
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.text_changed.connect(func(t: String):
			item["text"] = t
			_mark_dirty())
		row.add_child(le)
		var emo := _emotion_enum(item)
		emo.tooltip_text = "Эмоция прихожанина на этой реплике (ключ из раздела «Эмоции»)"
		row.add_child(emo)
		var sp := SpinBox.new()
		sp.min_value = 0.0
		sp.max_value = 12.0
		sp.step = 0.1
		sp.value = float(item.get("pause_after", default_pause))
		sp.custom_minimum_size = Vector2(70, 0)
		sp.tooltip_text = "Пауза после реплики"
		sp.value_changed.connect(func(v: float):
			item["pause_after"] = v
			_mark_dirty())
		row.add_child(sp)
		var up := Button.new()
		up.text = "↑"
		up.tooltip_text = "Переместить реплику выше; связанные события останутся с ней"
		up.disabled = i == 0
		up.pressed.connect(func(): _move_line(arr, i, -1, monologue))
		row.add_child(up)
		var down := Button.new()
		down.text = "↓"
		down.tooltip_text = "Переместить реплику ниже; связанные события останутся с ней"
		down.disabled = i == arr.size() - 1
		down.pressed.connect(func(): _move_line(arr, i, 1, monologue))
		row.add_child(down)
		var del := Button.new()
		del.text = "×"
		del.tooltip_text = "Удалить реплику"
		del.pressed.connect(func():
			if monologue and arr.size() > 1:
				for binding in _current.requests + _current.pause_events:
					var target := int(binding.get("after_line", 0))
					binding.after_line = clampi(target - (1 if target > i else 0), 0, arr.size() - 2)
				var question := int(_current.question_after_line)
				_current.question_after_line = clampi(question - (1 if question > i else 0), 0, arr.size() - 2)
			arr.remove_at(i)
			_rebuild())
		row.add_child(del)
	_add_button(box, "＋ Добавить реплику", func():
		arr.append({"text": "", "pause_after": default_pause})
		_rebuild())


func _strings_editor(box: VBoxContainer, arr: Array, title: String, placeholder: String = "") -> void:
	var head := Label.new()
	head.text = title
	head.add_theme_color_override("font_color", COL_MUTED)
	head.add_theme_font_size_override("font_size", 10)
	box.add_child(head)
	for i in range(arr.size()):
		var row := HBoxContainer.new()
		box.add_child(row)
		var le := LineEdit.new()
		le.text = str(arr[i])
		le.placeholder_text = placeholder
		le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		le.text_changed.connect(func(t: String):
			arr[i] = t
			_mark_dirty())
		row.add_child(le)
		var del := Button.new()
		del.text = "×"
		del.tooltip_text = "Удалить реплику"
		del.pressed.connect(func():
			arr.remove_at(i)
			_rebuild())
		row.add_child(del)
	_add_button(box, "＋ Добавить", func():
		arr.append("")
		_rebuild())


func _texture_row(d) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var preview := TextureRect.new()
	preview.custom_minimum_size = Vector2(34, 50)
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview.texture = d.silhouette_texture
	row.add_child(preview)
	var btn := Button.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.text = d.silhouette_texture.resource_path.get_file() if d.silhouette_texture != null else "— выбрать PNG —"
	btn.pressed.connect(func():
		if _current == null or _tex_dialog == null:
			return
		_tex_dialog.popup_file_dialog())
	row.add_child(btn)
	var clr := Button.new()
	clr.text = "×"
	clr.tooltip_text = "Убрать текстуру"
	clr.pressed.connect(func():
		d.silhouette_texture = null
		_mark_dirty()
		_rebuild())
	row.add_child(clr)
	return row


func _on_texture_selected(path: String) -> void:
	if _current == null:
		return
	var tex := load(path) as Texture2D
	if tex == null:
		return
	_current.silhouette_texture = tex
	_mark_dirty()
	_rebuild()


func _emotion_enum(item: Dictionary) -> OptionButton:
	var cur := str(item.get("emotion", ""))
	var opts: Array = EMOTIONS.duplicate()
	if not opts.has(cur):
		opts.append(cur)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(104, 0)
	for i in range(opts.size()):
		var v := str(opts[i])
		ob.add_item(v if not v.is_empty() else "эмоция: —", i)
		if v == cur:
			ob.select(i)
	ob.item_selected.connect(func(idx: int):
		var picked := str(opts[idx])
		if picked.is_empty():
			item.erase("emotion")
		else:
			item["emotion"] = picked
		_mark_dirty())
	return ob


func _expressions_editor(box: VBoxContainer, d) -> void:
	var head := Label.new()
	head.text = "Эмоции: ключ → PNG (в .dialogue: do set_emotion(\"ключ\"))"
	head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head.add_theme_color_override("font_color", COL_MUTED)
	head.add_theme_font_size_override("font_size", 10)
	box.add_child(head)
	for key in d.expressions.keys():
		var tex: Texture2D = d.expressions[key] if d.expressions[key] is Texture2D else null
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		box.add_child(row)
		var preview := TextureRect.new()
		preview.custom_minimum_size = Vector2(26, 38)
		preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.texture = tex
		row.add_child(preview)
		var name_lbl := Label.new()
		name_lbl.text = str(key)
		name_lbl.custom_minimum_size = Vector2(74, 0)
		row.add_child(name_lbl)
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.text = tex.resource_path.get_file() if tex != null else "— выбрать PNG —"
		btn.pressed.connect(func():
			if _current == null or _expr_dialog == null:
				return
			_expr_key = str(key)
			_expr_dialog.popup_file_dialog())
		row.add_child(btn)
		var clr := Button.new()
		clr.text = "×"
		clr.tooltip_text = "Убрать эмоцию"
		clr.pressed.connect(func():
			d.expressions.erase(key)
			_mark_dirty()
			_rebuild())
		row.add_child(clr)
	_add_button(box, "＋ Эмоция", func():
		var picked := ""
		for candidate in EMOTIONS:
			if not candidate.is_empty() and not d.expressions.has(candidate):
				picked = candidate
				break
		if picked.is_empty():
			picked = "emotion_%d" % (d.expressions.size() + 1)
		d.expressions[picked] = null
		_mark_dirty()
		_rebuild())


func _on_expr_selected(path: String) -> void:
	if _current == null or _expr_key.is_empty():
		return
	var tex := load(path) as Texture2D
	if tex == null:
		return
	_current.expressions[_expr_key] = tex
	_expr_key = ""
	_mark_dirty()
	_rebuild()


# ---------------------------------------------------------------- форма

func _build_form() -> void:
	var d = _current

	# ---- Основное
	_section("Основное")
	_row("ID", _line_edit(str(d.id), func(t): d.id = t, "day1_01_oldwoman"))
	_row("Имя", _line_edit(str(d.penitent_name), func(t): d.penitent_name = t, "Имя прихожанина"))
	var day_order := HBoxContainer.new()
	day_order.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var day_sp := _spin(float(d.day), 0.0, 3.0, 1.0, func(v): d.day = int(v), true)
	day_sp.tooltip_text = "День"
	day_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	day_order.add_child(day_sp)
	var order_sp := _spin(float(d.order), 0.0, 99.0, 1.0, func(v): d.order = int(v), true)
	order_sp.tooltip_text = "Порядок в очереди"
	order_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	day_order.add_child(order_sp)
	_row("День / Порядок", day_order)
	_row("Тон голоса", _spin(float(d.voice_pitch), 0.5, 1.5, 0.05, func(v): d.voice_pitch = v))
	_row("Силуэт", _texture_row(d))
	_expressions_editor(_form, d)
	_row("Батюшка", _line_edit(d.priest_name, func(t): d.priest_name = t))
	_row("Приход (маркер)", _line_edit(str(d.entry_point), func(t): d.entry_point = t, "Entry / Waiting / Close"))
	_row("Стоит (маркер)", _line_edit(str(d.stop_point), func(t): d.stop_point = t, "Stop / Close / Lectern"))
	_row("Уход (маркер)", _line_edit(str(d.exit_point), func(t): d.exit_point = t, "Exit / Stairs"))
	_row("Шаг, м/с", _spin(d.walk_speed, 1.2, 1.5, 0.05, func(v): d.walk_speed = v))
	_row("Рост, м", _spin(d.height, 0.9, 2.1, 0.01, func(v): d.height = v))
	_row("Анимация", _enum(ANIMATIONS, str(d.animation), func(v): d.animation = v))
	_row("Скорость аним.", _spin(float(d.animation_speed), 0.2, 3.0, 0.05, func(v): d.animation_speed = v))
	_row("Амплитуда аним.", _spin(float(d.animation_amount), 0.0, 2.0, 0.05, func(v): d.animation_amount = v))
	var tilt_row := HBoxContainer.new()
	tilt_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var lean_sp := _spin(float(d.lean_deg), -45.0, 45.0, 0.5, func(v): d.lean_deg = v)
	lean_sp.tooltip_text = "Наклон вбок, градусы"
	lean_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tilt_row.add_child(lean_sp)
	var pitch_sp := _spin(float(d.pitch_deg), -45.0, 45.0, 0.5, func(v): d.pitch_deg = v)
	pitch_sp.tooltip_text = "Наклон вперёд/назад, градусы"
	pitch_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tilt_row.add_child(pitch_sp)
	_row("Наклон (бок / вперёд)", tilt_row)
	_form.add_child(_check("Поворачивать к камере с наклоном", bool(d.face_camera), func(v): d.face_camera = v))
	_form.add_child(_check("Исчезнуть и оставить след к точке ухода", d.vanish_on_leave, func(v): d.vanish_on_leave = v))
	_row("Старт. узел", _line_edit(str(d.start_node), func(t): d.start_node = t, "start"))
	var dlg_label := Label.new()
	dlg_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dlg_label.add_theme_color_override("font_color", COL_MUTED)
	dlg_label.add_theme_font_size_override("font_size", 10)
	dlg_label.text = "Диалог: " + (str(d.dialogue.resource_path) if d.dialogue != null else "data/dialogues/%s.dialogue (экспортируется при сохранении)" % str(d.id))

	# ---- Особенности
	_section("Особенности поведения")
	_row("Аномалия", _enum(ANOMALIES, str(d.anomaly), func(v): d.anomaly = v))
	_form.add_child(_check("Колокол не звонит", d.bell_fails, func(v): d.bell_fails = v, "Вызов без звука"))
	_form.add_child(_check("Свеча не зажигается", d.candle_fails, func(v): d.candle_fails = v, "С первого раза не зажигается"))
	_form.add_child(_check("Благословение не проходит", d.bless_fails, func(v): d.bless_fails = v, "Hold E не срабатывает"))
	_form.add_child(_check("Не уходит без ответа", d.hold_on_leave, func(v): d.hold_on_leave = v, "Ждёт ответа: узел hold в .dialogue"))
	_form.add_child(_check("Исчезает, когда отводишь взгляд", d.vanishes_on_look_away, func(v): d.vanishes_on_look_away = v, "Пропадает, если отвернуться во время монолога; остаётся мокрый след"))

	# ---- Реплики
	_section("Реплики")
	_strings_editor(_form, d.greet_lines, "Приветствие («Благослови, отче»)", "Благослови, отче.")
	_hint("Нумерация реплик с нуля. Просьбы и вопросы следуют после реплики; события listen — с начала её показа.")
	_lines_editor(_form, d.listen_lines, 1.8, "Монолог на исповеди", true)
	_strings_editor(_form, d.leave_hold_lines, "Не уходит, пока не ответишь", "…")
	_row("Ответ игрока", _line_edit(str(d.leave_answer_line), func(t): d.leave_answer_line = t, "Что сказать, чтобы он ушёл"))

	# ---- Вопрос
	_section("Уточняющий вопрос")
	_row("После реплики", _spin(float(d.question_after_line), 0.0, 30.0, 1.0, func(v): d.question_after_line = int(v), true))
	for i in range(d.question_options.size()):
		var opt: Dictionary = d.question_options[i]
		_ensure(opt, {"player_line": "", "answer_lines": [], "temptation_delta": 0, "faith_delta": 0})
		var card := _card("Вариант %d" % (i + 1), func():
			d.question_options.remove_at(i)
			_rebuild())
		_card_row(card, "Вопрос", _line_edit(str(opt.get("player_line", "")), func(t): opt["player_line"] = t, "Реплика игрока"))
		card.add_child(_check("Прервать рассказ и перейти к завершению", bool(opt.get("interrupt", false)), func(b): opt.interrupt = b))
		_card_row(card, "Δ искушение", _spin(float(opt.get("temptation_delta", 0)), -5.0, 5.0, 1.0, func(v): opt["temptation_delta"] = int(v), true))
		_card_row(card, "Δ вера", _spin(float(opt.get("faith_delta", 0)), -5.0, 5.0, 1.0, func(v): opt["faith_delta"] = int(v), true))
		_lines_editor(card, _ensure_array(opt, "answer_lines"), 1.6, "Ответы прихожанина")
	_add_button(_form, "＋ Добавить вариант вопроса", func():
		d.question_options.append({"player_line": "", "answer_lines": [], "temptation_delta": 0, "faith_delta": 0})
		_rebuild())
	_row("Без выбора: вопрос", _line_edit(str(d.question_player_line), func(t): d.question_player_line = t, "Упрощённый вариант"))
	_lines_editor(_form, d.question_answer_lines, 1.6, "Без выбора: ответы")

	# ---- Вердикты
	_section("Вердикты и последствия")
	for i in range(d.verdicts.size()):
		var v: Dictionary = d.verdicts[i]
		_ensure(v, {"id": "", "label": "", "verdict_key": "", "response_lines": [], "temptation_delta": 0, "faith_delta": 0, "requires_blessing": false})
		var card := _card("Вердикт %d" % (i + 1), func():
			d.verdicts.remove_at(i)
			_rebuild())
		_card_row(card, "ID", _line_edit(str(v.get("id", "")), func(t): v["id"] = t, "forgive"))
		_card_row(card, "Реплика", _line_edit(str(v.get("label", "")), func(t): v["label"] = t, "Ответ батюшки"))
		_card_row(card, "Ключ записи", _line_edit(str(v.get("verdict_key", "")), func(t): v["verdict_key"] = t, "forgiven / condemned"))
		_card_row(card, "Эмоция", _emotion_enum(v))
		_card_row(card, "Δ искушение", _spin(float(v.get("temptation_delta", 0)), -5.0, 5.0, 1.0, func(vv): v["temptation_delta"] = int(vv), true))
		_card_row(card, "Δ вера", _spin(float(v.get("faith_delta", 0)), -5.0, 5.0, 1.0, func(vv): v["faith_delta"] = int(vv), true))
		card.add_child(_check("Нужно благословение", bool(v.get("requires_blessing", false)), func(b): v["requires_blessing"] = b))
		_lines_editor(card, _ensure_array(v, "response_lines"), 1.4, "Ответы прихожанина")
	_add_button(_form, "＋ Добавить вердикт", func():
		d.verdicts.append({"id": "verdict_%d" % (d.verdicts.size() + 1), "label": "Вердикт", "verdict_key": "forgiven", "response_lines": [], "temptation_delta": 0, "faith_delta": 0, "requires_blessing": true})
		_rebuild())
	_hint("Без вариантов — сразу благословение. Надпись варианта также произносит батюшка.")

	# ---- Просьбы
	_section("Просьбы и интеракции")
	for i in range(d.requests.size()):
		var r: Dictionary = d.requests[i]
		_ensure(r, {"id": "", "kind": "water", "prompt": "", "response_lines": [], "declined_lines": [], "temptation_delta": 0, "faith_delta": 0, "required": false})
		var card := _card("Просьба %d" % (i + 1), func():
			d.requests.remove_at(i)
			_rebuild())
		_card_row(card, "ID", _line_edit(str(r.get("id", "")), func(t): r["id"] = t, "water"))
		_card_row(card, "Тип", _enum(REQUEST_KINDS, str(r.get("kind", "water")), func(val): r["kind"] = val))
		_card_row(card, "После реплики", _spin(float(r.get("after_line", 0)), 0, maxi(0, d.listen_lines.size() - 1), 1, func(v): r.after_line = int(v), true))
		_card_row(card, "Условие", _enum(["", "lit", "moved", "delivered", "closed"], str(r.get("condition", "")), func(v): r.condition = v))
		_card_row(card, "Перейти к", _enum(["", "Lectern", "Stop", "Close", "Waiting"], str(r.get("move_to", "")), func(v): r.move_to = v))
		_card_row(card, "При успехе", _enum([""] + EVENT_TYPES, str(r.get("action", "")), func(v): r.action = v))
		_card_row(card, "Подсказка", _line_edit(str(r.get("prompt", "")), func(t): r["prompt"] = t, "Подать стакан воды"))
		_card_row(card, "Δ искушение", _spin(float(r.get("temptation_delta", 0)), -5.0, 5.0, 1.0, func(vv): r["temptation_delta"] = int(vv), true))
		_card_row(card, "Δ вера", _spin(float(r.get("faith_delta", 0)), -5.0, 5.0, 1.0, func(vv): r["faith_delta"] = int(vv), true))
		card.add_child(_check("Обязательно", bool(r.get("required", false)), func(b): r["required"] = b, "Без выполнения нельзя продолжить разговор"))
		_lines_editor(card, _ensure_array(r, "response_lines"), 1.4, "Прихожанин после выполнения")
		_lines_editor(card, _ensure_array(r, "declined_lines"), 1.4, "Ответ батюшки при отказе")
	_add_button(_form, "＋ Добавить просьбу", func():
		d.requests.append({"id": "request_%d" % (d.requests.size() + 1), "kind": "water", "prompt": "", "response_lines": [], "declined_lines": [], "temptation_delta": 0, "faith_delta": 0, "required": false})
		_rebuild())

	# ---- События паузы
	_section("События паузы")
	for i in range(d.pause_events.size()):
		var ev: Dictionary = d.pause_events[i]
		_ensure(ev, {"type": "steps", "when": "pause", "delay": 1.5, "after_line": 0, "text": ""})
		var card := _card("Событие %d" % (i + 1), func():
			d.pause_events.remove_at(i)
			_rebuild())
		_card_row(card, "Тип", _enum(EVENT_TYPES, str(ev.get("type", "steps")), func(val): ev["type"] = val))
		_card_row(card, "Когда", _enum(EVENT_WHEN, str(ev.get("when", "pause")), func(val): ev["when"] = val))
		_card_row(card, "Задержка", _spin(float(ev.get("delay", 1.5)), 0.0, 15.0, 0.1, func(vv): ev["delay"] = vv))
		_card_row(card, "На реплике", _spin(float(ev.get("after_line", 0)), 0.0, maxi(0, d.listen_lines.size() - 1), 1.0, func(vv): ev["after_line"] = int(vv), true))
		_card_row(card, "Мысль", _line_edit(str(ev.get("text", "")), func(t): ev["text"] = t, "Текст мысли (необязательно)"))
	_add_button(_form, "＋ Добавить событие", func():
		d.pause_events.append({"type": "steps", "when": "pause", "delay": 1.5, "after_line": 0, "text": ""})
		_rebuild())
	_hint("listen — задержка от начала выбранной реплики; pause — от ухода посетителя.")
