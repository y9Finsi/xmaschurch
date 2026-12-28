extends Node

const Cues := preload("res://scripts/game_cues.gd")

signal state_changed
signal daylight_progress_changed
## Все задачи текущего дня выполнены (эмитится из complete_task).
signal tasks_all_done
## Очередь исповедей завершена (хелпер для ConfessionQueue / DayFlow).
signal confessions_finished

enum Phase { DAY, EVENING, NIGHT }
enum RedRoomAnswer { UNSET, TRUST_ANGEL, TRUST_DEMON }
enum SnowRoadChoice { UNSET, FAMILY, FATHER }
## Position at the last axe strike in Dream 0. Direct chapter starts use the clearing marker.
var tree_impact := Vector3.INF
## Kept independently of the Red Room answer, for Day 4 consequences.
var snow_road_choice: SnowRoadChoice = SnowRoadChoice.UNSET

## Last choice from Dream 2 across scene changes; not inferred from score.
var red_room_answer: RedRoomAnswer = RedRoomAnswer.UNSET
enum Day2Stage { MORNING, RING, BREAKFAST, DUTIES, MOLEBEN, PILGRIMAGE, LITIA, SEARCH, ESCAPED, CHASE, COMPLETE, YARD_SAFE, LATCHED }
enum BathAnswer { UNSET, REFUSE, ACCEPT }
enum Day2Bath { NONE, DIRTY_HANDS, DRY_TAP, INSIDE, LOCKED, CLEAN_HANDS, UNDRESSED, SEATED, FIRST_LADLE, SECOND_LADLE, SHOWER, VISION, CHOICE, ANSWERED, DRESSED, LEFT }

var bath_answer: BathAnswer = BathAnswer.UNSET
var day2_bath: Day2Bath = Day2Bath.NONE
var churchyard_latched := false
var day2_ring_placed := false
var day3_routine: Dictionary = {}

# Lives across main-world reloads, like Day 1. No microphone state is serialized.
var day2_story_active := false
var day2_stage: Day2Stage = Day2Stage.MORNING
var day2_retry := 0


## Этапы Дня 0 (см. scenes/events/day_00/day0_sequence.gd).
enum Day0Stage { ARRIVED, NAVE, ALTAR, ENTERING, WALKING, PARISHIONER_WAITING, BEDROOM, OUTSIDE, BACK_GATE, WATCHMAN }

const DAY1_CONFESSION_TASK := "Провести общую исповедь"
const DAY1_CONFESSION_IDS := [
	"day1_01_oldwoman", "day1_02_man", "day1_03_boy", "day1_06_silent",
]

const DAY_TASKS: Dictionary = {
	0: {
		"altar": Day0Data.ALTAR_GOAL,
		"bedroom": Day0Data.BEDROOM_GOAL,
	},
	1: {
		"clean_yard": "Убрать территорию храма",
		"chop_wood": "Нарубить дрова для бани",
		"deliver_water": "Набрать воды из колодца",
	},
	2: {
		"clean_yard": "Убрать двор",
		"cook": "Приготовить еду",
		"fix_organ": "Починить орган",
	},
	3: {
		"clean_yard": "Убрать мусор во дворе",
		"chop_wood": "Нарубить дров",
		"decorate_tree": "Нарядить ёлку в храме",
		"fix_cross": "Починить крест",
	},
}

var day: int = 0
## День 0 начинается вечером (сразу после холодного старта), дневной фазы в нём нет.
var phase: Phase = Phase.EVENING
var current_tasks: Dictionary = {}
var _partial_tasks := {}
## Day 1 story state lives here, not on the currently instantiated world.
var day1_routine: Dictionary = {}
var completed_repairs: Dictionary = {}
var temptation: int = 0
var faith: int = 0
var washed_night_two := false
var confession_results: Dictionary = {}
const ENDING_SCREEN := "res://scenes/ui/ending_screen.tscn"
var last_ending: String = ""
# Stays in this autoload across the forest -> ending scene swap. Never seek
# back to the start or reparent the stream player when the credits arrive.
var _family_ending_music: AudioStreamPlayer
## Холодный старт: герой уже вошёл в храм.
var has_entered_church: bool = false
## День 0: этап знакомства в храме.
var day0_stage: Day0Stage = Day0Stage.ARRIVED
## Исповеди, которые игрок перебил (id -> true).
var confession_interrupted: Dictionary = {}
## Ночной бит у двери: день, в который он уже сыгран (-1 — ещё не был).
var night_beat_day: int = -1
## Отладка: не спавнить игрока в спальне при загрузке сцены (телепорт из DebugMenu).
var skip_day_spawn: bool = false


func reset_game() -> void:
	stop_family_ending_music()
	day = 0
	phase = Phase.EVENING
	temptation = 0
	faith = 0
	red_room_answer = RedRoomAnswer.UNSET
	tree_impact = Vector3.INF
	snow_road_choice = SnowRoadChoice.UNSET
	washed_night_two = false
	confession_results.clear()
	confession_interrupted.clear()
	completed_repairs.clear()
	day1_routine.clear()
	day2_story_active = false
	day2_stage = Day2Stage.MORNING
	day2_retry = 0
	bath_answer = BathAnswer.UNSET
	day2_bath = Day2Bath.NONE
	churchyard_latched = false
	day2_ring_placed = false
	day3_routine.clear()
	last_ending = ""
	has_entered_church = false
	day0_stage = Day0Stage.ARRIVED
	night_beat_day = -1
	skip_day_spawn = false
	_load_tasks_for_day(day)
	state_changed.emit()


## Сторож запирает главные ворота перед первым сном.
func front_gate_closed() -> bool:
	if day == 3 and day3_routine.get("cross_straight", false) and day3_routine.get("main_open", false):
		return false
	return day > 0 or (has_entered_church and day0_stage == Day0Stage.BEDROOM)


# Cold-start weather and camera. The watchman closes the physical gate later.
func is_gate_open() -> bool:
	return day == 0 and not has_entered_church


## Вызывается в момент перехода в интерьер (титр «День 0»): начинается знакомство.
func mark_entered_church() -> void:
	if has_entered_church:
		return
	has_entered_church = true
	state_changed.emit()


func set_day0_stage(stage: Day0Stage) -> void:
	if day0_stage == stage:
		return
	day0_stage = stage
	state_changed.emit()


func day0_objective() -> String:
	if day == 0 and has_entered_church:
		match day0_stage:
			Day0Stage.NAVE:
				return Day0Data.ALTAR_GOAL
			Day0Stage.OUTSIDE:
				return "Выйдите из храма"
			Day0Stage.BACK_GATE:
				return "Проверьте ворота за храмом"
			Day0Stage.WATCHMAN:
				return "Вернитесь к главным воротам"
			Day0Stage.BEDROOM:
				return Day0Data.BEDROOM_GOAL
	return ""


## Keep both snow road choices distinct when loading the church.
func wake_after_snow_road(choice: SnowRoadChoice = SnowRoadChoice.FAMILY) -> void:
	stop_family_ending_music()
	snow_road_choice = choice
	day = 4
	phase = Phase.DAY
	skip_day_spawn = false
	last_ending = ""
	_load_tasks_for_day(day)
	state_changed.emit()


func begin_family_ending_music() -> void:
	if is_instance_valid(_family_ending_music):
		return
	var score := AudioStreamPlayer.new()
	score.name = "FamilyEndingMusic"
	score.stream = preload("res://assets/audio/story_a/ending_memory.ogg")
	score.volume_db = -28.0
	_family_ending_music = score
	add_child(score)
	score.play()
	score.create_tween().tween_property(score, "volume_db", -10.0, .62)
	var origin := get_tree().current_scene
	if is_instance_valid(origin) and origin.scene_file_path != ENDING_SCREEN:
		get_tree().scene_changed.connect(_guard_family_score.bind(score.get_instance_id()), CONNECT_ONE_SHOT)


func _guard_family_score(score_id: int) -> void:
	if not is_instance_valid(_family_ending_music) or _family_ending_music.get_instance_id() != score_id:
		return
	var arrival := get_tree().current_scene
	if not is_instance_valid(arrival) or arrival.scene_file_path != ENDING_SCREEN or last_ending != "family":
		stop_family_ending_music()


func stop_family_ending_music() -> void:
	if is_instance_valid(_family_ending_music):
		_family_ending_music.stop()
		_family_ending_music.queue_free()
	_family_ending_music = null


func trigger_ending(kind: String) -> Error:
	var remember := func():
		if kind != "family":
			stop_family_ending_music()
		last_ending = kind
	return await SceneHandoff.go(ENDING_SCREEN, SceneHandoff.NORMAL, remember)

func _ready() -> void:
	_load_tasks_for_day(day)

func _load_tasks_for_day(d: int) -> void:
	_partial_tasks.clear()
	current_tasks.clear()
	if DAY_TASKS.has(d):
		for task_id in DAY_TASKS[d].keys():
			if d == 3 and task_id == "fix_cross" and not day3_routine.get("cross_news", false):
				continue
			current_tasks[task_id] = false

# Each journal task owns an equal share of the daylight. Substeps never
# award a task or advance the story phase.
func report_task_progress(id: String, fraction: float) -> void:
	if phase != Phase.DAY or not current_tasks.has(id) or current_tasks[id]:
		return
	var value := clampf(fraction, 0., 1.)
	var prior:=float(_partial_tasks.get(id,0.))
	if (is_equal_approx(value,prior) if day==3 and id=="decorate_tree" else value<=prior):
		return
	_partial_tasks[id] = value
	daylight_progress_changed.emit()


func daylight_progress() -> float:
	if current_tasks.is_empty():
		return 0.
	var total := 0.
	for id in current_tasks:
		total += 1. if current_tasks[id] else float(_partial_tasks.get(id, 0.))
	# Day 1 sunsets are chore-count based, not tied to which task was
	# chosen. Equal partial work takes the same path in every permutation.
	if day == 1 and current_tasks.size() == DAY_TASKS[1].size():
		if total < 1.0:
			return lerpf(0.0, 0.20, total)
		if total < 2.0:
			return lerpf(0.20, 0.50, total - 1.0)
		return lerpf(0.50, 1.0, clampf(total - 2.0, 0.0, 1.0))
	return total / 4.0 if day == 3 else total / current_tasks.size()


func complete_task(task_id: String) -> void:
	if day == 3 and (phase != Phase.DAY or not day3_routine.get("white_read", false)):
		return
	if day == 2 and day2_story_active:
		if day2_stage < Day2Stage.BREAKFAST or (day2_stage == Day2Stage.BREAKFAST and task_id != "cook"):
			return
		if task_id == "cook" and day2_stage == Day2Stage.BREAKFAST:
			day2_stage = Day2Stage.DUTIES
	if day == 1 and (phase != Phase.DAY or not day1_routine.get("schedule_read", false)):
		return
	if current_tasks.has(task_id) and not current_tasks[task_id]:
		current_tasks[task_id] = true
		Cues.task(self)
		if task_id in ["fix_fence", "fix_organ", "fix_cross"]:
			completed_repairs[task_id] = true
		state_changed.emit()
		if all_tasks_done():
			tasks_all_done.emit()

func all_tasks_done() -> bool:
	if day == 3 and (not current_tasks.has("fix_cross") or not day3_routine.get("roof_answer", "")):
		return false
	if day == 1 and (current_tasks.size() != DAY_TASKS[1].size() or not day1_routine.get("schedule_read", false)):
		return false
	for done in current_tasks.values():
		if not done:
			return false
	return true

func record_confession(confession_id: String, verdict: String, temptation_delta: int = 0, faith_delta: int = 0) -> void:
	confession_results[confession_id] = verdict
	temptation += temptation_delta
	faith += faith_delta
	state_changed.emit()

## Mark the journal only after the actual queue-finished signal. This is not
## a daytime task and never advances the timer on its own.
func finish_day1_confession_queue() -> bool:
	if day != 1 or phase != Phase.EVENING:
		return false
	if day1_routine.get("confession_queue", false):
		return true
	for id: String in DAY1_CONFESSION_IDS:
		if not confession_results.has(id):
			return false
	if confession_results.get("day1_06_silent", "") != "vanished":
		return false
	day1_routine["confession_queue"] = true
	Cues.task(self)
	state_changed.emit()
	return true


## On Day 1 the church grounds already have a complete fence, not an
## invented repair in the player's history.
func yard_fence_is_intact() -> bool:
	return day >= 1 or completed_repairs.has("fix_fence")


func has_confession(confession_id: String) -> bool:
	return confession_results.has(confession_id)


func mark_confession_interrupted(confession_id: String) -> void:
	confession_interrupted[confession_id] = true


func roof_work_open() -> bool:
	return day == 3 and phase == Phase.DAY and day3_routine.get("cross_news", false)


func day3_waiting_for_praise() -> bool:
	return day == 3 and phase == Phase.NIGHT and day3_routine.get("route", "") == "gates" \
		and not day3_routine.get("praised", false) \
		and (day3_routine.get("both_gates", false) or day3_routine.get("praise_started", false))


func day3_requests() -> Array:
	var candle_label := "Погасить все свечи"
	var total := int(day3_routine.get("candle_total", 0))
	if total > 0:
		candle_label = "Погасить все свечи (%d/%d)" % [int(day3_routine.get("candle_out", 0)), total]
	return [
		[day3_routine.get("door_stably_open", false), "Оставить входные двери храма открытыми"],
		[day3_routine.get("all_dark", false), candle_label],
		[day3_routine.get("both_gates", false), "К ночи оставить главные ворота и калитку открытыми"],
	]

func start_day2_story() -> void:
	if day == 2 and not day2_story_active:
		day2_story_active = true
		state_changed.emit()


func set_day2_stage(stage: Day2Stage) -> void:
	if day != 2 or not day2_story_active or day2_stage == stage:
		return
	day2_stage = stage
	state_changed.emit()


func day2_waiting_for_breakfast() -> bool:
	return day == 2 and day2_story_active and day2_stage < Day2Stage.DUTIES


func day2_cemetery_pending() -> bool:
	return day == 2 and day2_story_active and day2_stage != Day2Stage.COMPLETE


func set_churchyard_latched(closed: bool) -> void:
	if churchyard_latched != closed:
		churchyard_latched = closed
		state_changed.emit()


func set_day2_bath(stage: Day2Bath) -> void:
	if day == 2 and day2_story_active and day2_bath != stage:
		day2_bath = stage
		state_changed.emit()


func day2_evening_goal() -> String:
	if day != 2 or not day2_story_active or phase != Phase.NIGHT:
		return ""
	match day2_stage:
		Day2Stage.YARD_SAFE: return "Закрыть калитку"
		Day2Stage.LATCHED: return "Укрыться в храме"
		Day2Stage.COMPLETE:
			match day2_bath:
				Day2Bath.NONE: return "Осмотреть руки на свету"
				Day2Bath.DIRTY_HANDS: return "Открыть кран на кухне"
				Day2Bath.DRY_TAP: return "Добраться до бани за храмом"
				Day2Bath.INSIDE: return "Запереть дверь в баню"
				Day2Bath.LOCKED: return "Помыть руки"
				Day2Bath.CLEAN_HANDS: return "Снять одежду"
				Day2Bath.UNDRESSED: return "Сесть на скамейку"
				Day2Bath.SEATED, Day2Bath.FIRST_LADLE: return "Подлить кипятка"
				Day2Bath.SECOND_LADLE: return "Принять душ"
				Day2Bath.SHOWER, Day2Bath.VISION, Day2Bath.CHOICE: return "Посмотреть в окно"
				Day2Bath.ANSWERED: return "Одеться"
				Day2Bath.DRESSED: return "Отпереть дверь и выйти"
				Day2Bath.LEFT: return "Вернуться в комнату и лечь спать"
	return ""


func needs_wash() -> bool:
	return day == 2 and phase == Phase.NIGHT and not washed_night_two and not day2_cemetery_pending() and (not day2_story_active or day2_bath >= Day2Bath.DRY_TAP)


func record_bath_answer(accepted: bool) -> bool:
	if not needs_wash() or bath_answer != BathAnswer.UNSET or (day2_story_active and day2_bath != Day2Bath.CHOICE):
		return false
	bath_answer = BathAnswer.ACCEPT if accepted else BathAnswer.REFUSE
	apply_deltas(int(accepted), int(not accepted))
	return true


func leave_day2_bath() -> bool:
	if not needs_wash() or day2_bath != Day2Bath.DRESSED or bath_answer == BathAnswer.UNSET:
		return false
	washed_night_two = true
	set_day2_bath(Day2Bath.LEFT)
	return true


func finish_wash(accepted: bool) -> bool:
	# The old stand-alone debug shower has no return journey; the campaign never skips dressing.
	if day2_story_active or not record_bath_answer(accepted):
		return false
	washed_night_two = true
	state_changed.emit()
	return true


func apply_deltas(temptation_delta: int, faith_delta: int) -> void:
	if temptation_delta == 0 and faith_delta == 0:
		return
	temptation += temptation_delta
	faith += faith_delta
	state_changed.emit()


## Сменить фазу без побочных эффектов (используется DayFlow и отладкой).
func set_phase(new_phase: Phase) -> void:
	if phase == new_phase:
		return
	phase = new_phase
	state_changed.emit()


func notify_confessions_finished() -> void:
	confessions_finished.emit()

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
	if DAY_TASKS.has(day) and (day != 1 or day1_routine.get("schedule_read", false)) and (day != 3 or day3_routine.get("white_read", false)):
		for task_id in DAY_TASKS[day].keys():
			if day == 3 and not current_tasks.has(task_id): continue
			var done: bool = current_tasks.get(task_id, false)
			var mark := "[x]" if done else "[ ]"
			lines.append("%s %s" % [mark, DAY_TASKS[day][task_id]])
	if day == 1 and day1_routine.get("schedule_read", false):
		lines.append("%s %s" % ["[x]" if day1_routine.get("confession_queue", false) else "[ ]", DAY1_CONFESSION_TASK])
	if day == 2 and day2_story_active:
		lines.append("%s Провести молебен" % ("[x]" if day2_stage >= Day2Stage.PILGRIMAGE else "[ ]"))
		lines.append("%s Отслужить литию у Самуила Игнатовича Надеждина" % ("[x]" if day2_stage >= Day2Stage.SEARCH else "[ ]"))
	if day == 3 and day3_routine.get("red_read",false):
		lines.append("Красная записка")
		for pair in day3_requests(): lines.append(("[x] " if pair[0] else "[ ] ") + str(pair[1]))
	if roof_work_open() and current_tasks.get("fix_cross", false):
		lines.append("[ ] Спуститься и вернуться в храм")
	return "\n".join(lines)
