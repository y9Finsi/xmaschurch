@tool
class_name StageKit
extends RefCounted

## Единая логика «состояния сцены» для постановки (CharacterStage / StageDirector).
## Снимок состояния — обычный Dictionary:
##   day: int, phase: int (-1 любая / 0 день / 1 вечер / 2 ночь),
##   day0_stage: int (-1 не важно / 0..6 этап Дня 0),
##   tasks: Dictionary (ключ задачи -> bool), repairs: Dictionary (починка -> bool).
##
## В игре снимок строится из GameState, в редакторе — из полей StageDirector,
## и одни и те же условия is_active_for(snap) решают, что видно.

const PHASE_ANY := -1
const DAY_ANY := -1
const STAGE_ANY := -1

const DAY0_STAGE_LABELS: Array[String] = [
	"На пороге",
	"Подойти к алтарю",
	"У алтаря",
	"Открывается дверь",
	"Прихожанин идёт",
	"Разговор с прихожанином",
	"Найти спальню",
]

const PHASE_LABELS: Array[String] = ["Любая", "День", "Вечер", "Ночь"]

## Этап Дня 0, когда прихожанин уже ждёт у алтаря (GameState.Day0Stage.PARISHIONER_WAITING).
const DAY0_PARISHIONER_WAITING := 5


static func make_snapshot(day: int, phase: int = -1, day0_stage: int = -1,
		tasks: Dictionary = {}, repairs: Dictionary = {}) -> Dictionary:
	return {
		"day": day,
		"phase": phase,
		"day0_stage": day0_stage,
		"tasks": tasks.duplicate(),
		"repairs": repairs.duplicate(),
	}


## Снимок из живого GameState (в игре). Вне игры/редактора возвращает пустой день.
static func snapshot_from_game_state() -> Dictionary:
	var state := _game_state()
	if state == null:
		return make_snapshot(0, -1, -1)
	var day := int(state.get("day"))
	var phase := int(state.get("phase"))
	var stage := int(state.get("day0_stage"))
	var tasks: Dictionary = state.get("current_tasks") if state.get("current_tasks") != null else {}
	var repairs: Dictionary = state.get("completed_repairs") if state.get("completed_repairs") != null else {}
	return make_snapshot(day, phase, stage, tasks, repairs)


## Ключи задач дня (из GameState.DAY_TASKS) без создания автолоада — работает и в редакторе.
static func day_task_keys(day: int) -> Array:
	var script := load("res://scripts/game_state.gd") as GDScript
	if script == null:
		return []
	var consts: Dictionary = script.get_script_constant_map()
	var table: Dictionary = consts.get("DAY_TASKS", {})
	var tasks: Dictionary = table.get(day, {})
	return tasks.keys()


## Ключи починок (задачи, которые пишутся в completed_repairs).
static func day_repair_keys(day: int) -> Array:
	var out: Array = []
	for key in day_task_keys(day):
		var k := str(key)
		if k.begins_with("fix_"):
			out.append(k)
	return out


## Условие в виде строки:
##   ""              — всегда
##   "task:<id>"     — задача выполнена
##   "repair:<id>"   — починка выполнена
##   "day>=2" / "day<=1"
##   "day0>=5" / "day0<=2"  — этап Дня 0
##   "phase==2"
##   "<id>"          — ключ задачи или починки (без префикса)
##   "!<условие>"    — отрицание
static func condition_met(condition: String, snap: Dictionary) -> bool:
	var c := condition.strip_edges()
	if c.is_empty():
		return true
	var negate := false
	if c.begins_with("!"):
		negate = true
		c = c.substr(1).strip_edges()
	var ok := _eval(c, snap)
	return not ok if negate else ok


static func _eval(c: String, snap: Dictionary) -> bool:
	if c.begins_with("task:"):
		return bool(_dict(snap, "tasks").get(c.substr(5).strip_edges(), false))
	if c.begins_with("repair:"):
		return bool(_dict(snap, "repairs").get(c.substr(7).strip_edges(), false))
	if c.begins_with("day>="):
		return int(snap.get("day", 0)) >= _int(c.substr(5))
	if c.begins_with("day<="):
		return int(snap.get("day", 0)) <= _int(c.substr(5))
	if c.begins_with("day=="):
		return int(snap.get("day", 0)) == _int(c.substr(5))
	if c.begins_with("day0>="):
		return int(snap.get("day0_stage", 0)) >= _int(c.substr(6))
	if c.begins_with("day0<="):
		return int(snap.get("day0_stage", 0)) <= _int(c.substr(6))
	if c.begins_with("day0=="):
		return int(snap.get("day0_stage", 0)) == _int(c.substr(6))
	if c.begins_with("phase=="):
		return int(snap.get("phase", -1)) == _int(c.substr(7))
	return bool(_dict(snap, "tasks").get(c, false)) or bool(_dict(snap, "repairs").get(c, false))


static func _int(s: String) -> int:
	var t := s.strip_edges()
	return int(t) if t.is_valid_int() else 0


static func _dict(snap: Dictionary, key: String) -> Dictionary:
	var v: Variant = snap.get(key, {})
	return v if v is Dictionary else {}


static func _game_state() -> Node:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		return (loop as SceneTree).root.get_node_or_null("GameState")
	return null


## Все CharacterStage внутри root (рекурсивно).
static func find_stages(root: Node) -> Array[CharacterStage]:
	var out: Array[CharacterStage] = []
	if root == null:
		return out
	_collect_stages(root, out)
	return out


static func _collect_stages(node: Node, out: Array[CharacterStage]) -> void:
	if node is CharacterStage:
		out.append(node as CharacterStage)
		return
	for child in node.get_children():
		_collect_stages(child, out)


## Применить снимок ко всем группам сцены.
## active = true — показать только те группы, чьи условия выполнены (превью/игра);
## active = false — снять превью (в редакторе снова видно всё, как есть в сцене).
## Дополнительно уведомляет узлы с методом on_stage_preview(snap, active) —
## например ConfessionSeat (превью сидящих прихожан) и Дни/День 0/Вступление/Parishioner (силуэт).
static func apply_snapshot(root: Node, snap: Dictionary, active: bool) -> void:
	if root == null:
		return
	for stage in find_stages(root):
		if active:
			stage.apply_preview(snap)
		else:
			stage.clear_preview()
	if root.has_method("on_stage_preview"):
		root.call("on_stage_preview", snap, active)
	for node in root.find_children("*", "", true, false):
		if node.has_method("on_stage_preview"):
			node.call("on_stage_preview", snap, active)
