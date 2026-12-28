extends Node

const ArchivedNight3 := preload("res://tools/archived_night3_fixture.gd")

const CURRENT_DAY_FLOW := preload("res://scripts/day_flow.gd")
const SNOW := "res://scenes/dreams/dream_3.tscn"

var world: Node3D
var player: CharacterBody3D
var cam: Camera3D
var wire: WebSocketPeer
var fails := 0
var out := ""
var baseline := false


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or (DisplayServer.get_name() == "headless" and not "sound-only" in args):
		get_tree().quit(2)
		return
	out = args[0]
	baseline = "baseline" in args
	get_tree().create_timer(170).timeout.connect(func(): get_tree().quit(7))
	# The real handoff must be free to unload its world, not this observer.
	get_tree().current_scene = null
	if not "sound-only" in args:
		wire = await _connect_mcp()
		if not wire:
			get_tree().quit(5)
			return
	print("NIGHT_PROBE ", RenderingServer.get_current_rendering_method(), "/", RenderingServer.get_current_rendering_driver_name(), " ", DisplayServer.window_get_size())
	if "sound-only" in args:
		await _sound_probe()
	elif "yard-only" in args:
		await _bedroom()
		await _both_routes()
		await _roof()
	else:
		await _archived_finale("side", 1.26, 1.95)
		if not baseline:
			await _archived_finale("front", 0.0, 2.12)
			await _archived_finale("close", -0.62, 1.08)
	print("NIGHT_PROBE_RESULT fails=", fails)
	if wire:
		wire.close()
	get_tree().quit(1 if fails else 0)


func _world(day: int, phase: int) -> void:
	var tree := get_tree()
	if is_instance_valid(tree.current_scene):
		tree.unload_current_scene()
		await tree.process_frame
	elif is_instance_valid(world):
		world.queue_free()
		await tree.process_frame
	if DisplayServer.get_name() != "headless":
		RenderingServer.force_draw(false)
	GameState.reset_game()
	GameState.day = day
	GameState.phase = phase
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(day)
	world = (load("res://main.tscn") as PackedScene).instantiate()
	await tree.process_frame
	tree.root.add_child(world)
	tree.current_scene = world
	player = world.get_node("Игрок") as CharacterBody3D
	cam = player.get_node("Camera3D") as Camera3D
	await get_tree().process_frame


func _set_view(feet: Vector3, target: Vector3) -> void:
	player.global_position = feet
	player.velocity = Vector3.ZERO
	var dir: Vector3 = player.head.global_position.direction_to(target)
	player.rotation.y = atan2(-dir.x, -dir.z)
	player.head.rotation.x = atan2(dir.y, Vector2(dir.x, dir.z).length())
	player.reset_physics_interpolation()
	player.get_node("Head/PlayerPhantomCamera").teleport_position()
	for i in 6:
		RenderingServer.force_draw(false)
		await get_tree().physics_frame


func _archived_finale(approach: String, x: float, z: float) -> void:
	await _world(3, GameState.Phase.NIGHT)
	var finale = ArchivedNight3.mount(world)
	await get_tree().process_frame
	finale._enter_final_silence()
	var actor = finale.demon_final
	var feet: Vector3 = actor.global_position + Vector3(x, 0.008, z)
	var offset := Vector3(.10, .94, 0) if approach == "side" else Vector3(0, 1.24, 0)
	await _set_view(feet, actor.global_position + offset)
	for i in 40:
		await get_tree().physics_frame
	player.raycast.force_raycast_update()
	_check(player.raycast.get_collider() == actor, approach + " actual altar RayCast " + str(player.raycast.get_collider()))
	await _node_state(cam, approach + " camera")
	if approach == "side":
		await _node_state(actor.sprite, "staged demon")
	await _shot(approach + "-waiting")
	await _press_e()
	if actor._available:
		_check(false, approach + " E failed; direct fallback for diagnostics")
		actor.interact(player)
	var durations := [3.2, 3.8, 3.6]
	var shared_viewport: SubViewport = actor.sprite._viewport
	var canvas_images: Array[Rect2i] = []
	var completed_frames: Array[int] = [0, 0, 0]
	var last_pose := -1
	var sampled: Array[int] = []
	var confirmed: Array[int] = []
	var last_frame := 0
	for frame in 1200:
		await get_tree().physics_frame
		if not is_instance_valid(actor) or get_tree().current_scene != world:
			break
		if frame in [70, 260, 560] and approach == "side":
			var move := InputEventMouseMotion.new()
			move.relative = Vector2(480, 175)
			Input.parse_input_event(move)
		var pose := int(actor.sprite.emotion)
		if pose >= 1 and pose <= 3:
			if last_pose != pose and not baseline:
				RenderingServer.force_draw(false)
				var view := actor.sprite._viewport.get_texture().get_image() as Image
				var rect := view.get_used_rect() if view != null else Rect2i()
				canvas_images.append(rect)
				var edge_alpha := 0.0
				if view != null:
					for col in view.get_width():
						edge_alpha = maxf(edge_alpha, view.get_pixel(col, 0).a)
				print("NIGHT_ALPHA ", approach, " pose=", pose, " top_edge_alpha=", edge_alpha)
				_check(shared_viewport == actor.sprite._viewport and rect.has_area() and edge_alpha < .04 and
					rect.end.y < shared_viewport.size.y, "%s pose %d same live texture, stable clip margin: %s" % [approach, pose, rect])
			var rendered: String = player.hint_label.text.replace("\u00a0", " ").replace("\u2003", " ").replace("\u2011", "-")
			var full: bool = player.hint_label.visible and rendered == player._hint_full_text
			if not baseline:
				full = full and player.hint_label.visible_characters >= player.hint_label.text.length()
			if full and player.hint_label.modulate.a >= 0.99:
				completed_frames[pose - 1] += 1
			if full and pose not in sampled:
				sampled.append(pose)
				_framing(actor, approach, pose)
				if approach == "side" or (approach == "front" and pose == 2) or (approach == "close" and pose == 3):
					var start_frame := Engine.get_physics_frames()
					await _shot("%s-pose-%d" % [approach, pose])
					if player.hint_label.visible and player.hint_label.modulate.a >= 0.99 and int(actor.sprite.emotion) == pose:
						completed_frames[pose - 1] += Engine.get_physics_frames() - start_frame
			last_pose = pose
			# Hold each completed line for the old cinematic display budget;
			# the current version must still be waiting before a fresh E.
			if full and pose not in confirmed and completed_frames[pose - 1] >= roundi(durations[pose - 1] * 60):
				confirmed.append(pose)
				if not baseline:
					_check(player._hint_manual, "%s line %d still awaits confirmation" % [approach, pose])
				await _press_e()
		last_frame = frame
	for i in 3:
		var seconds := completed_frames[i] / 60.0
		print("NIGHT_DIALOGUE ", approach, " pose=", i + 1, " full_visible_seconds=", seconds, " target=", durations[i], " (fade excluded)")
		if not baseline:
			_check(seconds >= durations[i] - .15, "%s line %d fully opaque for target" % [approach, i + 1])
	if not baseline and canvas_images.size() == 3:
		var ends: Array[int] = []
		for rect in canvas_images:
			ends.append(rect.end.y)
		_check(ends.max() - ends.min() <= 5, "%s pose feet consistent to <=5 atlas pixels: %s" % [approach, ends])
	var arrival := get_tree().current_scene
	_check(is_instance_valid(arrival) and arrival.scene_file_path == SNOW and GameState.day == 3,
			approach + " archived altar captions enter SnowRoad at frame " + str(last_frame))
	_check(GameState.last_ending.is_empty() and GameState.snow_road_choice == GameState.SnowRoadChoice.UNSET,
			approach + " no premature ending or score-based choice at the altar")
	if is_instance_valid(arrival) and arrival.scene_file_path == SNOW:
		if SceneHandoff.busy:
			await SceneHandoff.destination_revealed
		if approach == "side":
			await _shot(approach + "-snow-road")


func _bedroom() -> void:
	await _world(1, GameState.Phase.NIGHT)
	var beats = world.get_node("События двора")
	var window := Vector3(12.0, .02, -8.41)
	await _set_view(window, window + Vector3(0, 1.5, 6))
	for i in 72:
		await get_tree().physics_frame
	await _set_view(window, beats.figure.global_position)
	for i in 15:
		await get_tree().physics_frame
	var target: Vector3 = beats.figure.global_position
	var pose_delta: float = player.head.global_position.distance_to(cam.global_position)
	var view_dot := -cam.global_basis.z.dot(cam.global_position.direction_to(target))
	print("NIGHT_WINDOW_FRAME camera=", cam.global_position, " head=", player.head.global_position,
		" feet=", player.global_position, " look=", view_dot, " figure=", target)
	_check(cam.is_current() and pose_delta < .12 and view_dot > .95 and not cam.is_position_behind(target), "live player camera actually faces the window cue")
	_check(beats._window_seen and beats.figure.visible, "window actually saw the porch figure")
	await _node_state(beats.figure, "window figure")
	await _shot("window")
	for i in 130:
		await get_tree().physics_frame
	_check(not beats.figure.visible, "window figure disappears after looking")
	await _set_view(Vector3(12.0, .02, -2.8), Vector3(12.0, 1.5, -5.0))
	await _set_view(window, beats.figure.global_position)
	_check(not beats.figure.visible and beats._window_started, "window beat does not replay")


func _both_routes() -> void:
	await _world(2, GameState.Phase.NIGHT)
	var bath = world.get_node("Двор/Сруб")
	var beats = world.get_node("События двора")
	var day_flow = world.get_node("Системы/Смена дня")
	var doors := world.get_node("%Здание/Structure/Doors")
	for door in [doors.get_node("MainDoor"), doors.get_node("EastExitDoor"),
			doors.get_node("WingDoor"), world.get_node("Жилое крыло/Вход в спальню/Дверь")]:
		if not door.is_open:
			door.interact()
	var wake: Vector3 = world.get_node("Точки/Пробуждение").global_position
	var porch: Vector3 = bath.get_node("Выход из бани").global_position
	var route_east := [Vector2(10.7, -5.6), Vector2(7.5, -5.6), Vector2(7.5, 1.5), Vector2(7.5, 4.95),
		Vector2(16.7, 4.95), Vector2(16.7, -10.5), Vector2(porch.x, porch.z)]
	var route_west := [Vector2(12, -16), Vector2(7.0, -15.6), Vector2(-11, -15), Vector2(-11, 15),
		Vector2(0, 15), Vector2(0, 3.25), Vector2(4.53, 3.25), Vector2(4.53, 1.5),
		Vector2(7.5, 1.5), Vector2(7.5, -5.6), Vector2(wake.x, wake.z)]
	var sounds: Array[String] = []
	day_flow.bath_door.child_entered_tree.connect(func(node: Node):
		if node is AudioStreamPlayer3D and node.stream:
			sounds.append(node.stream.resource_path.get_file()))
	beats.child_entered_tree.connect(func(node: Node):
		if node is AudioStreamPlayer3D and node.stream:
			sounds.append(node.stream.resource_path.get_file()))
	player.global_position = wake
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	await get_tree().create_timer(.8).timeout
	await _walk(route_east)
	await _set_view(player.global_position, porch + Vector3.UP * 1.35)
	await _node_state(bath.get_node("Фонарь"), "sauna lantern from east")
	await _shot("bath-east")
	_check(GameState.night_beat_day == 2 and beats._approach_played, "east journey triggers the bath cue on approach")
	var count_before_return := sounds.size()
	await _walk([Vector2(porch.x, porch.z)])
	await _walk(route_west.slice(0, 2))
	await _set_view(player.global_position, porch + Vector3.UP * 1.35)
	await _shot("bath-west")
	await _walk(route_west.slice(2))
	_check(sounds.size() == count_before_return and GameState.night_beat_day == 2, "no wood/door/knocks replay before washing on west return")
	print("NIGHT_ROUTE_SFX ", sounds)
	_check(sounds.size() == 3, "one bath creak and two knocks, no extra source")
	route_west.reverse()
	await _walk(route_west)
	await _walk([Vector2(porch.x, porch.z)])
	_check(sounds.size() == count_before_return, "no re-arm on a second approach")
	GameState.washed_night_two = true
	GameState.state_changed.emit()
	for i in 4:
		await get_tree().physics_frame
	_check(beats.get_node("BareTracks").visible and beats.get_node("BareTracks").get_child_count() > 30, "tracks active after bath")


func _roof() -> void:
	await _world(3, GameState.Phase.DAY)
	var roof = world.get_node("Двор/Леса")
	var beats = world.get_node("События двора")
	GameState.complete_task("cook")
	GameState.complete_task("clean_yard")
	var target: Vector3 = roof.get_node("LadderUp").global_position
	await _set_view(roof.get_node("ScaffoldFoot").global_position, target)
	player.raycast.force_raycast_update()
	_check(player.raycast.get_collider() == roof.get_node("LadderUp"), "actual ladder RayCast")
	await _press_e()
	var shot := false
	var climb_frame := 0
	for i in 540:
		await get_tree().physics_frame
		if roof.stage == roof.Stage.REVEAL and roof._time > .72 and not shot:
			shot = true
			var direction: Vector3 = player.head.global_position.direction_to(beats.figure.global_position)
			_check(beats.figure.visible and -player.head.global_basis.z.dot(direction) > .90, "lookout reveal turns to visible silhouette")
			await _node_state(beats.figure, "ladder figure")
			await _shot("ladder-look")
		if roof.stage == roof.Stage.CLIMB:
			climb_frame += 1
			if climb_frame % 6 == 0:
				await _press_e()
		if roof.stage == roof.Stage.IDLE:
			break
	_check(roof.reveal_seen and shot and player.can_move and not beats.figure.visible and player.global_position.y > 18.2,
		"E climb completed, control restored, silhouette vanishes")
	await _set_view(player.global_position, Vector3(.95, 18.4, -3.00))
	await _shot("roof-beams")
	await _walk([Vector2(2.05, -5.13), Vector2(0.10, 2.83)])
	_check(absf(player.global_position.y - 18.35) < .07, "both beams carry the player to the cross")


func _walk(points: Array) -> void:
	Input.action_press("move_forward")
	for point in points:
		var start := Vector2(player.position.x, player.position.z)
		var limit := int(start.distance_to(point) * 22.0) + 70
		var settled := false
		for i in limit:
			var diff: Vector2 = point - Vector2(player.position.x, player.position.z)
			if diff.length() < .07:
				settled = true
				break
			player.rotation.y = atan2(-diff.x, -diff.y)
			player.head.rotation.x = 0
			await get_tree().physics_frame
		if not settled:
			_check(false, "route stuck at %s toward %s" % [player.position, point])
			break
	Input.action_release("move_forward")
	await get_tree().physics_frame


func _sound_probe() -> void:
	# Dummy output keeps the computer quiet; the live Godot master bus still mixes into WAV.
	for run in (["wind", "night-beat"] if baseline else ["wind", "night-beat", "duck-control", "voices-only"]):
		await _world(2, GameState.Phase.NIGHT)
		var flow = world.get_node("Системы/Смена дня")
		var record := AudioEffectRecord.new()
		record.format = AudioStreamWAV.FORMAT_16_BITS
		AudioServer.add_bus_effect(0, record)
		var slot := AudioServer.get_bus_effect_count(0) - 1
		GameState.night_beat_day = 2
		var point := Vector3(11.8, .04, -15.2)
		await _set_view(point, flow.bath_door.global_position)
		await get_tree().create_timer(.4).timeout
		flow._wind.stop()
		if run != "voices-only":
			flow._wind.play()
		if run == "duck-control":
			flow._knock.max_distance = .05
		var voices: Array[String] = []
		flow.bath_door.child_entered_tree.connect(func(node: Node): voices.append(str(node.name)))
		record.set_recording_active(true)
		await get_tree().create_timer(.48).timeout
		if run != "wind":
			GameState.night_beat_day = -1
			# Wake the normally event-gated cue, just as a new game-state change would.
			GameState.state_changed.emit()
		var hits: Array[float] = []
		var start := Time.get_ticks_msec()
		var last_pos := 0.0
		var last_playing := false
		var minimum_wind := 0.0
		for i in 190:
			await get_tree().physics_frame
			var t: float = Time.get_ticks_msec() - start
			var pos: float = flow._knock.get_playback_position()
			var playing: bool = flow._knock.playing
			if playing and (not last_playing or pos + .055 < last_pos):
				hits.append(t / 1000.0)
			minimum_wind = minf(minimum_wind, flow._wind.volume_db)
			last_pos = pos
			last_playing = playing
		record.set_recording_active(false)
		var wav := record.get_recording()
		_check(wav != null and wav.data.size() > 44100 and wav.save_to_wav(out.path_join(run)) == OK, "Godot master stereo WAV " + run)
		print("NIGHT_AUDIO ", run, " playing template onsets=", hits, " door_creak_stream=", CURRENT_DAY_FLOW.DOOR_CREAK.get_length(), " knock_stream=", flow._knock.stream.get_length(), " db=", flow._wind.volume_db)
		if run == "night-beat" and not baseline:
			_check(voices == ["BathNightCreak", "BathNightKnock1", "BathNightKnock2"] and hits.is_empty(),
				"creak plus exactly two distinct knocks without restarting their tail")
			var night_db := float(CURRENT_DAY_FLOW.PHASE_WIND_DB[GameState.Phase.NIGHT])
			var expected_duck := night_db - CURRENT_DAY_FLOW.NIGHT_WIND_DUCK_DB
			_check(absf(minimum_wind - expected_duck) < .15 and absf(flow._wind.volume_db - night_db) < .05,
				"wind duck measured %s dB, then restored to %s dB" % [minimum_wind, flow._wind.volume_db])
		AudioServer.remove_bus_effect(0, slot)

	await _world(2, GameState.Phase.DAY)
	var organ = world.get_node("Храм/Мебель/Орган")
	organ.interact(player)
	_check(organ._minigame._active, "organ can open")
	await get_tree().create_timer(.65).timeout
	var pipe: AudioStreamPlayer3D = organ.get_node("PipeSound")
	var was_playing := pipe.playing
	organ._minigame._close(false)
	_check(was_playing and not pipe.playing and not organ._minigame._active and player.can_move, "organ audio plays in minigame and stops on exit")
	await _world(3, GameState.Phase.NIGHT)
	var finale = ArchivedNight3.mount(world)
	await get_tree().process_frame
	var wind: AudioStreamPlayer3D = world.get_node("%Ветер")
	_check(wind.playing, "ambient wind present before finale")
	finale._enter_final_silence()
	_check(not wind.playing and finale.demon_final._available and finale._stage == finale.Stage.FINAL_CONFESSION,
		"after the arena the wind stops before any altar drone")


func _framing(actor: Node, approach: String, pose: int) -> void:
	var eye: Vector3 = actor.sprite.global_position + Vector3.UP * actor.sprite.world_height * actor.sprite.scale.y * .86
	var horn: Vector3 = actor.sprite.global_position + Vector3.UP * actor.sprite.world_height * actor.sprite.scale.y * .978
	var dims := get_viewport().get_visible_rect().size
	var screen_eye := cam.unproject_position(eye) / dims
	var screen_horn := cam.unproject_position(horn) / dims
	print("NIGHT_FRAME ", approach, " pose=", pose, " eye=", screen_eye, " horn=", screen_horn, " behind=", cam.is_position_behind(eye))
	if not baseline:
		_check(not cam.is_position_behind(eye) and Rect2(.17, .12, .66, .57).has_point(screen_eye), approach + " eyes in shot")
		_check(not cam.is_position_behind(horn) and Rect2(.14, .045, .72, .7).has_point(screen_horn), approach + " horns in shot")


func _press_e() -> void:
	var event := InputEventAction.new()
	event.action = &"interact"
	event.pressed = true
	Input.parse_input_event(event)
	await get_tree().process_frame
	await get_tree().physics_frame
	event = InputEventAction.new()
	event.action = &"interact"
	Input.parse_input_event(event)
	await get_tree().process_frame


func _check(success: bool, msg: String) -> void:
	print("NIGHT_CHECK ", "PASS " if success else "FAIL ", msg)
	if not success:
		fails += 1


func _node_state(node: Node, tag: String) -> void:
	var state := await _request("runtime.get_node_state", {"node_path": str(node.get_path())})
	_check(state.has("class"), tag + " Runtime MCP node " + str(state.get("class", "")))


func _shot(tag: String) -> void:
	for i in 3:
		RenderingServer.force_draw(false)
		await get_tree().process_frame
	var file := "user://screenshots/xmas-night-probe-%s-%s.png" % [OS.get_process_id(), tag]
	var shot := await _request("runtime.screenshot", {"image_detail": "full", "image_response_mode": "disk", "save_path": file})
	var ok := shot.has("path")
	if ok:
		ok = DirAccess.copy_absolute(shot.path, out.path_join(tag + ".png")) == OK
		DirAccess.remove_absolute(shot.path)
	else:
		print("NIGHT_SCREENSHOT_DIAGNOSTIC ", tag, " ", shot)
	_check(ok, "Runtime MCP screenshot %s %sx%s" % [tag, shot.get("width", 0), shot.get("height", 0)])


func _connect_mcp() -> WebSocketPeer:
	var server := get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		return null
	var socket := WebSocketPeer.new()
	socket.inbound_buffer_size = 8 * 1024 * 1024
	if socket.connect_to_url("ws://127.0.0.1:%d" % server._transport.get_bound_port()) != OK:
		return null
	for i in 120:
		socket.poll()
		if socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
			socket.send_text(JSON.stringify({"auth": server._transport.get_token()}))
			return socket if (await _receive(socket)).get("authed", false) else null
		if socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	return null


func _request(method: String, params: Dictionary) -> Dictionary:
	wire.send_text(JSON.stringify({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}))
	return (await _receive(wire)).get("result", {})


func _receive(socket: WebSocketPeer) -> Dictionary:
	for i in 150:
		RenderingServer.force_draw(false)
		socket.poll()
		if socket.get_available_packet_count() > 0:
			var response: Variant = JSON.parse_string(socket.get_packet().get_string_from_utf8())
			if response is Dictionary:
				return response
		if socket.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	return {}
