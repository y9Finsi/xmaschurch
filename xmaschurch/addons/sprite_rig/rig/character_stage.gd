@tool
class_name CharacterStage
extends Node3D

## Группа постановки: персонажи/объекты, которые в игре видны только при выполненных
## условиях (день, фаза, этап Дня 0, задача/починка). В редакторе видна всегда, если
## не включено превью состояния (StageDirector или вкладка «Дни» в доке).
##
## Детей-CharacterSprite расставляй гизмо прямо в сцене; условия задаются здесь.
## Условия не зависят от кода игры: те же поля читает и превью в редакторе.

@export_tool_button("Показать этот период", "GuiVisibilityVisible") var show_period = _preview.bind(true)
@export_tool_button("Показать все дни", "GuiVisibilityHidden") var show_all = _preview.bind(false)

## Название группы для себя (в дереве сцены и инспекторе).
@export var stage_name: String = ""

@export_group("Условия")
## День, в который видна группа. -1 — любой день.
@export_range(-1, 3, 1) var day: int = -1
## Фаза: -1 — любая, 0 — день, 1 — вечер, 2 — ночь.
@export_enum("Любая:-1", "День:0", "Вечер:1", "Ночь:2") var phase: int = -1
## Этап Дня 0 (GameState.Day0Stage), от. -1 — не проверять.
@export_range(-1, 6, 1) var day0_stage_min: int = -1
## Этап Дня 0, до. -1 — не проверять.
@export_range(-1, 6, 1) var day0_stage_max: int = -1
## Доп. условие: ключ задачи/починки, "task:id", "repair:id", "day>=2", "day0>=5", "!ключ".
@export var condition: String = ""
## Скрывать группу, когда условия не выполнены (выключено — группа видна всегда).
@export var hide_when_inactive: bool = true


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_refresh()
	var state := _state()
	if state != null and state.has_signal("state_changed") and not state.state_changed.is_connected(_refresh):
		state.state_changed.connect(_refresh)


func _state() -> Node:
	return get_node_or_null("/root/GameState")


## Выполнены ли условия группы для снимка состояния (см. StageKit).
func is_active_for(snap: Dictionary) -> bool:
	if day >= 0 and int(snap.get("day", -1)) != day:
		return false
	var selected_phase := int(snap.get("phase", -1))
	if phase >= 0 and selected_phase >= 0 and selected_phase != phase:
		return false
	var stage := int(snap.get("day0_stage", -1))
	if stage >= 0:
		if day0_stage_min >= 0 and stage < day0_stage_min:
			return false
		if day0_stage_max >= 0 and stage > day0_stage_max:
			return false
	return StageKit.condition_met(condition, snap)


var _original_visibility: Variant = null


func apply_preview(snap: Dictionary) -> void:
	if _original_visibility == null:
		_original_visibility = visible
	visible = is_active_for(snap) if hide_when_inactive else true


## Вернуть видимость, заданную до предпросмотра.
func clear_preview() -> void:
	if _original_visibility != null:
		visible = _original_visibility
		_original_visibility = null


func _refresh() -> void:
	if Engine.is_editor_hint():
		return
	visible = not hide_when_inactive or is_active_for(StageKit.snapshot_from_game_state())
	process_mode = PROCESS_MODE_INHERIT if visible else PROCESS_MODE_DISABLED

# Берём условия из ветки и её родителей. Названия папок можно менять.
func _preview(only_selection: bool) -> void:
	if not Engine.is_editor_hint():
		return
	var selected_day := -1
	var selected_phase := -1
	var current: Node = self
	while current:
		if current is CharacterStage:
			if selected_day < 0:
				selected_day = current.day
			if selected_phase < 0:
				selected_phase = current.phase
		elif current.has_method("set_period_preview"):
			current.set_period_preview(selected_day if only_selection else -1, selected_phase)
			return
		current = current.get_parent()
	# Предметы с условием дня могут находиться рядом со своей мебелью.
	var director := get_node_or_null("%Дни")
	if director and director.has_method("set_period_preview"):
		director.set_period_preview(selected_day if only_selection else -1, selected_phase)
