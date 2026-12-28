extends SceneTree
## Isolated publication regression for Day 3 job completion. Run with
## --headless, an isolated HOME and GODOT_MCP_RUNTIME=0.

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	if DisplayServer.get_name() != "headless":
		push_error("TASK_NOTIFICATIONS: the fixture requires headless mode")
		quit(2)
		return
	var state := root.get_node("GameState")
	state.day = 3
	state.phase = 0
	state._load_tasks_for_day(3)
	state.day3_routine.white_read = true
	var director: Node = load("res://scenes/events/day_03/day3_story.gd").new()
	director.data = state.day3_routine
	director._boot = true
	var notifications: Array[Dictionary] = []
	var read_state := func():
		notifications.append({"last_job": state.day3_routine.get("last_job", ""),
			"marked": bool(state.current_tasks.get("clean_yard", false)),
			"light": state.daylight_progress()})
	state.state_changed.connect(read_state)
	director.finish_job("clean_yard")
	director.finish_job("clean_yard")
	director.finish_job("bogus")
	var pass_test: bool = notifications.size() == 1 and notifications[0].last_job == "clean_yard" and notifications[0].marked and is_equal_approx(notifications[0].light,.25) and state.day3_routine.last_job == "clean_yard"
	print("TASK_NOTIFICATIONS_RESULT ", pass_test, " ", notifications)
	state.state_changed.disconnect(read_state)
	director.free()
	quit(int(not pass_test))
