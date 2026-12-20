extends "res://tools/smoke_sleep.gd"
## Exercise the real Dream 2/3 actors and Day 3 dialogue without replaying chores.
const MAIN := "res://main.tscn"


func _ready() -> void:
	get_tree().create_timer(60.0).timeout.connect(func(): get_tree().quit(1))
	_run_dialogue_routes.call_deferred()


func _run_dialogue_routes() -> void:
	var tree := get_tree()
	tree.current_scene = null
	for from_day in [1, 2]:
		GameState.reset_game()
		GameState.day = from_day
		GameState.phase = GameState.Phase.NIGHT
		assert(tree.change_scene_to_file("res://scenes/dreams/dream_%d.tscn" % (from_day + 1)) == OK)
		await tree.scene_changed
		var dream := tree.current_scene
		assert(is_instance_valid(dream._player))
		if from_day == 1:
			dream.get_node("AngelInteract").interact()
			assert(await _read_manual_caption(dream._player, "Время здесь", 4.4))
			assert(await _read_manual_caption(dream._player, "Но завтра"))
		else:
			var controller := dream.get_node("CutsceneController")
			assert(await _read_manual_caption(dream._player, "Последний день", 4.4))
			assert(await _read_manual_caption(dream._player, "Она врёт"))
			assert(is_instance_valid(controller._choice_ui))
			controller._choose(dream, false)
			assert(GameState.faith == 1)
			assert(await _read_manual_caption(dream._player, "Нет. Я дойду"))
		await tree.scene_changed
		assert(tree.current_scene.scene_file_path == MAIN and GameState.day == from_day + 1)
		await SceneHandoff.destination_revealed
		print("MANUAL_ROUTE dream=", from_day + 1)
		tree.unload_current_scene()
		await tree.process_frame
	GameState.reset_game()
	GameState.day = 3
	GameState.phase = GameState.Phase.NIGHT
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	assert(tree.change_scene_to_file(MAIN) == OK)
	await tree.scene_changed
	var world := tree.current_scene
	var actor := world.get_node("Игрок")
	var demon := world.get_node("Дни/День 3/Ночь/Финал/DemonFinalInteract")
	demon.set_available(true)
	demon.interact(actor)
	assert(await _read_manual_caption(actor, "Ты правда думаешь", 4.4))
	assert(await _read_manual_caption(actor, "Она ждала"))
	assert(await _read_manual_caption(actor, "Здесь тебя"))
	# The last caption hands control back on a deferred frame. Wait for
	# the real menu instead of racing a headless frame or bypassing it.
	var menu_deadline := tree.create_timer(1.0, false)
	while not is_instance_valid(demon._choice_ui) and menu_deadline.time_left > 0.0:
		await tree.process_frame
	assert(is_instance_valid(demon._choice_ui))
	demon._finish(false, actor)
	assert(await _read_manual_caption(actor, "Дальше ты сам"))
	await tree.scene_changed
	assert(GameState.last_ending == "angel")
	print("MANUAL_DIALOGUE_RESULT fails=0 routes=3")
	tree.quit()
