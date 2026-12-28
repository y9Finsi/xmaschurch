extends Node
## Continue a real Snow Road family choice, with no reset/debug/score writes.
## Calls public interaction handlers for the chores and positions the actor
## in the nave to trigger prayer. It does not claim physical travel between
## every target. Unpacking the gift uses actual input; the caller checks credits.
const FAMILY_SCRIPT := preload("res://scenes/events/day_04/family.gd")
const ENDING := "res://scenes/ui/ending_screen.tscn"
var _world: Node
var _family: Node
var _player: CharacterBody3D
var _last_caption := -1


func play(world: Node, expect_spirits: bool) -> bool:
	_world = world
	if not is_instance_valid(world) or world.scene_file_path != "res://main.tscn" or GameState.day != 4 \
			or GameState.snow_road_choice != GameState.SnowRoadChoice.FAMILY:
		return false
	_player = world.get_node("Игрок")
	if not await _until(func():
		for child in world.get_children():
			if child.get_script() == FAMILY_SCRIPT:
				_family = child
		return is_instance_valid(_family) and _family.stage in ["night", "cook"], 30.0):
		return false
	if expect_spirits:
		if _family.stage != "night" or _family.remaining != 3 or GameState.phase != GameState.Phase.NIGHT:
			return false
		for left in [3, 2, 1]:
			if not await _act(_live_target("night"), true) or _family.remaining != left - 1:
				return false
		if not await _act(_live_target("rest")) or not await _stage("cook"):
			return false
	else:
		if _family.stage != "cook" or _live_target("night") != null:
			return false
	if GameState.phase != GameState.Phase.DAY or _family.remaining != 8:
		return false
	print("CAMPAIGN FAMILY morning spirits=", 3 if expect_spirits else 0)
	if not await _act(_live_target("cook")) or not await _stage("eat"):
		return false
	if _family.pies.size() != 10 or not await _act(_live_target("eat")):
		return false
	if not await _until(func(): return _family.jobs_open() and _player.can_move, 18.0) or _family.pies.size() != 9:
		return false
	var fixtures: Array[StaticBody3D] = _family.wood.fixtures
	if fixtures.size() != 6 or not await _act(fixtures[0]):
		return false
	for idx in range(2, 6):
		if not await _act(fixtures[idx]) or not await _act(fixtures[1]) or not await _act(fixtures[1]):
			return false
		if not await _until(func(): return _family.work.split.size() == idx - 1, 5.0):
			return false
	if not GameState.current_tasks.get("chop_wood", false) or not await _stage("water"):
		return false
	if not await _act(_live_target("water"), true) or not await _stage("carry"):
		return false
	var bucket: Node3D = _family.bucket
	if not is_instance_valid(bucket) or bucket.get_parent() != _player.hand_slot or _player.hands_available():
		return false
	if not await _act(_live_target("carry")) or not GameState.current_tasks.get("deliver_water", false) \
			or bucket.get_parent() != _family or not _player.hands_available():
		return false
	# The real approach to the nave starts the prayer. Do not write its stage.
	_player.global_position = Vector3(0, .08, 3.8)
	_player.velocity = Vector3.ZERO
	if not await _stage("bless"):
		return false
	for left in range(8, 0, -1):
		if not await _act(_live_target("bless")) or _family.remaining != left - 1:
			return false
	if not await _stage("angel") or not await _act(_live_target("angel")):
		return false
	if not await _choose(0) or not await _choose(2) or not await _stage("gift"):
		return false
	if not is_instance_valid(_family.gift) or not await _act(_live_target("gift")) or not await _stage("open", 38.0):
		return false
	var hero_note_seen := false
	var gift_contents_seen := false
	await _key(KEY_E)
	var deadline := get_tree().create_timer(50.0, false)
	while is_instance_valid(_family) and deadline.time_left > 0.0:
		for note in _family.find_children("*", "CanvasLayer", true, false):
			if note.get_script() == preload("res://scenes/ui/note_ui.gd"):
				var written := note.find_child("Line00", true, false) as Label
				hero_note_seen = is_instance_valid(written) and written.text == "Дальше ты сам"
				if not hero_note_seen:
					return false
				await _key(KEY_ENTER)
				break
		if is_instance_valid(_player) and _player._hint_manual:
			gift_contents_seen = gift_contents_seen or str(_player._hint_full_text).contains("Кукла для дочки. А на самом дне — звезда.")
		await _caption_or_tick()
	var tree := get_tree()
	if not hero_note_seen or not gift_contents_seen or not await preload("res://tools/festive_campaign_driver.gd").wait_scene(tree, ENDING, 20.0):
		return false
	print("CAMPAIGN FAMILY complete pies=1 logs=4 water=1 blessings=8 altar_choices=2 gift_note=true")
	return GameState.last_ending == "family"


func _live_target(label: String) -> Node3D:
	if is_instance_valid(_family):
		for t in _family.targets:
			if is_instance_valid(t) and t.name.begins_with(label) and not t.get_prompt().is_empty():
				return t
		# Duplicate node names get auto-renamed by Godot. The current stage
		# still exposes exactly its authored targets through their own prompt.
		if _family.stage == label:
			for t in _family.targets:
				if is_instance_valid(t) and not t.get_prompt().is_empty():
					return t
	return null


func _stage(label: String, seconds := 25.0) -> bool:
	var ok := await _until(func(): return is_instance_valid(_family) and _family.stage == label, seconds)
	if not ok:
		push_error("Family awaited %s, got %s" % [label, _family.stage if is_instance_valid(_family) else "<unloaded>"])
	return ok


func _act(target: Node3D, holding := false) -> bool:
	if not is_instance_valid(target):
		push_error("Family interaction missing at stage " + str(_family.stage))
		return false
	if not await _until(func(): return is_instance_valid(target) and not target.get_prompt().is_empty(), 6.0):
		push_error("Family interaction unavailable: " + str(target.name))
		return false
	if holding:
		# These hold targets are tested via their normal completion handler;
		# this campaign fixture does not test ray/release UI for these chores.
		target.hold_interact()
	else:
		target.interact(_player)
	await get_tree().physics_frame
	return true


func _choose(index: int) -> bool:
	var button: Button
	var deadline := get_tree().create_timer(20.0, false)
	while is_instance_valid(_family) and deadline.time_left > 0.0:
		var choice := _family.find_child("NarrativeChoices", true, false) as CanvasLayer
		if is_instance_valid(choice) and choice.visible:
			button = choice.find_child("Response%02d" % index, true, false) as Button
			if is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled:
				button.grab_focus()
				await _key(KEY_ENTER)
				return not is_instance_valid(choice) or not choice.visible
		await _caption_or_tick()
	return false


func _until(check: Callable, seconds: float) -> bool:
	var deadline := get_tree().create_timer(seconds, false)
	while not check.call() and deadline.time_left > 0.0:
		await _caption_or_tick()
	return check.call()


func _caption_or_tick() -> void:
	if is_instance_valid(_player) and _player._hint_manual:
		var serial: int = _player._hint_serial
		if serial != _last_caption:
			_last_caption = serial
			print("CAMPAIGN FAMILY CAPTION ", _player._hint_full_text)
		await _key(KEY_ENTER)
	else:
		await get_tree().process_frame


func _key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await get_tree().process_frame
