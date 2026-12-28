extends "res://tools/smoke_sleep.gd"

const ArchivedNight3 := preload("res://tools/archived_night3_fixture.gd")
## Exercise the live red-room dialogue and the explicitly archived altar dialogue.
const MAIN := "res://main.tscn"
const RED_ROOM := "res://scenes/dreams/dream_2.tscn"
const SNOW := "res://scenes/dreams/dream_3.tscn"


func _ready() -> void:
	get_tree().create_timer(95.0).timeout.connect(func(): get_tree().quit(1))
	_run_dialogue_routes.call_deferred()


func _run_dialogue_routes() -> void:
	var tree := get_tree()
	tree.current_scene = null
	var direct_choices: Array[bool] = [false, true]
	if "archive-only" in OS.get_cmdline_user_args():
		direct_choices.clear()
	for accept: bool in direct_choices:
		GameState.reset_game()
		GameState.day = 2
		GameState.phase = GameState.Phase.NIGHT
		# Open the real direct-choice room, not SnowRoad or a fabricated
		# controller state. This intentionally doesn't replay the festive path.
		assert(tree.change_scene_to_file(RED_ROOM) == OK)
		await tree.scene_changed
		var dream := tree.current_scene
		assert(is_instance_valid(dream._player))
		var controller := dream.get_node(^"CutsceneController")
		assert(await _read_manual_caption(dream._player, "Последний день", 4.4))
		assert(await _read_manual_caption(dream._player, "Она врёт"))
		var choice_deadline := tree.create_timer(4.0, false)
		var response: Button
		while choice_deadline.time_left > 0.0:
			await tree.process_frame
			if is_instance_valid(controller._choice_ui):
				response = controller._choice_ui.find_child("Response01" if accept else "Response00", true, false) as Button
				if is_instance_valid(response) and response.visible and not response.disabled:
					break
		assert(is_instance_valid(response) and not response.disabled)
		response.pressed.emit()
		assert(await _read_manual_caption(dream._player, "холод будто отступает" if accept else "Нет. Я дойду"))
		if tree.current_scene == dream or tree.current_scene == null:
			await tree.scene_changed
		assert(tree.current_scene.scene_file_path == MAIN and GameState.day == 3)
		assert(GameState.temptation == int(accept) and GameState.faith == int(not accept))
		assert(GameState.red_room_answer == (GameState.RedRoomAnswer.TRUST_DEMON if accept else GameState.RedRoomAnswer.TRUST_ANGEL))
		if SceneHandoff.busy:
			await SceneHandoff.destination_revealed
		print("MANUAL_ROUTE direct_red_room accept=", accept, " day=", GameState.day, " scores=", [GameState.temptation, GameState.faith])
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
	var fixture := ArchivedNight3.mount(world)
	await tree.process_frame
	var demon := fixture.get_node("DemonFinalInteract")
	demon.set_available(true)
	demon.interact(actor)
	assert(await _read_manual_caption(actor, "Ты правда думаешь", 4.4))
	assert(await _read_manual_caption(actor, "Она ждала"))
	assert(await _read_manual_caption(actor, "Здесь тебя"))
	# The archived altar actor itself now hands off to SnowRoad. The removed
	# _show_final_choice/_finish callbacks are not part of this fixture.
	if tree.current_scene == world or tree.current_scene == null:
		await tree.scene_changed
	assert(tree.current_scene.scene_file_path == SNOW and GameState.day == 3)
	assert(GameState.last_ending.is_empty() and GameState.snow_road_choice == GameState.SnowRoadChoice.UNSET)
	assert(GameState.faith == 0 and GameState.temptation == 0)
	if SceneHandoff.busy:
		await SceneHandoff.destination_revealed
	print("MANUAL_DIALOGUE_RESULT fails=0 live_routes=", direct_choices.size(), " archived_routes=1")
	tree.quit()
