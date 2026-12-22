extends RefCounted
## Integration fixture for other campaign probes. It uses the real door and
## chair, but positions the player for both. The separate route_probe covers
## every approach jump and actual crossing without teleportation.
const FESTIVE := "res://scenes/dreams/marusia_festive_dream/festive_dream.tscn"
const RED_ROOM := "res://scenes/dreams/dream_3.tscn"
const CHURCH := "res://main.tscn"

static func wait_scene(tree: SceneTree, path: String, seconds := 25.0) -> bool:
	var limit := tree.create_timer(seconds, false)
	while limit.time_left > 0.0:
		if is_instance_valid(tree.current_scene) and tree.current_scene.scene_file_path == path and not SceneHandoff.busy:
			return true
		await tree.physics_frame
	push_error("Festive campaign fixture timed out awaiting " + path)
	return false

static func _click(tree: SceneTree) -> void:
	for pressed: bool in [true, false]:
		var input := InputEventMouseButton.new()
		input.button_index = MOUSE_BUTTON_LEFT
		input.pressed = pressed
		input.position = Vector2(50, 50)
		tree.root.push_input(input, true)
		await tree.process_frame

static func finish(tree: SceneTree) -> bool:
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
