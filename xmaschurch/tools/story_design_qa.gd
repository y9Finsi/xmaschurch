extends Node

var world: Node3D
var player: CharacterBody3D
var failures := 0
var client: WebSocketPeer


func _ready() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): get_tree().quit(9))
	client = await _runtime()
	await _intro_skip()
	await _window()
	await _bath()
	await _ladder()
	if is_instance_valid(world):
		world.queue_free()
		await get_tree().process_frame
	if client:
		client.close()
	print("STORY_DESIGN_RESULT fails=", failures)
	get_tree().quit(mini(failures, 1))


func _load(day: int, phase: int, entered := true) -> void:
	if is_instance_valid(world):
		world.queue_free()
		await get_tree().process_frame
	GameState.reset_game()
	GameState.day = day
	GameState.phase = phase
	GameState.has_entered_church = entered
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(day)
	world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	player = world.get_node("Игрок") as CharacterBody3D
	await get_tree().process_frame


func _intro_skip() -> void:
	await _load(0, GameState.Phase.EVENING, false)
	var cold = world.get_node("Дни/День 0/Начальная сцена")
	for i in 6:
		await get_tree().physics_frame
	Input.action_press("interact")
	for i in 75:
		await get_tree().physics_frame
	Input.action_release("interact")
	for i in 230:
		if cold._stage == cold.Stage.DONE and player.can_move:
			break
		await get_tree().physics_frame
	_check(cold._stage == cold.Stage.DONE and player.can_move and GameState.has_entered_church
		and not GameState.is_gate_open() and player.global_position.z < 11.0, "intro E hold still skips to the interior")
	_check(not is_instance_valid(cold._approach_target), "no temporary door target left on skip")


func _window() -> void:
	await _load(1, GameState.Phase.NIGHT)
	var story = world.get_node("События двора")
	var window: Vector3 = world.get_node("Точки/У окна").global_position
	await _pose(window, window + Vector3.BACK)
	for i in 750:  # Longer than the old eleven-second unrecoverable window.
		await get_tree().physics_frame
	_check(not story._window_seen and story.figure.visible, "window does not expire without an eyewitness")
	await _pose(Vector3(7.5, .10, 1.5), Vector3(7.5, 1.6, 0))
	_check(not story.figure.visible and not story._window_seen, "leaving before viewing does not consume the beat")
	await _pose(window, story.figure.global_position)
	_check(story._window_seen and story.figure.visible, "returning then looking reveals the figure")
	await _mcp_node(story.figure, "window figure after missed first look")
	for i in 145:
		await get_tree().physics_frame
	await _pose(Vector3(7.5, .10, 1.5), Vector3(7.5, 1.6, 0))
	await _pose(window, story.figure.global_position)
	_check(story._window_seen and not story.figure.visible, "after seen, the window does not replay")


func _bath() -> void:
	for side in ["west", "east"]:
		await _load(2, GameState.Phase.NIGHT)
		var flow = world.get_node("Системы/Смена дня")
		var sounds: Array[String] = []
		var at_source: Array[Vector3] = []
		flow.bath_door.child_entered_tree.connect(func(n: Node):
			if n is AudioStreamPlayer3D:
				sounds.append(str(n.name))
				at_source.append(n.global_position))
		var old_marker: Vector3 = flow.night_beat_point.global_position
		await _pose(old_marker, old_marker + Vector3.FORWARD)
		_check(GameState.night_beat_day < 0 and sounds.is_empty(), "no bath audio in the nave " + side)
		var approach := Vector3(6.8, .02, -15.8) if side == "west" else Vector3(16.0, .02, -15.8)
		await _pose(approach, flow.bath_door.global_position)
		for i in 90:
			await get_tree().physics_frame
		_check(GameState.night_beat_day == 2 and sounds == ["BathNightCreak", "BathNightKnock1", "BathNightKnock2"], "exactly three separate sounds at the " + side + " approach")
		_check(at_source.size() == 3 and at_source.all(func(pos: Vector3): return pos.distance_to(flow.bath_door.global_position) < .05), "three physically localized bath sources " + side)
		if side == "west":
			await _mcp_node(flow.bath_door, "bathe door with localized night sources")
		await _pose(old_marker, old_marker + Vector3.FORWARD)
		await _pose(approach, flow.bath_door.global_position)
		for i in 85:
			await get_tree().physics_frame
		_check(sounds.size() == 3, "coming back does not replay the sounds " + side)


func _ladder() -> void:
	await _load(3, GameState.Phase.DAY)
	var roof = world.get_node("Двор/Леса")
	var beats = world.get_node("События двора")
	GameState.complete_task("cook")
	GameState.complete_task("clean_yard")
	var bottom: Marker3D = roof.get_node("ScaffoldFoot")
	var up: StaticBody3D = roof.get_node("LadderUp")
	await _pose(bottom.global_position, up.global_position)
	player.raycast.force_raycast_update()
	_check(player.raycast.get_collider() == up, "ladder starts from the player ray")
	await _tap()
	var reveal_start: Vector3 = beats.figure.global_position
	var pivot_seen := false
	for i in 300:
		if roof.stage == roof.Stage.REVEAL and roof._time > .70:
			var aim: Vector3 = player.head.global_position.direction_to(beats.figure.global_position)
			pivot_seen = beats.figure.visible and -player.head.global_basis.z.dot(aim) > .9
			reveal_start = beats.figure.global_position
			break
		await get_tree().physics_frame
	_check(pivot_seen, "camera pivots towards real visible threat")
	for i in 300:
		if roof.stage == roof.Stage.CLIMB:
			break
		await get_tree().physics_frame
	var hold_y := player.global_position.y
	for i in 1680:  # 28 seconds: old autoplay won in about 26.7.
		await get_tree().physics_frame
	_check(roof.stage == roof.Stage.CLIMB and absf(player.global_position.y - hold_y) < .02 and not player.can_move,
		"no unattended ascent after 28 seconds")
	_check(beats.figure.visible and beats.figure.global_position.distance_to(bottom.global_position) + 4.0 < reveal_start.distance_to(bottom.global_position),
		"figure approaches the bottom and waits until escape")
	await _mcp_node(roof.get_node("ScaffoldFoot"), "ladder while stalled")
	var entered_top := false
	var top_ticks := 0
	for i in 780:
		if roof.stage == roof.Stage.CLIMB and i % 10 == 0:
			await _tap()
		if roof.stage == roof.Stage.DISMOUNT:
			entered_top = beats.figure.visible
		if roof.stage == roof.Stage.IDLE:
			top_ticks = i
			break
		await get_tree().physics_frame
	_check(entered_top and roof.stage == roof.Stage.IDLE and player.global_position.y > 18.2
		and player.can_move and not beats.figure.visible, "taps recover climb, threat vanishes on stable arrival")
	print("STORY_DESIGN resumed ascent loop ticks=", top_ticks)
	await _mcp_node(roof.get_node("ScaffoldRidge"), "ladder dismount")


func _pose(feet: Vector3, target: Vector3) -> void:
	player.global_position = feet
	player.velocity = Vector3.ZERO
	var aim: Vector3 = (feet + Vector3.UP * player.head.position.y).direction_to(target)
	player.rotation.y = atan2(-aim.x, -aim.z)
	player.head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
	player.reset_physics_interpolation()
	for i in 8:
		await get_tree().physics_frame


func _tap() -> void:
	var e := InputEventAction.new()
	e.action = &"interact"
	e.pressed = true
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().physics_frame
	e = InputEventAction.new()
	e.action = &"interact"
	Input.parse_input_event(e)
	await get_tree().process_frame


func _check(ok: bool, note: String) -> void:
	print("STORY_DESIGN ", "PASS " if ok else "FAIL ", note)
	if not ok:
		failures += 1


func _runtime() -> WebSocketPeer:
	var server = get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		return null
	var wire := WebSocketPeer.new()
	if wire.connect_to_url("ws://127.0.0.1:%d" % server._transport.get_bound_port()) != OK:
		return null
	for i in 120:
		wire.poll()
		if wire.get_ready_state() == WebSocketPeer.STATE_OPEN:
			wire.send_text(JSON.stringify({"auth": server._transport.get_token()}))
			return wire if (await _receive(wire)).get("authed", false) else null
		await get_tree().process_frame
	return null


func _mcp_node(node: Node, label: String) -> void:
	if not client:
		return
	client.send_text(JSON.stringify({"jsonrpc": "2.0", "id": 1, "method": "runtime.get_node_state", "params": {"node_path": str(node.get_path())}}))
	_check((await _receive(client)).get("result", {}).has("class"), "Runtime MCP " + label)


func _receive(wire: WebSocketPeer) -> Dictionary:
	for i in 150:
		wire.poll()
		if wire.get_available_packet_count() > 0:
			var response = JSON.parse_string(wire.get_packet().get_string_from_utf8())
			if response is Dictionary:
				return response
		if wire.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	return {}
