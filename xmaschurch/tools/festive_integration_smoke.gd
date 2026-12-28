extends "res://tools/smoke_sleep.gd"
## Campaign handoff smoke. Seeds the end of Night 2 and positions the player
## at the tree reveal and threshold. It does not claim to test the full jumps.
const START := "res://scenes/ui/startup.tscn"
const CHURCH := "res://main.tscn"
const FESTIVE := "res://scenes/dreams/marusia_festive_dream/festive_dream.tscn"
const RED_ROOM := "res://scenes/dreams/dream_2.tscn"
var _step := "startup":
	set(value):
		_step = value
		_qa_watchdog_name = "Festive integration at " + value

func _ready() -> void:
	_arm_wall_watchdog(110, "Festive integration")
	call_deferred("_exercise_game")

func _require(test: bool, message: String) -> bool:
	if not test:
		push_error(message)
		get_tree().quit(1)
	return test

func _exercise_game() -> void:
	var tree := get_tree()
	tree.current_scene = null
	var actual_profile := OS.get_user_data_dir().replace("\\", "/")
	var expected_profile := OS.get_environment("XMAS_TEST_USER_DATA").replace("\\", "/")
	if not _require(actual_profile.ends_with("/xmaschurch-festive-integration") or (
			not expected_profile.is_empty() and actual_profile == expected_profile), "Expected the isolated user profile"):
		return
	if "direct-room" in OS.get_cmdline_user_args():
		await _exercise_direct_red_room()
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
	var answer_before := GameState.red_room_answer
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
	_step = "authored room and Angelessa conversation"
	var red_room = tree.current_scene
	var controller: Node = red_room.get_node("CutsceneController")
	var audience = red_room.get_node_or_null("FestiveAudience")
	if not _require(is_instance_valid(audience), "The festive route did not mount the authored audience room"):
		return
	if not _require(audience.has_node("TableSet/Table") and audience.has_node("HeroChair/HeroSeat")
			and audience.get_node("AngelChair/Angelessa").visible and not audience.has_node("TableSet/Phone")
			and tree.get_nodes_in_group("player").size() == 1, "The seated Angelessa room did not retain the right furniture, cast or player"):
		return
	await tree.process_frame
	var chair: Node3D = audience.chair
	if not _require(audience.awaiting_hero and red_room._player.can_move and chair.get_prompt().is_empty(), "Meeting did not allow the player to approach the chair"):
		return
	red_room._player.global_position = chair.to_global(Vector3(0, .1, 1.1))
	red_room._player.velocity = Vector3.ZERO
	await tree.physics_frame
	if not _require(chair.get_prompt().contains("Ангелессой"), "The real chair fixture did not offer to talk"):
		return
	chair.interact(red_room._player)
	var lines := [
		"Что это были за существа на кладбище", "Я знаю, что ты их видел",
		"Они хотели меня убить", "Нет.", "Тогда чего они хотели", "Вернуть тебя",
		"Куда?", "Туда, где я тебя нашла", "Почему я не могу просто вернуться домой",
		"Если бы я ничего не сделала", "входные двери в храм всегда были закрыты",
		"Почему я должен это делать", "держи крест ближе к себе", "Да о чём ты", "Просыпайся.",
	]
	for line in lines:
		if not _require(await _read_manual_caption(red_room._player, line), "Missing authored conversation line: " + line):
			return
	print("FESTIVE_ANGELESSA_AUDIENCE PASS")
	_step = "wake without an imposed choice"
	if not _require(await SceneHandoff.destination_revealed == CHURCH, "The author dialogue did not wake the player in the church"):
		return
	if not _require(GameState.day == 3 and GameState.phase == GameState.Phase.DAY and GameState.red_room_answer == answer_before, "The wake did not advance to Day 3 or overwrote the untouched choice"):
		return
	if not _require(GameState.faith == faith and GameState.temptation == temptation, "The audience changed faith or temptation without a choice"):
		return
	if not await _wake_restored():
		return
	print("FESTIVE_CAMPAIGN PASS score-neutral wake")
	tree.quit()

func _wake_restored() -> bool:
	var tree := get_tree()
	var player = tree.get_first_node_in_group("player")
	var ready := tree.create_timer(24.0, false)
	while is_instance_valid(player) and (not player.can_move or not player.is_on_floor() or player.is_fading) and ready.time_left > 0.0:
		await tree.physics_frame
	return _require(is_instance_valid(player) and player.can_move and player.is_on_floor() and not player.is_fading, "Day 3 wake did not restore standing and player controls")

func _exercise_direct_red_room() -> void:
	var tree := get_tree()
	_step = "direct room entry"
	GameState.reset_game()
	GameState.day = 2
	GameState.set_phase(GameState.Phase.NIGHT)
	var faith := GameState.faith
	var temptation := GameState.temptation
	tree.change_scene_to_file(RED_ROOM)
	await tree.scene_changed
	await tree.process_frame
	var red_room = tree.current_scene
	if not _require(red_room.scene_file_path == RED_ROOM and not red_room.has_node("FestiveAudience"), "The ordinary Red Room incorrectly loaded the festive audience"):
		return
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
	var button_path := "ChoiceRoot/BlackBacking/Choices/Response01" if trust_demon else "ChoiceRoot/BlackBacking/Choices/Response00"
	var answer := controller._choice_ui.get_node_or_null(button_path) as Button
	var controls_limit := tree.create_timer(8.0, false)
	while is_instance_valid(answer) and answer.disabled and controls_limit.time_left > 0.0:
		await tree.process_frame
	if not _require(is_instance_valid(answer) and answer.is_visible_in_tree() and not answer.disabled, "The authored Red Room response was not actionable"):
		return
	answer.grab_focus()
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.physical_keycode = KEY_ENTER
		key.pressed = down
		Input.parse_input_event(key)
		Input.flush_buffered_events()
		await tree.process_frame
	var after := "...холод" if trust_demon else "Нет. Я дойду"
	if not _require(await _read_manual_caption(red_room._player, after), "The original choice answer did not play"):
		return
	_step = "direct room wake"
	if not _require(await FestiveCampaign.wait_scene(tree, CHURCH, 38.0), "The ordinary Red Room did not lead back to the church"):
		return
	var expected := GameState.RedRoomAnswer.TRUST_DEMON if trust_demon else GameState.RedRoomAnswer.TRUST_ANGEL
	if not _require(GameState.day == 3 and GameState.phase == GameState.Phase.DAY and GameState.red_room_answer == expected, "The original room did not preserve the choice and advance to Day 3"):
		return
	if not _require(GameState.faith == faith + int(not trust_demon) and GameState.temptation == temptation + int(trust_demon), "Choice no longer updates faith and temptation exactly once"):
		return
	if not await _wake_restored():
		return
	print("DIRECT_RED_ROOM PASS trust_demon=", trust_demon, " faith=", GameState.faith, " temptation=", GameState.temptation)
	tree.quit()
