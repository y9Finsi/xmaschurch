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
	var all_topics := route == "answer-turn" and "early" not in args and "qa-video" not in args
	var story_case := "none"
	for arg in args:
		if arg.begins_with("story-"):
			story_case = arg.trim_prefix("story-")
	if story_case == "none" and all_topics and "story-none" not in args:
		story_case = "both"
	elif story_case == "none" and route == "answer-ignore-look" and "story-none" not in args:
		story_case = "day"
	if story_case in ["day","both"]:
		GameState.day1_routine["woman_forest_seen" if story_case == "day" else "woman_kitchen_seen"] = true
	if story_case in ["night","both"]:
		GameState.day1_routine["woman_bedroom_distant_seen" if story_case == "night" else "woman_bedroom_seen"] = true
	if story_case == "none":
		GameState.day1_routine["night_window_seen"] = true
		GameState.day1_routine["night_curtains_closed"] = true
	if all_topics:
		GameState.day1_routine["dream1_ring_started_msec"] = Time.get_ticks_msec()-800
	var driver := Driver.new()
	add_child(driver)
	driver.test_portals = all_topics
	driver.test_intro_hold = all_topics
	driver.capture = "qa-video" in args
	driver.story_case = story_case
	for arg in args:
		if arg.begins_with("seat-"):
			driver.seat_angle = arg.trim_prefix("seat-")
	var entered := false
	if "bed-entry" in args:
		entered = await _enter_through_bed(driver)
	else:
		tree.change_scene_to_file("res://scenes/dreams/dream_2.tscn")
		await tree.scene_changed
		entered = true
	var ok := entered and await driver.play(tree.current_scene,route,all_topics)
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


func _enter_through_bed(driver: Node) -> bool:
	var tree := get_tree()
	GameState.skip_day_spawn = true
	GameState.day0_stage = GameState.Day0Stage.BEDROOM
	GameState.has_entered_church = true
	tree.change_scene_to_file("res://main.tscn")
	await tree.scene_changed
	var world := tree.current_scene
	var bed := world.get_node("Жилое крыло/Спальня/Кровать") as CSGBox3D
	var actor := world.get_node("Игрок") as CharacterBody3D
	if bed.can_sleep():
		push_error("DREAM2_FAIL bed was unlocked without night prerequisites")
		return false
	for key in ["night_door_checked","night_window_seen","night_curtains_closed"]:
		GameState.day1_routine[key] = true
	world.get_node("События двора")._sync_night_objective()
	actor.global_position = bed.global_position+Vector3(-1.38,-.20,.07)
	actor.reset_physics_interpolation()
	driver._angle_aim(actor,bed.global_position+Vector3.UP*.12)
	# The fixture starts at the bed, but the real PhantomCamera may still
	# be interpolating from the map spawn. Don't film or use E until it settles.
	var eye := actor.get("head") as Node3D
	if not await driver._until(func():
		var camera := tree.root.get_camera_3d()
		return camera != null and camera.global_position.distance_to(eye.global_position) < .06 \
			and camera.global_basis.z.dot(eye.global_basis.z) > .995
	,4.):
		push_error("DREAM2_FAIL bed probe camera did not settle on the bedroom")
		return false
	var ray := actor.get("raycast") as RayCast3D
	var prompt: Label = actor.get("prompt_label")
	if not await driver._until(func(): return ray.get_collider() == bed and prompt.visible,2.):
		push_error("DREAM2_FAIL bed raycast did not show its available prompt")
		return false
	driver._mark("bed_input")
	Input.action_press("interact")
	await tree.physics_frame
	await tree.process_frame
	Input.action_release("interact")
	if not await driver._until(func(): return GameState.day1_routine.has(Driver.Flow.STARTED_KEY),4.0):
		push_error("DREAM2_FAIL real bed did not start the opening ring")
		return false
	driver._mark("bedroom_ring")
	if not await driver._until(func(): return tree.current_scene != null and tree.current_scene.scene_file_path == "res://scenes/dreams/dream_2.tscn",5.0):
		push_error("DREAM2_FAIL real bed did not hand off to the room")
		return false
	var room := tree.current_scene
	if room._ring_started_msec <= 0:
		push_error("DREAM2_FAIL bed ring timestamp did not reach the room")
		return false
	print("DREAM2_BED_ENTRY PASS")
	return true
