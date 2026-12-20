extends Node
const Driver := preload("res://tools/dream2_phone_probe.gd")

func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.current_scene = null
	var args := OS.get_cmdline_user_args()
	var route := "answer-turn" if args.is_empty() else args[0]
	GameState.reset_game()
	GameState.day = 1
	GameState.set_phase(GameState.Phase.NIGHT)
	var all_topics := route == "answer-turn"
	if all_topics:
		GameState.day1_routine["woman_yard_seen"] = true
		GameState.day1_routine["woman_kitchen_seen"] = true
		GameState.day1_routine["woman_bedroom_seen"] = true
		GameState.day1_routine["dream1_ring_started_msec"] = Time.get_ticks_msec()-800
	elif route == "answer-ignore-look":
		GameState.day1_routine["woman_kitchen_seen"] = true
	var driver := Driver.new()
	add_child(driver)
	driver.test_portals = all_topics
	driver.test_intro_hold = all_topics
	tree.change_scene_to_file("res://scenes/dreams/dream_2.tscn")
	await tree.scene_changed
	var ok := await driver.play(tree.current_scene,route,all_topics)
	if ok and "repeat" in args:
		GameState.day = 1
		GameState.set_phase(GameState.Phase.NIGHT)
		driver.test_reentry = true
		driver.test_portals = false
		driver.test_intro_hold = false
		driver.test_pause = false
		tree.change_scene_to_file("res://scenes/dreams/dream_2.tscn")
		await tree.scene_changed
		ok = await driver.play(tree.current_scene,"ignore",false)
	if ok and "repeat" in args:
		GameState.reset_game()
		ok = not GameState.day1_routine.has(Driver.Flow.RESULT_KEY) and GameState.temptation == 0 and GameState.faith == 0
		if ok:
			print("DREAM2_RESET PASS")
	if not tree.paused and tree.current_scene != null:
		tree.unload_current_scene()
		await tree.process_frame
		await tree.process_frame
	print("DREAM2_RESULT ",route," ", "PASS" if ok else "FAIL")
	tree.quit(0 if ok else 1)
