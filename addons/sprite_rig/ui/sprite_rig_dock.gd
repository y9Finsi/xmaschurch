@tool
extends VBoxContainer

## Док плагина «Sprite Rig 2.5D» (EditorPlugin подключает его в plugin.gd).
## Три вкладки:
##  - «Персонажи»: компактный список карточек *.character.tres с поиском и фильтром
##    по категории, панель деталей и кисть постановки (клик в 3D-вьюпорте).
##    Все правки сцены идут через EditorUndoRedoManager (Ctrl+Z работает).
##  - «Дни»: превью состояния сцены через StageDirector (день/фаза/этап Дня 0/
##    задачи) и список групп CharacterStage с их видимостью.
##  - «Риги»: список *.rig.tres, стенд, добавление SpriteRig3D/2D.
##
## Выделение в сцене и в списке синхронизировано: выбрал CharacterSprite в сцене —
## подсветилась его карточка и показались его свойства; выбрал ConfessionSeat —
## показались настройки слота.

const BENCH_SCENE := "res://addons/sprite_rig/preview/sprite_rig_bench.tscn"
const RIG_3D_SCRIPT := "res://addons/sprite_rig/rig/sprite_rig_3d.gd"
const RIG_2D_SCRIPT := "res://addons/sprite_rig/rig/sprite_rig.gd"
const SCAN_ROOTS := ["res://assets/characters"]
const ANIMATIONS: Array[String] = ["none", "breathing", "tremble", "float"]
const ANIMATION_LABELS: Array[String] = ["Без анимации", "Дыхание", "Дрожь", "Парение"]
const CATEGORY_LABELS := {
	"parishioner": "Прихожане",
	"angel": "Ангелы",
	"demon": "Демоны",
	"heroine": "Героини",
	"other": "Прочее",
}
const EMOTION_NONE_LABEL := "Без эмоции"

## Назначается из plugin.gd (get_undo_redo()).
var undo_redo: EditorUndoRedoManager

# --- общее
var _tabs: TabContainer
var _status: Label
var _syncing := false
var _selection: EditorSelection

# --- вкладка «Персонажи»
var _search: LineEdit
var _cat_filter: OptionButton
var _count_label: Label
var _char_list: VBoxContainer
var _char_paths: Array[String] = []
var _char_rows: Array[Button] = []
var _char_defs: Dictionary = {}
var _selected_def_path := ""
var _details_body: VBoxContainer
var _sel_sprite: CharacterSprite
var _sel_seat: ConfessionSeat
var _sel_stage: CharacterStage
# контролы деталей выбранной карточки
var _det_emotion: OptionButton
var _det_pose: OptionButton
var _det_anim: OptionButton
var _det_height: SpinBox
var _det_visible: SpinBox
var _btn_brush_place: Button
var _btn_brush_seat: Button

# --- кисть постановки
var brush_enabled := false
var brush_mode := "place"

# --- вкладка «Дни»
var _state_controls: VBoxContainer
var _periods: GridContainer
var _chk_preview: CheckBox
var _opt_day: OptionButton
var _opt_phase: OptionButton
var _opt_stage: OptionButton
var _chk_tasks: CheckBox
var _chk_repairs: CheckBox
var _btn_add_director: Button
var _director_label: Label
var _stage_list: VBoxContainer

# --- вкладка «Риги»
var _rig_list: VBoxContainer


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 6)
	_build_ui()
	_selection = EditorInterface.get_selection()
	if _selection != null and not _selection.selection_changed.is_connected(_on_selection_changed):
		_selection.selection_changed.connect(_on_selection_changed)
	_refresh_rigs()
	_refresh_characters()
	_refresh_state_tab()
	_on_selection_changed()


func _exit_tree() -> void:
	if _selection != null and is_instance_valid(_selection) and _selection.selection_changed.is_connected(_on_selection_changed):
		_selection.selection_changed.disconnect(_on_selection_changed)
	_selection = null


# ---------------------------------------------------------------- UI каркас

func _build_ui() -> void:
	var title := Label.new()
	title.text = "Дни и персонажи"
	add_child(title)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tabs.custom_minimum_size = Vector2(0, 460)
	_tabs.tab_changed.connect(_on_tab_changed)
	add_child(_tabs)

	_tabs.add_child(_build_state_tab())
	_tabs.add_child(_build_characters_tab())
	_tabs.add_child(_build_rigs_tab())

	_status = Label.new()
	_status.text = ""
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 11)
	_status.modulate = Color(1.0, 0.9, 0.6)
	add_child(_status)


func _build_characters_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Персонажи"
	box.add_theme_constant_override("separation", 4)

	var search_row := HBoxContainer.new()
	search_row.add_theme_constant_override("separation", 4)
	box.add_child(search_row)
	_search = LineEdit.new()
	_search.placeholder_text = "Поиск: имя, id, категория"
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.text_changed.connect(func(_t): _apply_filter())
	search_row.add_child(_search)
	var refresh_btn := Button.new()
	refresh_btn.text = "⟳"
	refresh_btn.tooltip_text = "Перечитать карточки, риги и состояние сцены"
	refresh_btn.pressed.connect(func():
		_refresh_rigs()
		_refresh_characters()
		_refresh_state_tab())
	search_row.add_child(refresh_btn)

	var filter_row := HBoxContainer.new()
	filter_row.add_theme_constant_override("separation", 4)
	box.add_child(filter_row)
	_cat_filter = OptionButton.new()
	_cat_filter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cat_filter.item_selected.connect(func(_i): _apply_filter())
	filter_row.add_child(_cat_filter)
	_count_label = Label.new()
	_count_label.add_theme_font_size_override("font_size", 10)
	_count_label.modulate = Color(0.65, 0.65, 0.72)
	filter_row.add_child(_count_label)

	var list_scroll := ScrollContainer.new()
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.custom_minimum_size = Vector2(0, 150)
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(list_scroll)
	_char_list = VBoxContainer.new()
	_char_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_char_list.add_theme_constant_override("separation", 2)
	list_scroll.add_child(_char_list)

	box.add_child(HSeparator.new())

	var details_scroll := ScrollContainer.new()
	details_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	details_scroll.custom_minimum_size = Vector2(0, 200)
	box.add_child(details_scroll)
	_details_body = VBoxContainer.new()
	_details_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_details_body.add_theme_constant_override("separation", 4)
	details_scroll.add_child(_details_body)
	return box


func _build_state_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Дни"
	box.add_theme_constant_override("separation", 4)
	box.add_child(_hint("Первая кнопка строки — весь день. Выбери период и перетащи предмет в выделенную ветку дерева."))

	_state_controls = VBoxContainer.new()
	_state_controls.add_theme_constant_override("separation", 4)
	box.add_child(_state_controls)

	_periods = GridContainer.new()
	_periods.columns = 4
	_state_controls.add_child(_periods)
	for day in range(4):
		for phase in range(-1, 3):
			var button := Button.new()
			button.text = "День %d" % day if phase < 0 else StageKit.PHASE_LABELS[phase + 1]
			button.tooltip_text = "День %d · %s" % [day, "Весь день" if phase < 0 else button.text]
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.toggle_mode = true
			button.pressed.connect(_open_period.bind(day, phase))
			_periods.add_child(button)

	_chk_preview = CheckBox.new()
	_chk_preview.text = "Показывать превью состояния"
	_chk_preview.toggled.connect(func(_p): _on_preview_ui_changed())
	_state_controls.add_child(_chk_preview)

	_opt_day = OptionButton.new()
	for i in 4:
		_opt_day.add_item("День %d" % i, i)
	_opt_day.item_selected.connect(func(_i): _on_preview_ui_changed())
	_state_controls.add_child(_labeled_row("День", _opt_day, 58))

	_opt_phase = OptionButton.new()
	for i in StageKit.PHASE_LABELS.size():
		_opt_phase.add_item(StageKit.PHASE_LABELS[i], i)
	_opt_phase.item_selected.connect(func(_i): _on_preview_ui_changed())
	_state_controls.add_child(_labeled_row("Фаза", _opt_phase, 58))

	_opt_stage = OptionButton.new()
	_opt_stage.add_item("Не важно")
	for i in StageKit.DAY0_STAGE_LABELS.size():
		_opt_stage.add_item("%d — %s" % [i, StageKit.DAY0_STAGE_LABELS[i]])
	_opt_stage.item_selected.connect(func(_i): _on_preview_ui_changed())
	_state_controls.add_child(_labeled_row("День 0", _opt_stage, 58))

	_chk_tasks = CheckBox.new()
	_chk_tasks.text = "Все задачи дня выполнены"
	_chk_tasks.toggled.connect(func(_p): _on_preview_ui_changed())
	_state_controls.add_child(_chk_tasks)

	_chk_repairs = CheckBox.new()
	_chk_repairs.text = "Все починки дня выполнены"
	_chk_repairs.toggled.connect(func(_p): _on_preview_ui_changed())
	_state_controls.add_child(_chk_repairs)

	var reset_btn := Button.new()
	reset_btn.text = "Сбросить превью (показать всё)"
	reset_btn.pressed.connect(_on_reset_preview)
	_state_controls.add_child(reset_btn)

	_btn_add_director = Button.new()
	_btn_add_director.text = "＋ Добавить StageDirector в сцену"
	_btn_add_director.tooltip_text = "Узел-хранитель превью состояния сцены (день/фаза/этап). Кладётся в корень сцены."
	_btn_add_director.pressed.connect(_on_add_director)
	box.add_child(_btn_add_director)

	_director_label = Label.new()
	_director_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_director_label.add_theme_font_size_override("font_size", 10)
	_director_label.modulate = Color(0.65, 0.65, 0.72)
	box.add_child(_director_label)

	box.add_child(HSeparator.new())
	box.add_child(_hint("Группы CharacterStage в сцене (клик — выделить в сцене):"))

	var add_stage_btn := Button.new()
	add_stage_btn.text = "＋ Группа персонажей (день / условие)"
	add_stage_btn.tooltip_text = "Создать CharacterStage: в игре группа видна только в свой день/при условии, в редакторе видна всегда (или по превью). Выдели группу и ставь персонажей — они лягут внутрь неё."
	add_stage_btn.pressed.connect(_on_add_stage)
	box.add_child(add_stage_btn)

	var stage_scroll := ScrollContainer.new()
	stage_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	stage_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_scroll.custom_minimum_size = Vector2(0, 110)
	box.add_child(stage_scroll)
	_stage_list = VBoxContainer.new()
	_stage_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage_list.add_theme_constant_override("separation", 2)
	stage_scroll.add_child(_stage_list)

	var iso := Button.new()
	iso.text = "Локации: скрыть / показать (редактор)"
	iso.tooltip_text = "Переключает editor_isolate у корня сцены: доп. локации (баня, жилое крыло, кухня) прячутся только в редакторе, в игре всё как обычно"
	iso.pressed.connect(_on_toggle_isolation)
	box.add_child(iso)
	return box


func _build_rigs_tab() -> Control:
	var box := VBoxContainer.new()
	box.name = "Риги"
	box.add_theme_constant_override("separation", 4)
	box.add_child(_hint("Риги — *.rig.tres в res://assets/characters. Текстуры и эффекты лежат в папке персонажа."))
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_rig_list = VBoxContainer.new()
	_rig_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rig_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_rig_list)
	return box


func _on_tab_changed(tab: int) -> void:
	if _tabs == null or _state_controls == null:
		return
	var ctrl := _tabs.get_tab_control(tab)
	if ctrl != null and ctrl == _state_controls.get_parent():
		_refresh_state_tab()


# ---------------------------------------------------------------- утилиты UI

func _hint(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", 11)
	l.modulate = Color(0.8, 0.8, 0.85)
	return l


func _section(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.clip_text = true
	l.add_theme_font_size_override("font_size", 11)
	l.modulate = Color(0.95, 0.86, 0.62)
	return l


func _labeled_row(caption: String, control: Control, caption_width := 70) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var l := Label.new()
	l.text = caption
	l.custom_minimum_size = Vector2(caption_width, 0)
	l.add_theme_font_size_override("font_size", 11)
	l.modulate = Color(0.78, 0.78, 0.84)
	row.add_child(l)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(control)
	return row


func _make_option(items: Array, selected_key: Variant, on_selected: Callable) -> OptionButton:
	var ob := OptionButton.new()
	ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ob.fit_to_longest_item = false
	ob.clip_text = true
	var sel := 0
	for i in items.size():
		var entry: Dictionary = items[i]
		ob.add_item(str(entry.get("label", entry.get("key", ""))), i)
		ob.set_item_metadata(i, entry.get("key", null))
		if entry.get("key", null) == selected_key:
			sel = i
	if items.is_empty():
		ob.add_item("—")
		ob.disabled = true
	else:
		ob.select(sel)
	ob.item_selected.connect(func(idx: int): on_selected.call(ob.get_item_metadata(idx)))
	return ob


func _make_spin(minv: float, maxv: float, step: float, value: float, on_changed: Callable) -> SpinBox:
	var sp := SpinBox.new()
	sp.min_value = minv
	sp.max_value = maxv
	sp.step = step
	sp.value = value
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.value_changed.connect(func(v: float): on_changed.call(v))
	return sp


func _set_status(text: String) -> void:
	if _status != null:
		_status.text = text


func _category_label(cat: String) -> String:
	return str(CATEGORY_LABELS.get(cat, cat))


# ---------------------------------------------------------------- Undo / Redo

func _add_node_undoable(node: Node, parent: Node, scene_root: Node, action: String) -> void:
	if undo_redo == null:
		parent.add_child(node)
		node.owner = scene_root
		return
	undo_redo.create_action(action)
	undo_redo.add_do_method(parent, "add_child", node, true)
	undo_redo.add_do_method(node, "set_owner", scene_root)
	undo_redo.add_do_reference(node)
	undo_redo.add_undo_method(parent, "remove_child", node)
	undo_redo.commit_action()


func _set_prop_undoable(obj: Object, prop: String, value: Variant, action: String) -> void:
	if obj == null or not is_instance_valid(obj):
		return
	var old: Variant = obj.get(prop)
	if old == value:
		return
	if old is float and value is float and is_equal_approx(float(old), float(value)):
		return
	if undo_redo == null:
		obj.set(prop, value)
		return
	undo_redo.create_action(action)
	undo_redo.add_do_property(obj, prop, value)
	undo_redo.add_undo_property(obj, prop, old)
	undo_redo.commit_action()


# ---------------------------------------------------------------- Персонажи: список

func _refresh_characters() -> void:
	if _char_list == null:
		return
	for child in _char_list.get_children():
		_char_list.remove_child(child)
		child.queue_free()
	_char_rows.clear()
	_char_paths.clear()
	_char_defs.clear()

	var paths := _find_files("*.character.tres")
	for path in paths:
		var def := load(path) as CharacterDef
		if def == null:
			continue
		_char_paths.append(path)
		_char_defs[path] = def

	# Фильтр категорий.
	_syncing = true
	var prev_cat: Variant = _cat_filter.get_item_metadata(_cat_filter.selected) if _cat_filter.item_count > 0 else "all"
	_cat_filter.clear()
	_cat_filter.add_item("Все категории", 0)
	_cat_filter.set_item_metadata(0, "all")
	var cats: Array[String] = []
	for path in _char_paths:
		var def: CharacterDef = _char_defs[path]
		var c := def.category if not def.category.is_empty() else "other"
		if not cats.has(c):
			cats.append(c)
	cats.sort()
	for c in cats:
		var idx := _cat_filter.item_count
		_cat_filter.add_item(_category_label(c), idx)
		_cat_filter.set_item_metadata(idx, c)
	for i in _cat_filter.item_count:
		if _cat_filter.get_item_metadata(i) == prev_cat:
			_cat_filter.select(i)
			break
	_syncing = false

	if _char_paths.is_empty():
		_char_list.add_child(_hint("Карточки персонажей не найдены (*.character.tres в res://assets/characters)."))
		_selected_def_path = ""
		_count_label.text = "0"
		_refresh_details()
		return

	for path in _char_paths:
		var def: CharacterDef = _char_defs[path]
		var btn := Button.new()
		btn.toggle_mode = true
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.custom_minimum_size = Vector2(0, 24)
		btn.text = "%s  ·  %s" % [_def_title(def, path), _category_label(def.category)]
		btn.tooltip_text = "%s\n%s" % [def.id, path]
		btn.toggled.connect(_on_row_toggled.bind(path))
		_char_list.add_child(btn)
		_char_rows.append(btn)

	if _selected_def_path == "" or not _char_defs.has(_selected_def_path):
		_selected_def_path = _char_paths[0]
	_update_row_highlight()
	_apply_filter()
	_refresh_details()


func _def_title(def: CharacterDef, path: String) -> String:
	if def != null and not def.display_name.is_empty():
		return def.display_name
	if def != null and not def.id.is_empty():
		return def.id
	return path.get_file().get_basename()


func _selected_def() -> CharacterDef:
	if _selected_def_path == "":
		return null
	return _char_defs.get(_selected_def_path) as CharacterDef


func _def_path_for_id(id: String) -> String:
	if id.is_empty():
		return ""
	for path in _char_paths:
		var def: CharacterDef = _char_defs.get(path)
		if def != null and def.id == id:
			return path
	return ""


func _on_row_toggled(pressed: bool, path: String) -> void:
	if _syncing:
		return
	if not pressed:
		_update_row_highlight()
		return
	_select_def(path)


func _select_def(path: String) -> void:
	if not _char_defs.has(path):
		return
	_selected_def_path = path
	_update_row_highlight()
	_refresh_details()


func _update_row_highlight() -> void:
	for i in _char_rows.size():
		if i < _char_paths.size():
			_char_rows[i].set_pressed_no_signal(_char_paths[i] == _selected_def_path)


func _apply_filter() -> void:
	if _search == null or _count_label == null:
		return
	var query := _search.text.strip_edges().to_lower()
	var cat: Variant = _cat_filter.get_item_metadata(_cat_filter.selected) if _cat_filter.item_count > 0 else "all"
	var shown := 0
	for i in _char_rows.size():
		var path := _char_paths[i]
		var def: CharacterDef = _char_defs[path]
		var ok := true
		if cat != null and str(cat) != "all":
			ok = def.category == str(cat)
		if ok and query != "":
			var hay := ("%s %s %s %s" % [def.display_name, def.id, def.category, _category_label(def.category)]).to_lower()
			ok = hay.contains(query)
		_char_rows[i].visible = ok
		if ok:
			shown += 1
	_count_label.text = "%d из %d" % [shown, _char_paths.size()]


# ---------------------------------------------------------------- Персонажи: детали

func _refresh_details() -> void:
	if _details_body == null:
		return
	var was_syncing := _syncing
	_syncing = true
	for child in _details_body.get_children():
		_details_body.remove_child(child)
		child.queue_free()
	_det_emotion = null
	_det_pose = null
	_det_anim = null
	_det_height = null
	_det_visible = null
	_btn_brush_place = null
	_btn_brush_seat = null

	var def := _selected_def()
	if def != null:
		_build_def_details(def)
	else:
		_details_body.add_child(_hint("Выбери персонажа в списке выше."))

	if _sel_sprite != null and is_instance_valid(_sel_sprite):
		_build_sprite_details(_sel_sprite)
	if _sel_seat != null and is_instance_valid(_sel_seat):
		_build_seat_details(_sel_seat)
	_syncing = was_syncing


func _emotion_items(expressions: Dictionary, current: String) -> Array:
	var keys: Array[String] = ["none"]
	var extra: Array = expressions.keys()
	extra.sort()
	for k in extra:
		var key := str(k)
		if key != "none":
			keys.append(key)
	if current != "" and not keys.has(current):
		keys.append(current)
	var out: Array = []
	for k in keys:
		out.append({"key": k, "label": EMOTION_NONE_LABEL if k == "none" else k})
	return out


func _pose_items(poses: Dictionary, current: String) -> Array:
	var names: Array = poses.keys()
	names.sort()
	var out: Array = []
	for n in names:
		out.append({"key": str(n), "label": str(n)})
	if out.is_empty():
		out.append({"key": "", "label": "— нет поз —"})
	return out


func _anim_items(current: String) -> Array:
	var out: Array = []
	for i in ANIMATIONS.size():
		out.append({"key": ANIMATIONS[i], "label": ANIMATION_LABELS[i]})
	return out


func _build_def_details(def: CharacterDef) -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	_details_body.add_child(head)

	var thumb := TextureRect.new()
	thumb.custom_minimum_size = Vector2(48, 64)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.texture = def.base_texture
	head.add_child(thumb)

	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	head.add_child(titles)
	var name_l := Label.new()
	name_l.text = _def_title(def, _selected_def_path)
	name_l.clip_text = true
	titles.add_child(name_l)
	var sub := Label.new()
	sub.text = "%s · %s" % [_category_label(def.category), def.id]
	sub.add_theme_font_size_override("font_size", 10)
	sub.modulate = Color(0.65, 0.65, 0.72)
	sub.clip_text = true
	titles.add_child(sub)
	if not def.notes.is_empty():
		var notes := Label.new()
		notes.text = def.notes
		notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		notes.add_theme_font_size_override("font_size", 10)
		notes.modulate = Color(0.8, 0.8, 0.85)
		titles.add_child(notes)

	_det_emotion = _make_option(_emotion_items(def.expressions, "none"), "none", func(_k): pass)
	_det_emotion.tooltip_text = "Эмоция для нового персонажа"
	_details_body.add_child(_labeled_row("Эмоция", _det_emotion))

	_det_pose = _make_option(_pose_items(def.poses, def.default_pose), def.default_pose, func(_k): pass)
	_det_pose.tooltip_text = "Поза (пресет из карточки персонажа)"
	_details_body.add_child(_labeled_row("Поза", _det_pose))

	_det_anim = _make_option(_anim_items(def.animation), def.animation, func(_k): pass)
	_det_anim.tooltip_text = "Анимация персонажа"
	_details_body.add_child(_labeled_row("Анимация", _det_anim))

	_det_height = _make_spin(0.0, 4.0, 0.01, def.height, func(_v): pass)
	_det_height.tooltip_text = "Рост персонажа в метрах"
	_details_body.add_child(_labeled_row("Рост, м", _det_height))

	_det_visible = _make_spin(0.1, 1.0, 0.01, 1.0, func(_v): pass)
	_det_visible.tooltip_text = "Какая часть силуэта видна (0.55 — сидящий за скамьёй)"
	_details_body.add_child(_labeled_row("Видно", _det_visible))

	var brush_row := HBoxContainer.new()
	brush_row.add_theme_constant_override("separation", 4)
	_details_body.add_child(brush_row)

	_btn_brush_place = Button.new()
	_btn_brush_place.toggle_mode = true
	_btn_brush_place.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_brush_place.text = "Кисть: поставить"
	_btn_brush_place.tooltip_text = "Включи и кликай по полу в 3D-вьюпорте — персонаж встанет в точку клика. Повторный клик по кнопке выключает кисть."
	_btn_brush_place.button_pressed = brush_enabled and brush_mode == "place"
	_btn_brush_place.toggled.connect(_on_brush_toggled.bind("place"))
	brush_row.add_child(_btn_brush_place)

	if ConfessionSeat.find_confession(def.id) != null:
		_btn_brush_seat = Button.new()
		_btn_brush_seat.toggle_mode = true
		_btn_brush_seat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_btn_brush_seat.text = "Кисть: на скамью"
		_btn_brush_seat.tooltip_text = "Включи и кликни по маркеру ConfessionSeat в 3D-вьюпорте — этот прихожанин сядет на этот слот."
		_btn_brush_seat.button_pressed = brush_enabled and brush_mode == "seat"
		_btn_brush_seat.toggled.connect(_on_brush_toggled.bind("seat"))
		brush_row.add_child(_btn_brush_seat)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 4)
	_details_body.add_child(add_row)
	var add_btn := Button.new()
	add_btn.text = "＋ В сцену"
	add_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_btn.tooltip_text = "Добавить персонажа в текущую сцену перед камерой редактора"
	add_btn.pressed.connect(_on_add_character.bind(false))
	add_row.add_child(add_btn)
	var route_btn := Button.new()
	route_btn.text = "＋ С маршрутом"
	route_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	route_btn.tooltip_text = "Добавить персонажа и Path3D-маршрут (точки кривой правятся в 3D-вьюпорте)"
	route_btn.pressed.connect(_on_add_character.bind(true))
	add_row.add_child(route_btn)


func _build_sprite_details(sprite: CharacterSprite) -> void:
	_details_body.add_child(HSeparator.new())
	_details_body.add_child(_section("Выбрано в сцене: %s" % str(sprite.name)))

	var emo_items := _emotion_items(sprite.expressions, sprite.emotion)
	var emo := _make_option(emo_items, sprite.emotion, func(key):
		if _syncing:
			return
		_on_sprite_prop_changed("emotion", str(key)))
	_details_body.add_child(_labeled_row("Эмоция", emo))

	var pose := _make_option(_pose_items(sprite.poses, sprite.pose), sprite.pose, func(key):
		if _syncing:
			return
		if str(key) != "":
			_on_sprite_prop_changed("pose", str(key)))
	_details_body.add_child(_labeled_row("Поза", pose))

	var anim := _make_option(_anim_items(sprite.animation), sprite.animation, func(key):
		if _syncing:
			return
		_on_sprite_prop_changed("animation", str(key)))
	_details_body.add_child(_labeled_row("Анимация", anim))

	var h := _make_spin(0.0, 4.0, 0.01, sprite.height, func(v: float):
		if _syncing:
			return
		_on_sprite_prop_changed("height", v))
	h.tooltip_text = "Рост персонажа в метрах"
	_details_body.add_child(_labeled_row("Рост, м", h))

	var vis := _make_spin(0.1, 1.0, 0.01, sprite.visible_part, func(v: float):
		if _syncing:
			return
		_on_sprite_prop_changed("visible_part", v))
	vis.tooltip_text = "Какая часть силуэта видна"
	_details_body.add_child(_labeled_row("Видно", vis))

	var route_btn := Button.new()
	route_btn.text = "＋ Маршрут к выбранному"
	route_btn.tooltip_text = "Создать Path3D рядом с выбранным CharacterSprite и включить движение по нему"
	route_btn.pressed.connect(_on_add_route_to_selected)
	_details_body.add_child(route_btn)


func _build_seat_details(seat: ConfessionSeat) -> void:
	_details_body.add_child(HSeparator.new())
	_details_body.add_child(_section("Слот скамьи: %s" % str(seat.name)))

	var occ := LineEdit.new()
	occ.text = seat.occupant
	occ.placeholder_text = "id карточки из data/confessions (пусто — свободно)"
	occ.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	occ.tooltip_text = "Кто сидит на этом слоте. Пусто — место заполнится автоматически по очереди."
	occ.text_submitted.connect(func(t: String):
		_set_prop_undoable(seat, "occupant", t.strip_edges(), "Слот: прихожанин"))
	occ.focus_exited.connect(func():
		_set_prop_undoable(seat, "occupant", occ.text.strip_edges(), "Слот: прихожанин"))
	_details_body.add_child(_labeled_row("Прихожанин", occ))

	var vis := _make_spin(0.2, 1.0, 0.01, seat.visible_part, func(v: float):
		_set_prop_undoable(seat, "visible_part", v, "Слот: видимая часть"))
	_details_body.add_child(_labeled_row("Видно часть", vis))

	var raise_sp := _make_spin(0.0, 1.5, 0.01, seat.raise_y, func(v: float):
		_set_prop_undoable(seat, "raise_y", v, "Слот: подъём"))
	_details_body.add_child(_labeled_row("Подъём, м", raise_sp))

	var fwd := _make_spin(0.0, 1.5, 0.01, seat.stand_forward, func(v: float):
		_set_prop_undoable(seat, "stand_forward", v, "Слот: шаг вперёд"))
	fwd.tooltip_text = "На сколько метров прихожанин выходит вперёд (к алтарю) перед подъёмом со скамьи"
	_details_body.add_child(_labeled_row("Шаг вперёд", fwd))


func _on_sprite_prop_changed(prop: String, value: Variant) -> void:
	if _sel_sprite == null or not is_instance_valid(_sel_sprite):
		return
	_set_prop_undoable(_sel_sprite, prop, value, "Персонаж: " + prop)


# ---------------------------------------------------------------- Кисть и постановка

func _on_brush_toggled(pressed: bool, mode: String) -> void:
	if _syncing:
		return
	if pressed:
		if _selected_def() == null:
			_set_status("Сначала выбери персонажа в списке")
			_sync_brush_buttons()
			return
		brush_enabled = true
		brush_mode = mode
		var def := _selected_def()
		var title := _def_title(def, _selected_def_path)
		if mode == "seat":
			_set_status("Кисть «на скамью»: кликни по маркеру ConfessionSeat в 3D-вьюпорте — «%s» сядет на этот слот." % title)
		else:
			_set_status("Кисть «поставить»: кликай по полу в 3D-вьюпорте — «%s» встанет в точку клика. Повторный клик по кнопке — выключить." % title)
	else:
		if brush_mode == mode:
			brush_enabled = false
			_set_status("Кисть выключена")
	_sync_brush_buttons()


func _sync_brush_buttons() -> void:
	if _btn_brush_place != null and is_instance_valid(_btn_brush_place):
		_btn_brush_place.set_pressed_no_signal(brush_enabled and brush_mode == "place")
	if _btn_brush_seat != null and is_instance_valid(_btn_brush_seat):
		_btn_brush_seat.set_pressed_no_signal(brush_enabled and brush_mode == "seat")


## Вызывается из plugin.gd._forward_3d_gui_input. true — событие поглощено кистью.
func handle_viewport_input(camera: Camera3D, event: InputEvent) -> bool:
	if not brush_enabled or camera == null:
		return false
	var mb := event as InputEventMouseButton
	if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed:
		return false
	if mb.alt_pressed or mb.ctrl_pressed or mb.shift_pressed or mb.meta_pressed:
		return false
	var origin := camera.project_ray_origin(mb.position)
	var dir := camera.project_ray_normal(mb.position)
	if brush_mode == "seat":
		var seat := _seat_under_ray(origin, dir)
		if seat == null:
			_set_status("Не попал по слоту: кликни ближе к маркеру ConfessionSeat")
			return true
		_assign_seat_occupant(seat)
		return true
	var hit: Variant = Plane(Vector3.UP, 0.0).intersects_ray(origin, dir)
	if hit == null:
		return false
	_place_character_at(hit, false)
	return true


func _seat_under_ray(origin: Vector3, dir: Vector3) -> ConfessionSeat:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return null
	var best: ConfessionSeat = null
	var best_d := 0.9
	var best_t := 1.0e9
	for n in root.find_children("*", "", true, false):
		if not (n is ConfessionSeat):
			continue
		var seat := n as ConfessionSeat
		var center := seat.global_position + Vector3(0.0, 0.5, 0.0)
		var t := (center - origin).dot(dir)
		if t <= 0.0:
			continue
		var closest := origin + dir * t
		var d := closest.distance_to(center)
		if d < best_d or (is_equal_approx(d, best_d) and t < best_t):
			best = seat
			best_d = d
			best_t = t
	return best


func _assign_seat_occupant(seat: ConfessionSeat) -> void:
	var def := _selected_def()
	if def == null:
		_set_status("Сначала выбери прихожанина в списке")
		return
	if ConfessionSeat.find_confession(def.id) == null:
		_set_status("У «%s» нет карточки в data/confessions — на скамью не назначить" % def.id)
		return
	_set_prop_undoable(seat, "occupant", def.id, "Назначить на скамью")
	_set_status("«%s» назначен на слот %s" % [def.id, seat.name])


func _target_parent(scene_root: Node) -> Node:
	for node in EditorInterface.get_selection().get_selected_nodes():
		if node is CharacterStage:
			return node
		if node is Node3D and node.get_parent() is CharacterStage:
			return node.get_parent()
	return scene_root


func _apply_details_to_sprite(sprite: CharacterSprite, def: CharacterDef) -> void:
	sprite.actor_id = def.id
	if _det_emotion != null:
		var emo: Variant = _det_emotion.get_item_metadata(_det_emotion.selected)
		if emo != null:
			sprite.emotion = str(emo)
	if _det_pose != null and not _det_pose.disabled:
		var pose_key: Variant = _det_pose.get_item_metadata(_det_pose.selected)
		if pose_key != null and str(pose_key) != "" and def.poses.has(str(pose_key)):
			sprite.pose = str(pose_key)
	if _det_anim != null:
		var anim: Variant = _det_anim.get_item_metadata(_det_anim.selected)
		if anim != null:
			sprite.animation = str(anim)
	if _det_height != null:
		sprite.height = _det_height.value
	if _det_visible != null:
		sprite.visible_part = _det_visible.value


func _place_character_at(world_pos: Vector3, with_route := false) -> void:
	var scene_root := EditorInterface.get_edited_scene_root()
	if scene_root == null:
		_set_status("Сначала открой сцену, в которую добавлять персонажа")
		return
	var def := _selected_def()
	if def == null:
		_set_status("Выбери персонажа в списке")
		return
	var sprite := def.create_sprite()
	_apply_details_to_sprite(sprite, def)
	var parent := _target_parent(scene_root)
	var parent_3d := parent as Node3D
	if parent_3d != null:
		sprite.position = parent_3d.global_transform.affine_inverse() * world_pos
	else:
		sprite.position = world_pos
	_add_node_undoable(sprite, parent, scene_root, "Поставить персонажа " + def.id)
	if with_route:
		_create_route_for(sprite, scene_root)
	EditorInterface.edit_node(sprite)
	_set_status("Поставлен: %s в %s. Гизмо — положение, эмоция/поза/анимация — в инспекторе или в доке." % [sprite.name, parent.name])


func _on_add_character(with_route: bool) -> void:
	_place_character_at(_spawn_position(), with_route)


func _spawn_position() -> Vector3:
	var vp := EditorInterface.get_editor_viewport_3d(0)
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	if cam == null:
		return Vector3.ZERO
	var forward := -cam.global_transform.basis.z
	forward.y = 0.0
	if forward.length() < 0.001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var pos := cam.global_position + forward * 4.0
	pos.y = 0.0
	return pos


func _on_add_stage() -> void:
	var scene_root := EditorInterface.get_edited_scene_root()
	if scene_root == null:
		_set_status("Сначала открой сцену")
		return
	var stage := CharacterStage.new()
	stage.name = "CharacterStage"
	var parent := _target_parent(scene_root)
	stage.position = parent.to_local(_spawn_position()) if parent is Node3D else _spawn_position()
	_add_node_undoable(stage, parent, scene_root, "Добавить группу CharacterStage")
	EditorInterface.edit_node(stage)
	_refresh_state_tab()
	_set_status("Группа создана: задай день/условие в инспекторе. Выдели группу и ставь персонажей — они лягут внутрь неё.")


func _on_add_route_to_selected() -> void:
	var scene_root := EditorInterface.get_edited_scene_root()
	if scene_root == null:
		_set_status("Сначала открой сцену")
		return
	if _sel_sprite != null and is_instance_valid(_sel_sprite) and _sel_sprite != scene_root:
		var path := _create_route_for(_sel_sprite, scene_root)
		if path != null:
			EditorInterface.edit_node(path)
			_set_status("Маршрут %s создан. Тяни точки кривой в 3D-вьюпорте; клик по кривой добавляет точку." % path.name)
		return
	_set_status("Выбери в сцене CharacterSprite (персонажа-спрайт)")


func _create_route_for(sprite: CharacterSprite, scene_root: Node) -> Path3D:
	var parent := sprite.get_parent()
	if parent == null:
		return null
	var path := Path3D.new()
	path.name = "Route_" + str(sprite.name)
	var curve := Curve3D.new()
	# Точки в локальных координатах родителя: от персонажа вперёд и вбок.
	var base := sprite.position
	curve.add_point(base)
	curve.add_point(base + Vector3(0.0, 0.0, -1.6))
	curve.add_point(base + Vector3(1.4, 0.0, -3.0))
	if undo_redo == null:
		_do_attach_route(sprite, path, curve, scene_root)
	else:
		undo_redo.create_action("Добавить маршрут")
		undo_redo.add_do_method(self, "_do_attach_route", sprite, path, curve, scene_root)
		undo_redo.add_do_reference(path)
		undo_redo.add_undo_method(self, "_undo_attach_route", sprite, path)
		undo_redo.commit_action()
	return path


func _do_attach_route(sprite: CharacterSprite, path: Path3D, curve: Curve3D, scene_root: Node) -> void:
	if not is_instance_valid(sprite) or not is_instance_valid(path):
		return
	var parent := sprite.get_parent()
	if parent == null:
		return
	path.curve = curve
	parent.add_child(path, true)
	path.owner = scene_root
	path.position = Vector3.ZERO
	sprite.route_path = sprite.get_path_to(path)
	sprite.route_mode = "loop"
	sprite.route_speed = 1.2


func _undo_attach_route(sprite: CharacterSprite, path: Path3D) -> void:
	if is_instance_valid(sprite):
		sprite.route_path = NodePath()
		sprite.route_mode = "off"
	if is_instance_valid(path) and path.get_parent() != null:
		path.get_parent().remove_child(path)


# ---------------------------------------------------------------- Выделение в сцене

func _on_selection_changed() -> void:
	if _syncing:
		return
	_syncing = true
	_sel_sprite = null
	_sel_seat = null
	_sel_stage = null
	var sel := EditorInterface.get_selection()
	if sel != null:
		for n in sel.get_selected_nodes():
			if n is CharacterSprite:
				_sel_sprite = n as CharacterSprite
			elif n is ConfessionSeat:
				_sel_seat = n as ConfessionSeat
			elif n is CharacterStage:
				_sel_stage = n as CharacterStage
	if _sel_sprite != null:
		var p := _def_path_for_id(_sel_sprite.actor_id)
		if p != "" and p != _selected_def_path:
			_selected_def_path = p
			_update_row_highlight()
	_syncing = false
	_refresh_details()


# ---------------------------------------------------------------- Состояние сцены

func _find_director() -> StageDirector:
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return null
	if root is StageDirector:
		return root as StageDirector
	for n in root.find_children("*", "", true, false):
		if n is StageDirector:
			return n as StageDirector
	return null


func _open_period(day: int, phase: int) -> void:
	var director := _find_director()
	if not director:
		return
	var target := director.period_branch(day, phase)
	if not target:
		_set_status("Период отсутствует в этой сцене")
		return
	var path := str(director.get_path_to(target))
	_chk_preview.set_pressed_no_signal(true)
	_opt_day.select(day)
	_opt_phase.select(phase + 1)
	_on_preview_ui_changed()
	_selection.clear()
	_selection.add_node(target)
	EditorInterface.edit_node(target)
	_set_status("Добавляй объекты в " + path)


func _refresh_state_tab() -> void:
	if _state_controls == null:
		return
	var d := _find_director()
	var has := d != null
	_syncing = true
	_state_controls.visible = has
	_btn_add_director.visible = not has
	_director_label.text = ("StageDirector: %s" % str(d.get_path())) if has else "В сцене нет StageDirector — добавь его, чтобы превью состояния хранилось в сцене."
	if has:
		_chk_preview.button_pressed = d.preview_enabled
		_opt_day.select(clampi(d.preview_day, 0, 3))
		_opt_phase.select(clampi(d.preview_phase + 1, 0, StageKit.PHASE_LABELS.size() - 1))
		_opt_stage.select(clampi(d.preview_day0_stage + 1, 0, StageKit.DAY0_STAGE_LABELS.size()))
		_chk_tasks.button_pressed = d.preview_all_tasks_done
		_chk_repairs.button_pressed = d.preview_all_repairs_done
	_syncing = false
	_refresh_stage_list()


func _on_preview_ui_changed() -> void:
	if _syncing:
		return
	var d := _find_director()
	if d == null:
		return
	var vals := {
		"preview_enabled": _chk_preview.button_pressed,
		"preview_day": _opt_day.selected,
		"preview_phase": _opt_phase.selected - 1,
		"preview_day0_stage": _opt_stage.selected - 1,
		"preview_all_tasks_done": _chk_tasks.button_pressed,
		"preview_all_repairs_done": _chk_repairs.button_pressed,
	}
	var keys: Array = []
	for k in vals:
		if d.get(k) != vals[k]:
			keys.append(k)
	if keys.is_empty():
		_refresh_stage_list()
		return
	if undo_redo != null:
		undo_redo.create_action("Превью состояния сцены")
		for k in keys:
			undo_redo.add_do_property(d, k, vals[k])
			undo_redo.add_undo_property(d, k, d.get(k))
		undo_redo.commit_action()
	else:
		for k in keys:
			d.set(k, vals[k])
	_refresh_stage_list()


func _on_reset_preview() -> void:
	var d := _find_director()
	if d == null:
		return
	_set_prop_undoable(d, "preview_enabled", false, "Сбросить превью сцены")
	_refresh_state_tab()


func _on_add_director() -> void:
	var scene_root := EditorInterface.get_edited_scene_root()
	if scene_root == null:
		_set_status("Сначала открой сцену")
		return
	var d := StageDirector.new()
	d.name = "StageDirector"
	_add_node_undoable(d, scene_root, scene_root, "Добавить StageDirector")
	_refresh_state_tab()
	EditorInterface.edit_node(d)
	_set_status("StageDirector добавлен в корень сцены")


func _stage_condition_text(st: CharacterStage) -> String:
	var parts: Array[String] = []
	if st.day >= 0:
		parts.append("день %d" % st.day)
	if st.phase >= 0:
		parts.append(StageKit.PHASE_LABELS[clampi(st.phase + 1, 0, StageKit.PHASE_LABELS.size() - 1)])
	if st.day0_stage_min >= 0 or st.day0_stage_max >= 0:
		var lo := st.day0_stage_min if st.day0_stage_min >= 0 else 0
		var hi := st.day0_stage_max if st.day0_stage_max >= 0 else StageKit.DAY0_STAGE_LABELS.size() - 1
		parts.append("День 0: этап %d..%d" % [lo, hi])
	if not st.condition.is_empty():
		parts.append(st.condition)
	if parts.is_empty():
		return "всегда"
	return ", ".join(parts)


func _refresh_stage_list() -> void:
	if _stage_list == null:
		return
	for c in _stage_list.get_children():
		_stage_list.remove_child(c)
		c.queue_free()
	var root := EditorInterface.get_edited_scene_root()
	if root == null:
		return
	_periods.visible = false
	var stages := StageKit.find_stages(root)
	if stages.is_empty():
		_stage_list.add_child(_hint("В сцене нет групп CharacterStage. Создай группу, положи в неё персонажей и задай день/условие — она будет видна только когда условие выполнено."))
		return
	var d := _find_director()
	if d:
		_periods.visible = d.period_branch(0, 0) != null
		if not d.preview_changed.is_connected(_refresh_state_tab):
			d.preview_changed.connect(_refresh_state_tab)
	var active := d != null and d.preview_enabled
	for i in _periods.get_child_count():
		var button := _periods.get_child(i) as Button
		button.set_pressed_no_signal(active and i == d.preview_day * 4 + d.preview_phase + 1)
	for st in stages:
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.clip_text = true
		btn.custom_minimum_size = Vector2(0, 24)
		var title := st.stage_name if not st.stage_name.is_empty() else str(st.name)
		if st.get_parent() is CharacterStage:
			title = str(st.get_parent().name) + " / " + title
		var state_txt := "—"
		if active:
			state_txt = "видна" if st.is_visible_in_tree() else "скрыта"
		btn.text = "%s  [%s] — %s" % [title, _stage_condition_text(st), state_txt]
		btn.tooltip_text = "Условие: %s\nКлик — выделить группу в сцене и дереве" % _stage_condition_text(st)
		btn.pressed.connect(_on_stage_row_pressed.bind(st))
		_stage_list.add_child(btn)


func _on_stage_row_pressed(st: CharacterStage) -> void:
	if is_instance_valid(st):
		EditorInterface.edit_node(st)


# ---------------------------------------------------------------- Изоляция локаций

func _on_toggle_isolation() -> void:
	var root := EditorInterface.get_edited_scene_root()
	if root == null or not ("editor_isolate" in root):
		_set_status("В этой сцене нет изоляции локаций (нужен scene_isolation.gd на корне сцены)")
		return
	var next := not bool(root.get("editor_isolate"))
	_set_prop_undoable(root, "editor_isolate", next, "Изоляция локаций в редакторе")
	_set_status("Доп. локации в редакторе: %s" % ("скрыты" if next else "показаны"))


# ---------------------------------------------------------------- Риги

func _refresh_rigs() -> void:
	if _rig_list == null:
		return
	for child in _rig_list.get_children():
		_rig_list.remove_child(child)
		child.queue_free()
	var rigs := _find_files("*.rig.tres")
	if rigs.is_empty():
		_rig_list.add_child(_hint("Риги не найдены. Положи <имя>.rig.tres в папку персонажа."))
		return
	for path in rigs:
		_rig_list.add_child(_make_rig_row(path))


func _make_rig_row(path: String) -> Control:
	var def: Resource = load(path)
	var display := str(def.get("display_name")) if def != null and str(def.get("display_name")) != "" else path.get_file().get_basename()

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)

	var label := Label.new()
	label.text = display
	label.clip_text = true
	label.tooltip_text = path
	box.add_child(label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	box.add_child(row)

	var bench_btn := Button.new()
	bench_btn.text = "Стенд"
	bench_btn.tooltip_text = "Открыть тест-стенд (F6 для запуска)"
	bench_btn.pressed.connect(_on_open_bench.bind(path))
	row.add_child(bench_btn)

	var add_3d := Button.new()
	add_3d.text = "+ 3D"
	add_3d.tooltip_text = "Добавить SpriteRig3D в текущую сцену (билборд в мире, свет, normal map)"
	add_3d.pressed.connect(_on_add_rig.bind(path, true))
	row.add_child(add_3d)

	var add_2d := Button.new()
	add_2d.text = "+ 2D"
	add_2d.tooltip_text = "Добавить SpriteRig (Node2D) в текущую сцену — для UI/CanvasLayer"
	add_2d.pressed.connect(_on_add_rig.bind(path, false))
	row.add_child(add_2d)

	return box


func _on_open_bench(path: String) -> void:
	EditorInterface.open_scene_from_path(BENCH_SCENE)
	var root := EditorInterface.get_edited_scene_root()
	if root != null and "rig_def" in root:
		root.set("rig_def", load(path))
		_set_status("Стенд открыт для %s — нажми F6" % path.get_file())
	else:
		_set_status("Не удалось назначить rig_def на стенде")


func _on_add_rig(path: String, as_3d: bool) -> void:
	var scene_root := EditorInterface.get_edited_scene_root()
	if scene_root == null:
		_set_status("Сначала открой сцену, в которую добавлять ноду")
		return
	var node: Node
	if as_3d:
		node = Node3D.new()
		node.set_script(load(RIG_3D_SCRIPT))
	else:
		node = Node2D.new()
		node.set_script(load(RIG_2D_SCRIPT))
	node.set("rig_def", load(path))
	if as_3d and not node.get("motion_profile"):
		node.call("_new_profile")
	var def := load(path) as Resource
	var def_name := str(def.get("id")) if def != null else ""
	if def_name == "":
		def_name = path.get_file().get_basename()
	node.name = ("Rig3D_" if as_3d else "Rig2D_") + def_name
	_add_node_undoable(node, scene_root, scene_root, "Добавить риг")
	EditorInterface.edit_node(node)
	_set_status("Добавлено: %s (не забудь сохранить сцену)" % node.name)


# ---------------------------------------------------------------- Поиск файлов

func _find_files(suffix: String) -> Array[String]:
	var found: Array[String] = []
	for root_dir in SCAN_ROOTS:
		_scan_dir(root_dir, suffix, found)
	found.sort()
	return found


func _scan_dir(dir_path: String, suffix: String, found: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full := dir_path.path_join(entry)
		if dir.current_is_dir():
			_scan_dir(full, suffix, found)
		elif entry.ends_with(suffix):
			found.append(full)
		entry = dir.get_next()
	dir.list_dir_end()
