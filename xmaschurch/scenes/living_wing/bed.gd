extends CSGBox3D

## Кровать в спальне на первом этаже жилого крыла.
## Спать можно только в фазе NIGHT: фазу двигает DayFlow по событиям,
## поэтому «проспать день» или уйти в сон вечером нельзя.
## День 0: сон доступен только после встречи со сторожем.

const DREAM_SCENES: Dictionary = {
	0: "res://scenes/dreams/dream_0.tscn",
	1: "res://scenes/dreams/dream_1.tscn",
	2: "res://scenes/dreams/marusia_festive_dream/festive_dream.tscn",
	3: "res://scenes/dreams/dream_3.tscn",
}

const SLEEP_PROMPTS: Dictionary = {
	0: "[E] Лечь спать (Сон 0)",
	1: "[E] Лечь спать (Сон 1)",
	2: "[E] Лечь спать (Сон 2)",
	3: "[E] Лечь спать (Сон 3)",
}

const PROMPT_DAY_EARLY := "Рано. Сначала дела"
const PROMPT_EVENING_WAITING := "Кто-то ждёт у алтаря"
const PROMPT_NO_DREAM := "Сейчас нельзя спать"
const FIRST_PHONE_RING := "res://assets/audio/dream_2/rotary_ring.wav"
const BED_CLOTH := preload("res://assets/audio/foley_b/cloth_layers.ogg")
const NIGHT_BREATH := preload("res://assets/audio/story_a/intro_breath.ogg")
var _settling := false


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
	if GameState.day3_waiting_for_praise():
		return "Сначала вернуться в храм к ёлке"
	if not DREAM_SCENES.has(GameState.day):
		return PROMPT_NO_DREAM
	if GameState.day == 2 and GameState.day2_story_active and GameState.phase == GameState.Phase.NIGHT and not GameState.washed_night_two:
		var next := GameState.day2_evening_goal()
		if not next.is_empty(): return next
	if GameState.day2_cemetery_pending():
		return "Сначала нужно вернуться с кладбища"
	if GameState.needs_wash():
		return "Сначала отмыться в бане за храмом"
	if GameState.day == 1:
		if _settling:
			return "Ложусь спать"
		var night := get_tree().get_first_node_in_group("day1_night_beats")
		if is_instance_valid(night) and night.has_method("get_day1_sleep_blocker"):
			return night.get_day1_sleep_blocker()
		if not bool(GameState.day1_routine.get("night_door_checked", false)):
			return "Сначала проверить входную дверь"
		if not bool(GameState.day1_routine.get("night_window_seen", false)):
			return "Сначала проверить окно"
		if not bool(GameState.day1_routine.get("night_curtains_closed", false)):
			return "Сначала задёрнуть шторы"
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
	if GameState.day == 1:
		await _fall_asleep(dream_scene)
		return
	var mark_bed := func():
		if GameState.day == 0:
			GameState.complete_task("bedroom")
	await SceneHandoff.go(dream_scene, SceneHandoff.NORMAL, mark_bed)


func _fall_asleep(path: String) -> void:
	if _settling or SceneHandoff.busy:
		return
	var player := get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player):
		return
	_settling = true
	# Hide resource loading under the existing cloth, breath and phone cues.
	SceneHandoff.prepare(path)
	var old_fade: bool = player.is_fading
	player.is_fading = true
	var cover := player.get("fade_rect") as ColorRect
	if cover:
		cover.show()
		var fade := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		fade.tween_property(cover, "color:a", 1.0, 1.25)
	_play_bedroom(BED_CLOTH, -16.0, Vector3(0.0, 0.45, 0.0))
	await get_tree().create_timer(1.32, false).timeout
	_play_bedroom(NIGHT_BREATH, -22.0, Vector3(0.0, 0.55, 0.0))
	await get_tree().create_timer(1.15, false).timeout
	if ResourceLoader.exists(FIRST_PHONE_RING):
		GameState.day1_routine["dream1_ring_started_msec"] = Time.get_ticks_msec()
		_play_bedroom(load(FIRST_PHONE_RING) as AudioStream, -13.0, Vector3(0.8, 0.5, -1.2))
		await get_tree().create_timer(.67, false).timeout
	var result := await SceneHandoff.go(path, SceneHandoff.NORMAL, Callable(), cover != null)
	if result != OK and is_inside_tree() and is_instance_valid(player):
		player.is_fading = old_fade
		if cover:
			cover.color.a = 0.0
		GameState.day1_routine.erase("dream1_ring_started_msec")
		_settling = false


func _play_bedroom(stream: AudioStream, level: float, offset: Vector3) -> void:
	if stream == null:
		return
	var sound := AudioStreamPlayer3D.new()
	sound.stream = stream
	sound.volume_db = level
	sound.max_distance = 17.0
	add_child(sound)
	sound.global_position = global_position + offset
	sound.finished.connect(sound.queue_free)
	sound.play()
