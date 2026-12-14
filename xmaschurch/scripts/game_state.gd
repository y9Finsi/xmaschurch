extends Node

signal state_changed

enum Phase { DAY, EVENING, NIGHT }

const DAY_TASKS: Dictionary = {
	0: {
		"tidy": "Навести порядок",
	},
	1: {
		"clean_yard": "Убрать сад",
		"cook": "Приготовить еду",
		"fix_fence": "Починить забор",
	},
	2: {
		"clean_yard": "Убрать сад",
		"cook": "Приготовить еду",
		"fix_organ": "Починить орган",
	},
	3: {
		"clean_yard": "Убрать сад",
		"cook": "Приготовить еду",
		"fix_cross": "Починить крест на крыше",
	},
}

var day: int = 0
var phase: Phase = Phase.DAY
var current_tasks: Dictionary = {}

func _ready() -> void:
	_load_tasks_for_day(day)

func _load_tasks_for_day(d: int) -> void:
	current_tasks.clear()
	if DAY_TASKS.has(d):
		for task_id in DAY_TASKS[d].keys():
			current_tasks[task_id] = false

func complete_task(task_id: String) -> void:
	if current_tasks.has(task_id) and not current_tasks[task_id]:
		current_tasks[task_id] = true
		state_changed.emit()

func all_tasks_done() -> bool:
	for done in current_tasks.values():
		if not done:
			return false
	return true

func advance_phase() -> void:
	match phase:
		Phase.DAY:
			phase = Phase.EVENING
		Phase.EVENING:
			phase = Phase.NIGHT
		Phase.NIGHT:
			phase = Phase.DAY
			day += 1
			_load_tasks_for_day(day)
	state_changed.emit()

func get_phase_name() -> String:
	match phase:
		Phase.DAY:
			return "День"
		Phase.EVENING:
			return "Вечер"
		Phase.NIGHT:
			return "Ночь"
	return ""

func get_hud_text() -> String:
	var lines: Array[String] = ["День %d — %s" % [day, get_phase_name()], ""]
	if DAY_TASKS.has(day):
		for task_id in DAY_TASKS[day].keys():
			var done: bool = current_tasks.get(task_id, false)
			var mark := "[x]" if done else "[ ]"
			lines.append("%s %s" % [mark, DAY_TASKS[day][task_id]])
	return "\n".join(lines)
