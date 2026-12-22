extends "res://tools/smoke_sleep.gd"
## Campaign handoff smoke. Seeds the end of Night 2 and positions the player
## at the tree reveal and threshold. It does not claim to test the full jumps.
const START := "res://scenes/ui/startup.tscn"
const CHURCH := "res://main.tscn"
const FESTIVE := "res://scenes/dreams/marusia_festive_dream/festive_dream.tscn"
const RED_ROOM := "res://scenes/dreams/dream_3.tscn"
var _step := "startup"

func _ready() -> void:
	get_tree().create_timer(110.0).timeout.connect(func():
		push_error("Festive integration timeout: " + _step)
		get_tree().quit(1)
	)
	call_deferred("_exercise_game")

func _require(test: bool, message: String) -> bool:
	if not test:
		push_error(message)
		get_tree().quit(1)
	return test

func _exercise_game() -> void:
	var tree := get_tree()
	tree.current_scene = null
	if not _require(OS.get_user_data_dir().replace("\\", "/").ends_with("/xmaschurch-festive-integration"), "Expected the isolated user profile"):
		return
	GameState.reset_game()
	tree.change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await tree.scene_changed
	if not _require(tree.current_scene.scene_file_path == START, "The project did not select its normal startup scene"):
		return
	DebugMenu._start_project()
	await tree.scene_changed
	if not _require(tree.current_scene.scene_file_path == CHURCH, "Normal startup did not enter the church"):
		return
	var bed: Node = tree.current_scene.get_node("Жилое крыло/Спальня/Кровать")
	_step = "night fixture and bed gate"
	GameState.day = 2
	GameState.set_phase(GameState.Phase.NIGHT)
	GameState.day2_story_active = true
	GameState.set_churchyard_latched(true)
	GameState.set_day2_stage(GameState.Day2Stage.COMPLETE)
	if not _require(not bed.can_sleep(), "Bed bypassed Night 2's washing gate"):
		return
	GameState.set_day2_bath(GameState.Day2Bath.CHOICE)
	if not _require(GameState.record_bath_answer(false), "Cannot seed bath choice"):
		return
	GameState.set_day2_bath(GameState.Day2Bath.DRESSED)
	if not _require(GameState.leave_day2_bath() and bed.can_sleep(), "Night 2 bed blocked after the required events"):
		return
	var faith := GameState.faith
	var temptation := GameState.temptation
	_step = "church -> festive"
	bed.interact()
	if not _require(await SceneHandoff.destination_revealed == FESTIVE, "The real bed did not lead to the new level"):
		return
	var level = tree.current_scene
	if not _require(level.scene_file_path == FESTIVE and level.player.scene_file_path == "res://scenes/characters/player.tscn", "Normal player scene not reused"):
		return
	if not _require(GameState.day == 2 and GameState.phase == GameState.Phase.NIGHT, "Bed incorrectly advanced the state"):
		return
	print("FESTIVE_BOOT_AND_BED PASS")
	_step = "tree reveal and door threshold"
	await tree.process_frame
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ENTER
	get_viewport().push_input(key, true)
	await tree.process_frame
	if not _require(not level.opening and level.player.can_move, "Opening did not release normal player controls"):
		return
	level.player.global_position = level.route[8] + Vector3.UP * 0.1
	level.player.velocity = Vector3.ZERO
	var wait_tree := tree.create_timer(5.0)
	while not level.tree_solid and wait_tree.time_left > 0.0:
		await tree.physics_frame
	if not _require(level.tree_solid and level.tree_solids.size() > 0, "Tree landings did not activate after the reveal"):
		return
	var door: Node3D = level.threshold
	level.player.global_position = door.to_global(Vector3(0, 0.1, 0.7))
	level.player.velocity = Vector3.ZERO
	for frame in 3:
		await tree.physics_frame
	level.player.global_position = door.to_global(Vector3(0, 0.1, 0.05))
	level.player.velocity = Vector3.ZERO
	if not _require(await SceneHandoff.destination_revealed == RED_ROOM, "Crossing the door did not lead to the canonical Red Room"):
		return
	if not _require(GameState.day == 2 and GameState.phase == GameState.Phase.NIGHT and GameState.faith == faith and GameState.temptation == temptation, "The new level modified the state before the choice"):
		return
	print("FESTIVE_TREE_AND_HANDOFF PASS")
	_step = "original dialog and Day 3 wake"
	var red_room = tree.current_scene
	var controller: Node = red_room.get_node("CutsceneController")
	if not _require(await _read_manual_caption(red_room._player, "Последний день"), "The original Angel dialog did not play"):
		return
	if not _require(await _read_manual_caption(red_room._player, "Она врёт"), "The original Demon dialog did not play"):
		return
	var wait_choice := tree.create_timer(8.0)
	while not controller._choice_ui and wait_choice.time_left > 0.0:
		await tree.process_frame
	if not _require(is_instance_valid(controller._choice_ui), "The original choice did not appear"):
		return
	var trust_demon := OS.get_cmdline_user_args().has("trust-demon")
	controller._choose(red_room, trust_demon)
	var after := "...холод" if trust_demon else "Нет. Я дойду"
	if not _require(await _read_manual_caption(red_room._player, after), "The original choice answer did not play"):
		return
	if not _require(await SceneHandoff.destination_revealed == CHURCH, "The Red Room did not lead back to the church"):
		return
	var expected := GameState.RedRoomAnswer.TRUST_DEMON if trust_demon else GameState.RedRoomAnswer.TRUST_ANGEL
	if not _require(GameState.day == 3 and GameState.phase == GameState.Phase.DAY and GameState.red_room_answer == expected, "The campaign did not preserve the choice and advance to Day 3"):
		return
	if not _require(GameState.faith == faith + int(not trust_demon) and GameState.temptation == temptation + int(trust_demon), "Choice no longer updates faith and temptation exactly once"):
		return
	print("FESTIVE_CAMPAIGN PASS trust_demon=", trust_demon)
	tree.quit()
