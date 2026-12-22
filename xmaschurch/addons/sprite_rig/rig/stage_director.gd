@tool
class_name StageDirector
extends Node

## Контроллер превью состояния сцены (только редактор).
## Живёт в сцене (обычно ребёнок корня, например Мир/Дни).
## В редакторе показывает сцену такой, какой она будет в игре при выбранных
## дне/фазе/этапе Дня 0/задачах: все CharacterStage сцены получают снимок и
## прячутся/показываются по своим условиям. В игре не работает — там группы
## сами читают GameState.
##
## Выберите ветку дня или фазы и нажмите «Показать этот период» в инспекторе.
## Перед сохранением сцены превью снимается, чтобы в .tscn не попали чужие visible=false.

signal preview_changed

@export_group("Превью в редакторе")
## Включить превью состояния (в игре игнорируется).
@export var preview_enabled: bool = false:
	set(v):
		preview_enabled = v
		_apply()
## День 0..3.
@export_range(0, 3, 1) var preview_day: int = 0:
	set(v):
		preview_day = v
		_apply()
## -1 — любая, 0 — день, 1 — вечер, 2 — ночь.
@export_enum("Любая:-1", "День:0", "Вечер:1", "Ночь:2") var preview_phase: int = -1:
	set(v):
		preview_phase = v
		_apply()
## -1 — не важно, 0..6 — этап Дня 0.
@export_range(-1, 6, 1) var preview_day0_stage: int = -1:
	set(v):
		preview_day0_stage = v
		_apply()
## Пометить все задачи выбранного дня выполненными.
@export var preview_all_tasks_done: bool = false:
	set(v):
		preview_all_tasks_done = v
		_apply()
## Пометить все починки выбранного дня выполненными.
@export var preview_all_repairs_done: bool = false:
	set(v):
		preview_all_repairs_done = v
		_apply()


func _ready() -> void:
	if Engine.is_editor_hint():
		_apply()


func _notification(what: int) -> void:
	if not Engine.is_editor_hint():
		return
	if what == NOTIFICATION_EDITOR_PRE_SAVE:
		# Не даём превью утащить visible=false в файл сцены.
		StageKit.apply_snapshot(_root(), {}, false)
	elif what == NOTIFICATION_EDITOR_POST_SAVE:
		_apply()
	elif what == NOTIFICATION_EXIT_TREE:
		StageKit.apply_snapshot(_root(), {}, false)


## Корень редактируемой сцены (владелец этого узла).
func _root() -> Node:
	if owner != null:
		return owner
	return get_parent()


## Снимок состояния по полям превью — тот же формат, что и у GameState.
func preview_snapshot() -> Dictionary:
	var tasks: Dictionary = {}
	var repairs: Dictionary = {}
	if preview_all_tasks_done:
		for key in StageKit.day_task_keys(preview_day):
			tasks[str(key)] = true
	if preview_all_repairs_done:
		for key in StageKit.day_repair_keys(preview_day):
			repairs[str(key)] = true
	return StageKit.make_snapshot(preview_day, preview_phase, preview_day0_stage, tasks, repairs)


func _apply() -> void:
	if not Engine.is_editor_hint():
		return
	if not is_inside_tree():
		return
	var root := _root()
	if root == null:
		return
	StageKit.apply_snapshot(root, preview_snapshot(), preview_enabled)

func set_period_preview(day: int, phase: int) -> void:
	if not Engine.is_editor_hint():
		return
	if day >= 0:
		preview_day = day
		preview_phase = phase
	preview_enabled = day >= 0
	preview_changed.emit()


func period_branch(day: int, phase: int) -> CharacterStage:
	for branch in get_children():
		if branch is CharacterStage and branch.day == day:
			if phase < 0:
				return branch
			for period in branch.get_children():
				if period is CharacterStage and period.phase == phase:
					return period
	return null
