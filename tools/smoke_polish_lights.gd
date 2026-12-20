extends Node

const PhaseLight := preload("res://scripts/phase_light.gd")
const Lighting := preload("res://scripts/day_night_lighting.gd")
var failures := 0


func _ready() -> void:
	await _transition_regression()
	await _world_regression()
	print("POLISH_LIGHTS_RESULT fails=", failures)
	get_tree().quit(1 if failures else 0)


func _transition_regression() -> void:
	var light := OmniLight3D.new()
	add_child(light)
	light.light_energy = 1.0
	var off := create_tween().set_parallel()
	PhaseLight.retarget(light, 0.0, off, .28)
	# Drive the exact midway sample instead of assuming a loaded runner
	# will receive a frame before both timers expire.
	off.pause()
	off.custom_step(.08)
	_check(light.visible and light.light_energy > 0.0 and light.light_energy < 1.0, "falling shadow light stays visible during fade")
	off.kill()
	var on := create_tween().set_parallel()
	PhaseLight.retarget(light, 1.2, on, .25)
	await on.finished
	await get_tree().process_frame
	_check(light.visible and is_equal_approx(light.light_energy, 1.2), "stale fade-out cannot hide relit lamp")
	var final_off := create_tween().set_parallel()
	PhaseLight.retarget(light, 0.0, final_off, .2)
	await final_off.finished
	await get_tree().process_frame
	_check(not light.visible and is_zero_approx(light.light_energy), "finished lamp is removed from render")
	var relight := create_tween().set_parallel()
	PhaseLight.retarget(light, .7, relight, .18)
	_check(light.visible and is_zero_approx(light.light_energy), "relight starts visibly at zero")
	await relight.finished
	_check(light.visible and is_equal_approx(light.light_energy, .7), "relight restores target intensity")
	light.queue_free()


func _world_regression() -> void:
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	var world := (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	var church_lights := world.get_node("%Здание/Lighting")
	var day := church_lights.get_node("ApseDayLight") as OmniLight3D
	var blood := church_lights.get_node("ApseBloodLight") as OmniLight3D
	var window := world.get_node("Окружение/Небо и туман")
	var altar := world.get_node("%Свет свечей") as OmniLight3D
	var lamp := world.get_node("%Общий свет и звук/BedroomLamp") as OmniLight3D
	_check(day.visible and not blood.visible and not altar.visible and not lamp.visible, "day lights and bedroom/working pools")
	window.transition_seconds = .25
	GameState._load_tasks_for_day(2)
	var sky := window.environment as Environment
	# Palette can evolve without rewriting a behavioral regression. Use the
	# authored start/end values and independently assert the day's fraction.
	var day_ambient: float = Lighting.PROFILES[GameState.Phase.DAY].ambient
	var evening_ambient: float = Lighting.PROFILES[GameState.Phase.EVENING].ambient
	var part_ambient := lerpf(day_ambient, evening_ambient, 1.0 / 6.0)
	GameState.report_task_progress("clean_yard", .5)
	# Sample the actual phase tween at halfway, even when the headless
	# runner stalls a frame. A wall-clock timer can jump straight to the end.
	var partial: Tween = window._fade
	if partial != null and partial.is_running():
		partial.pause()
		partial.custom_step(.125)
		_check(sky.ambient_light_energy < day_ambient and sky.ambient_light_energy > part_ambient, "partial chore fades over time")
		partial.custom_step(.13)
	else:
		_check(false, "partial chore fades over time")
	_check(is_equal_approx(sky.ambient_light_energy, part_ambient), "half a chore gives 1/6 of dusk")
	GameState.complete_task("clean_yard")
	GameState.complete_task("cook")
	await get_tree().create_timer(.35).timeout
	_check(is_equal_approx(sky.ambient_light_energy, lerpf(day_ambient, evening_ambient, 2.0 / 3.0)) and GameState.phase == GameState.Phase.DAY, "two tasks give 2/3 of dusk without starting evening")
	GameState.phase = GameState.Phase.NIGHT
	GameState.state_changed.emit()
	await get_tree().create_timer(.45).timeout
	_check(not day.visible and blood.visible and is_equal_approx(blood.light_energy, 1.45) and lamp.visible, "night preserves blood windows and bedroom lamp")
	GameState.day = 3
	GameState.state_changed.emit()
	await get_tree().create_timer(.45).timeout
	_check(not day.visible and not blood.visible, "finale suppresses ordinary window lights")
	world.queue_free()
	await get_tree().process_frame


func _check(ok: bool, detail: String) -> void:
	print("POLISH_LIGHTS ", "OK " if ok else "FAIL ", detail)
	if not ok:
		failures += 1
