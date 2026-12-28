extends Node
## Historical graphical fixture: explicitly seed the archived Day 3 cook task.
## The shipped Day 3 does not load it. Keep the camera/physics/one-shot contract test.

var _failures := 0
var _checks := 0
var _wire: WebSocketPeer
var _world: Node3D
var _player: CharacterBody3D
var _camera: Camera3D
var _lamp: Node3D
var _output: String
var _target: Vector3
var _rest := Vector3.ZERO


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Pass an evidence directory")
		get_tree().quit(2)
		return
	_output = args[0]
	call_deferred("_run")


func _run() -> void:
	get_tree().create_timer(120.0).timeout.connect(func(): get_tree().quit(4))
	GameState.reset_game()
	GameState.day = 3
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(3)
	_world = load("res://main.tscn").instantiate()
	_world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_world)
	_player = _world.get_node("Игрок")
	_player.set_physics_process(false)
	_player.set_process_unhandled_input(false)
	_player.global_position = Vector3(13.15, 0.01, -1.19)
	_camera = _player.get_node("Camera3D")
	_camera.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_camera.global_position = _player.global_position + Vector3.UP * 1.60
	_camera.make_current()
	_lamp = _world.get_node("Жилое крыло/Кухня/Лампа")
	_target = _lamp.to_global(Vector3.DOWN * 0.72)
	_rest = _lamp.rotation
	_camera.look_at(_target - Vector3.UP * 0.34)
	_player.get_node("CanvasLayer").hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await _ticks(20)
	_wire = await _connect()
	if not _wire:
		push_error("Requires a live Godot Runtime MCP socket")
		get_tree().quit(3)
		return
	var light := _lamp.get_node("Свет") as Light3D
	var original_energy := light.light_energy
	var original_position := _lamp.position
	var player_position := _player.position
	var camera_basis := _camera.transform.basis
	await _shot("lamp-before")
	_check(not _lamp._played and not _lamp.is_physics_processing(), "before meal no polling and no incident")
	_check(_camera.is_position_in_frustum(_target), "target truly in the player's view")

	_camera.look_at(_camera.global_position + Vector3.BACK * -4.0)
	# Only the fixture sets up the archived condition; never add a live task.
	GameState.day3_routine["white_read"] = true
	GameState.current_tasks["cook"] = false
	GameState.complete_task("cook")
	await _ticks(36)
	_check(not _lamp._played, "meal while frame points away does not burn event")
	_camera.look_at(_target - Vector3.UP * 0.34)
	_player.can_move = false
	_player.mask_world_hud(true)
	await _ticks(35)
	_check(not _lamp._played, "cinematic/modal lock suspends eligibility")
	_player.can_move = true
	_player.mask_world_hud(false)
	get_tree().paused = true
	await _ticks(34)
	_check(not _lamp._played, "pause cannot spend the incident")
	get_tree().paused = false

	var blocker := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.84, 0.84, 0.84)
	col.shape = box
	blocker.add_child(col)
	_world.add_child(blocker)
	blocker.global_position = _camera.global_position.lerp(_target, 0.60)
	await _ticks(34)
	_check(not _lamp._played, "a real occluder blocks the sight line")
	blocker.queue_free()
	for i in 24:
		await _ticks(1)
		if _lamp._played:
			break
	_check(_lamp._played and not _lamp.is_physics_processing(), "unobstructed looked-at pendant triggers once")
	await _ticks(8)
	_check(absf(_lamp.rotation.z - _rest.z) > 0.10, "pendant swings before release")
	_check(not _lamp._landed and not _lamp._figure.visible, "no pre-impact glimpse")
	var guard := 0
	while not _lamp._landed and guard < 95:
		await _ticks(1)
		guard += 1
	_check(_lamp._landed, "lamp comes to rest on the floor")
	_check(_lamp._fixture.global_position.y < 0.4 and light.light_energy == 0.0, "landed fixture is low and bulb switches off")
	_check(_lamp._figure.visible and _lamp._impact.playing and _camera.is_position_in_frustum(_lamp._figure.global_position), "window appearance and real impact are synced")
	var player_snapshot := _player.position
	var frame_snapshot := _camera.transform
	_lamp._motion.pause()
	await _shot("pendant-impact")
	_lamp._motion.play()
	var saw_blink := false
	var saw_return := false
	for i in 70:
		await _ticks(1)
		if i > 10 and i < 35 and not _lamp._figure.visible:
			saw_blink = true
		if saw_blink and _lamp._figure.visible:
			saw_return = true
	_check(saw_blink and saw_return and not _lamp._figure.visible, "blink once, then hide")
	_check(_player.can_move and player_snapshot.is_equal_approx(player_position) and frame_snapshot.basis.is_equal_approx(camera_basis), "no control, camera or player-position mutation")
	_check(original_position.is_equal_approx(_lamp.position) and original_energy > light.light_energy, "only the fixture falls; pivot stays")
	_check(GameState.current_tasks.get("cook") and not GameState.current_tasks.get("fix_cross") and GameState.faith == 0 and GameState.temptation == 0, "nothing but the real meal changed gameplay state")
	await _shot("pendant-after")
	var landed_transform: Transform3D = _lamp._fixture.global_transform
	_camera.look_at(_target - Vector3.UP * 0.34)
	await _ticks(36)
	_check(_lamp._played and not _lamp.is_physics_processing() and not _lamp._figure.visible and _lamp._fixture.global_transform.is_equal_approx(landed_transform), "no replay")
	GameState.set_phase(GameState.Phase.NIGHT)
	await _ticks(12)
	_check(not _lamp.is_physics_processing() and not _lamp._figure.visible, "night cannot trigger or leave the apparition")
	print("MEAL_LAMP_RESULT checks=", _checks, " fails=", _failures)
	_wire.close()
	get_tree().quit(1 if _failures else 0)


func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		RenderingServer.force_draw(false)


func _connect() -> WebSocketPeer:
	var server := get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		return null
	var sock := WebSocketPeer.new()
	sock.inbound_buffer_size = 4*1024*1024
	if sock.connect_to_url("ws://127.0.0.1:%d" % server._transport.get_bound_port()) != OK:
		return null
	for i in 90:
		sock.poll()
		if sock.get_ready_state() == WebSocketPeer.STATE_OPEN:
			sock.send_text(JSON.stringify({"auth": server._transport.get_token()}))
			_wire = sock
			var reply := await _receive()
			return sock if reply.get("authed", false) else null
		await get_tree().process_frame
	return null


func _rpc(method: String, args: Dictionary) -> Dictionary:
	_wire.send_text(JSON.stringify({"jsonrpc": "2.0", "id": 1, "method": method, "params": args}))
	return (await _receive()).get("result", {})


func _receive() -> Dictionary:
	for i in 180:
		RenderingServer.force_draw(false)
		_wire.poll()
		if _wire.get_available_packet_count():
			var value: Variant = JSON.parse_string(_wire.get_packet().get_string_from_utf8())
			return value if value is Dictionary else {}
		await get_tree().process_frame
	return {}


func _shot(label: String) -> void:
	var status := await _rpc("runtime.get_node_state",{"node_path":str(_lamp.get_path())})
	var shot := await _rpc("runtime.screenshot",{"image_detail":"mid"})
	var image := Image.new()
	_check(status.get("class")=="Node3D" and shot.has("image_base64") and image.load_png_from_buffer(Marshalls.base64_to_raw(shot.get("image_base64",""))) == OK and image.save_png("%s/%s.png" % [_output,label]) == OK, "true Runtime MCP state and "+label)


func _check(ok: bool, text: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("MEAL_LAMP_QA ", "PASS " if ok else "FAIL ", text)
