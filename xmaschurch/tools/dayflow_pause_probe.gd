extends Node
var misses := 0
var checked := 0
var world: Node
var expect_old := "baseline" in OS.get_cmdline_user_args()
func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("run")
func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
func check(ok: bool, name: String) -> void:
	checked += 1
	if not ok:
		misses += 1
	print("DAYFLOW_QA ", "PASS " if ok else "FAIL ",name)
func spawn(day: int) -> void:
	if is_instance_valid(world):
		world.queue_free()
		await frames(3)
	GameState.reset_game()
	GameState.day = day
	GameState.phase = GameState.Phase.DAY
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState._load_tasks_for_day(day)
	world = load("res://main.tscn").instantiate()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	await frames(3)
func pause_pressed() -> void:
	var key := InputEventAction.new()
	key.action = "pause"
	key.pressed = true
	Input.parse_input_event(key)
	await frames(1)
	var release := InputEventAction.new()
	release.action = "pause"
	release.pressed = false
	Input.parse_input_event(release)
	await frames(1)
func run() -> void:
	await spawn(1)
	var menu := world.get_node("Системы/Пауза")
	GameState.day1_routine["schedule_read"] = true
	for id in GameState.current_tasks.keys():
		GameState.complete_task(id)
	check(GameState.phase == GameState.Phase.DAY,"queued evening starts from DAY")
	await pause_pressed()
	check(get_tree().paused and menu.visible,"actual Escape pauses immediately after task completion")
	await get_tree().create_timer(1.70, true).timeout
	check(GameState.phase == (GameState.Phase.EVENING if expect_old else GameState.Phase.DAY),"day-to-evening state during pause: %s" % GameState.phase)
	await pause_pressed()
	check(not get_tree().paused and not menu.visible,"actual Escape closes menu")
	await get_tree().create_timer(1.70, true).timeout
	check(GameState.phase == GameState.Phase.EVENING,"evening enters after resume")
	await spawn(2)
	menu = world.get_node("Системы/Пауза")
	# Day 2 has no authored confession queue to drive a shorter evening delay.
	GameState.set_phase(GameState.Phase.EVENING)
	await pause_pressed()
	check(get_tree().paused and menu.visible,"actual Escape pauses in Day 2 twilight")
	await get_tree().create_timer(.75, true).timeout
	check(GameState.phase == (GameState.Phase.NIGHT if expect_old else GameState.Phase.EVENING),"evening-to-night state during pause: %s" % GameState.phase)
	await pause_pressed()
	await get_tree().create_timer(.75, true).timeout
	check(GameState.phase == GameState.Phase.NIGHT,"night enters after resume")
	print("DAYFLOW_PAUSE_RESULT checks=",checked," fails=",misses," baseline=",expect_old)
	get_tree().quit(1 if misses else 0)
