extends RefCounted
## Integration fixture for other campaign probes. It uses the real door and
## chair, but positions the player for both. The separate route_probe covers
## every approach jump and actual crossing without teleportation.
const FESTIVE := "res://scenes/dreams/marusia_festive_dream/festive_dream.tscn"
const RED_ROOM := "res://scenes/dreams/dream_2.tscn"
const CHURCH := "res://main.tscn"
const RouteProbe := preload("res://scenes/dreams/marusia_festive_dream/route_probe.gd")

static func wait_scene(tree: SceneTree, path: String, seconds := 25.0) -> bool:
	var limit := tree.create_timer(seconds, false)
	var started := Time.get_ticks_msec()
	var wall_limit := started + int(seconds * 1000)
	# Fixed-FPS headless can burn 25 simulated seconds while the resource
	# worker has had only tens of real milliseconds. Never fail an active
	# handoff on simulation time alone, but keep a real upper bound.
	while Time.get_ticks_msec() < wall_limit:
		if is_instance_valid(tree.current_scene) and tree.current_scene.scene_file_path == path and not SceneHandoff.busy:
			return true
		if limit.time_left <= 0.0 and not SceneHandoff.busy:
			break
		await tree.physics_frame
	var actual := tree.current_scene.scene_file_path if is_instance_valid(tree.current_scene) else "<none>"
	push_error("Festive fixture awaited %s; current=%s busy=%s wall_ms=%d" % [path, actual, SceneHandoff.busy, Time.get_ticks_msec() - started])
	return false

static func _click(tree: SceneTree) -> void:
	for pressed: bool in [true, false]:
		var input := InputEventMouseButton.new()
		input.button_index = MOUSE_BUTTON_LEFT
		input.pressed = pressed
		input.position = Vector2(50, 50)
		tree.root.push_input(input, true)
		await tree.process_frame

static func finish(tree: SceneTree, traverse := false) -> bool:
	if not await wait_scene(tree, FESTIVE):
		return false
	var faith := GameState.faith
	var temptation := GameState.temptation
	var answer := GameState.red_room_answer
	var bath := GameState.bath_answer
	var gate := GameState.churchyard_latched
	var level := tree.current_scene
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	tree.root.push_input(enter, true)
	await tree.process_frame
	if level.opening or not level.player.can_move:
		push_error("Festive opening did not release controls")
		return false
	if traverse:
		if not await _traverse_landings(tree, level):
			return false
	else:
		level.player.global_position = level.route[8] + Vector3.UP * .1
		level.player.velocity = Vector3.ZERO
		var reveal := tree.create_timer(5.0, false)
		while not level.tree_solid and reveal.time_left > 0.0:
			await tree.physics_frame
		if not level.tree_solid:
			push_error("Festive tree did not reveal at the axe approach")
			return false
		var door: Node3D = level.threshold
		level.player.global_position = door.to_global(Vector3(0, .1, .7))
		level.player.velocity = Vector3.ZERO
		for frame in 3:
			await tree.physics_frame
		level.player.global_position = door.to_global(Vector3(0, .1, .05))
		level.player.velocity = Vector3.ZERO
	if not await wait_scene(tree, RED_ROOM):
		return false
	var room := tree.current_scene
	var audience := room.get_node_or_null("FestiveAudience")
	if not is_instance_valid(audience):
		push_error("The Night 2 door did not mount the festive audience")
		return false
	var chair: Node3D = audience.chair
	var actor: Node3D = room._player
	actor.global_position = chair.to_global(Vector3(0, .1, 1.1))
	actor.velocity = Vector3.ZERO
	await tree.physics_frame
	if chair.get_prompt().is_empty():
		push_error("The festive audience chair was not interactive")
		return false
	chair.interact(actor)
	var conversation := tree.create_timer(54.0, false)
	var final_line_seen := false
	while is_instance_valid(room) and conversation.time_left > 0.0:
		if is_instance_valid(actor) and actor._hint_manual:
			final_line_seen = final_line_seen or actor.hint_label.text.contains("Просыпайся.")
			await _click(tree)
		await tree.physics_frame
	if not final_line_seen or not await wait_scene(tree, CHURCH):
		push_error("The festive audience did not reach the authored wake")
		return false
	var ready := tree.create_timer(24.0, false)
	var player = tree.get_first_node_in_group("player")
	while is_instance_valid(player) and (not player.can_move or player.is_fading or not player.is_on_floor()) and ready.time_left > 0.0:
		await tree.physics_frame
	return is_instance_valid(player) and player.can_move and not player.is_fading and player.is_on_floor() \
		and GameState.day == 3 and GameState.phase == GameState.Phase.DAY and GameState.bath_answer == bath \
		and GameState.churchyard_latched == gate and GameState.red_room_answer == answer \
		and GameState.faith == faith and GameState.temptation == temptation


# The same physical checkpoints as the standalone route probe, now joined to
# the actual campaign bed and choice state. No teleport, noclip or story skip.
static func _traverse_landings(tree: SceneTree, level: Node) -> bool:
	for frame in 7:
		await tree.physics_frame
	if level.route.size() != 32 or level.tree_solid or not await RouteProbe.move_platform(tree, level, Vector3(0, 20, -1.35), false):
		return false
	for index in range(1, level.route.size()):
		var target: Vector3 = level.route[index]
		var jump := index != 2 and index != 8
		if index == 7:
			if not await RouteProbe.move_platform(tree, level, target + Vector3(0, 0, 4.35), true, false, index):
				return false
			jump = false
		if not await RouteProbe.move_platform(tree, level, target, jump, index == 1, index):
			push_error("Festive physical landing failed: %d" % index)
			return false
	for tick in 3:
		await tree.physics_frame
	var last: int = level.highest_landing
	if level.room_entered or not level.tree_solid or last != level.route.size() - 1:
		return false
	level.player.rotation.y = level.threshold.global_rotation.y
	Input.action_press("move_forward")
	for tick in 250:
		await tree.physics_frame
		if tree.current_scene != level:
			break
	Input.action_release("move_forward")
	print("CAMPAIGN FESTIVE physical landings=", last + 1, " approaching final threshold")
	return true
