extends CSGBox3D

## Кровать в спальне на первом этаже жилого крыла.
## Спать можно только в фазе NIGHT: фазу двигает DayFlow по событиям,
## поэтому «проспать день» или уйти в сон вечером нельзя.
## День 0: сон доступен только после встречи со сторожем.

const DREAM_SCENES: Dictionary = {
	0: "res://scenes/dreams/dream_1.tscn",
	1: "res://scenes/dreams/dream_2.tscn",
	2: "res://scenes/dreams/dream_3.tscn",
}

const SLEEP_PROMPTS: Dictionary = {
	0: Day0Data.PROMPT_SLEEP,
	1: "[E] Лечь спать (Сон 2)",
	2: "[E] Лечь спать (Сон 3)",
}

const PROMPT_DAY_EARLY := "Рано. Сначала дела"
const PROMPT_EVENING_WAITING := "Кто-то ждёт у алтаря"
const PROMPT_NO_DREAM := "Сейчас нельзя спать"


func _day0_ready() -> bool:
	return GameState.day0_stage == GameState.Day0Stage.BEDROOM


func can_sleep() -> bool:
	return _sleep_blocker().is_empty()


func _sleep_blocker() -> String:
	if GameState.day == 0 and (not _day0_ready() or GameState.phase != GameState.Phase.NIGHT):
		return Day0Data.PROMPT_BED_EARLY
	if GameState.phase == GameState.Phase.DAY:
		return PROMPT_DAY_EARLY
	if GameState.phase == GameState.Phase.EVENING:
		return PROMPT_EVENING_WAITING
	if not DREAM_SCENES.has(GameState.day):
		return PROMPT_NO_DREAM
	if GameState.day2_cemetery_pending():
		return "Сначала нужно вернуться с кладбища"
	if GameState.needs_wash():
		return "Сначала отмыться в бане за храмом"
	if GameState.day == 1:
		var desk := get_node_or_null("%Аналой")
		if desk and desk.work_light_pending:
			return "Нужно погасить свет у аналоя"
		var entrance := get_node_or_null("%Здание/Structure/Doors/MainDoor")
		if entrance and entrance.is_open:
			return "Нужно закрыть входную дверь"
	return ""


func get_prompt() -> String:
	var reason := _sleep_blocker()
	return SLEEP_PROMPTS[GameState.day] if reason.is_empty() else reason


func interact() -> void:
	if not can_sleep():
		var player := get_tree().get_first_node_in_group("player")
		if player and player.has_method("show_temp_hint"):
			player.show_temp_hint(get_prompt(), 2.2, false, "")
		return
	var dream_scene: String = DREAM_SCENES[GameState.day]
	var mark_bed := func():
		if GameState.day == 0:
			GameState.complete_task("bedroom")
	await SceneHandoff.go(dream_scene, SceneHandoff.NORMAL, mark_bed)
