extends Node

const ArchivedNight3 := preload("res://tools/archived_night3_fixture.gd")
## Isolated playback provenance and mixed-master checks. No microphone required.

const AUDIO := "res://assets/audio/story_a/"
const BREATH := preload("res://scenes/events/day_00/cold_start_breath_audio.gd")
const DRONE := preload("res://scenes/events/day_00/cold_start_drone.gd")
var _dir := ""
var _world: Node3D
var _player: CharacterBody3D
var _record: AudioEffectRecord
var _record_slot := -1
var _fails := 0
var _checks := 0
var _socket: WebSocketPeer
var _request_id := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not DirAccess.dir_exists_absolute(args[0]):
		get_tree().quit(3)
		return
	_dir = args[0]
	get_tree().create_timer(95.0).timeout.connect(func(): get_tree().quit(5))
	_socket = await _connect_mcp()
	_check(_socket != null, "Runtime MCP WebSocket connected")
	await _intro()
	await _threshold()
	await _organ()
	await _dreams()
	await _archived_finale()
	await _endings()
	if _socket != null:
		_socket.close()
	print("STORY_AUDIO_RESULT checks=", _checks, " failures=", _fails)
	get_tree().quit(mini(_fails, 1))


func _intro() -> void:
	var breath := BREATH.new()
	var title := DRONE.new()
	breath.name = "ColdStartBreath"
	title.name = "ColdStartDrone"
	add_child(breath)
	add_child(title)
	_check(not title.playing and not title.is_processing(), "no silent background title stream")
	_begin()
	breath.start()
	breath.set_levels(.55, .5, 62)
	_check(breath.playing and breath._heart.playing and breath.stream is AudioStreamOggVorbis and breath._heart.stream is AudioStreamWAV, "body uses actual breath WAV loop and a sampled paired heart beat")
	await _mcp_node(breath._heart, "sampled body pulse")
	var interval: float = breath._next_beat.wait_time
	_check(absf(interval - 60.0 / 62.0) < 0.003 and is_equal_approx(breath._heart.pitch_scale, 1.0), "BPM changes spacing but not pitch")
	await get_tree().create_timer(2.8).timeout
	breath.silence()
	_check(not breath.playing and not breath._heart.playing and breath._next_beat.is_stopped(), "intro body audio stops with the scene")
	title.level = 1.0
	await _mcp_node(title, "authored title bed")
	await get_tree().create_timer(1.43).timeout
	title.level = 0.0
	_check(not title.playing, "title stops explicitly at level zero")
	await _finish_record("intro_body_title")
	breath.queue_free()
	title.queue_free()


func _threshold() -> void:
	await _new_world(0, GameState.Phase.EVENING)
	var sequence := _world.get_node("Дни/День 0/Вступление")
	var chord := sequence.get_node("ChordDrone") as AudioStreamPlayer
	_check(chord.stream.resource_path.ends_with("threshold_chord.ogg"), "first doorway sequence uses a different authored cue")
	_begin()
	sequence.call("_play_chord")
	await get_tree().create_timer(.7).timeout
	_check(chord.playing, "passing the threshold can start the prerecorded cue")
	await get_tree().create_timer(2.38).timeout
	_check(not chord.playing, "threshold cue stops after its authored fade")
	await _finish_record("threshold")


func _organ() -> void:
	await _new_world(2, GameState.Phase.DAY)
	var organ = _world.get_node("Храм/Мебель/Орган")
	var pipe: AudioStreamPlayer3D = organ.get_node("PipeSound")
	_player.global_position = organ.global_position + Vector3(.15, .05, 1.10)
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	_player.get_node("Head/PlayerPhantomCamera").teleport_position()
	_begin()
	organ.interact(_player)
	await get_tree().create_timer(.67).timeout
	var game = organ._minigame
	var was_playing: bool = pipe.playing
	_check(game._active and was_playing and pipe.stream.resource_path.begins_with(AUDIO + "organ_reg_1_"), "normal opening plays recorded guides through world pipes")
	await _mcp_node(pipe, "organ pipes in nave")
	game._close(false)
	_check(not pipe.playing and _player.can_move, "cancelling stops pipes and returns player input")
	await get_tree().create_timer(.56).timeout
	await _finish_record("organ_in_nave")
	# A direct cue sampler uses the actual world 3D emitter and the real player.
	_begin()
	var seen: Dictionary = {}
	for register in range(3):
		game._round_index = register
		for note in range(4):
			game._play_pipe(note, true)
			seen[pipe.stream.resource_path] = true
			_check(pipe.stream.get_length() >= .43 and pipe.pitch_scale == 1.0,
				"guide file register %s note %s" % [register + 1, note + 1])
			await get_tree().create_timer(.48).timeout
	game._play_pipe(1, false, true)
	_check(pipe.stream.resource_path.ends_with("organ_missed.wav"), "wrong key uses recorded detuned chord")
	await get_tree().create_timer(.65).timeout
	game._play_dissonance_sting()
	_check(pipe.stream.resource_path.ends_with("organ_dissonance.wav"), "final chord uses recorded layered pipes")
	await get_tree().create_timer(1.63).timeout
	_check(seen.size() == 12, "three sets of four actual recorded guides")
	await _finish_record("organ_three_registers")


func _dreams() -> void:
	await _drop_world()
	for d in [0, 1, 2]:
		var dream: Node = (load("res://scenes/dreams/dream_%d.tscn" % d) as PackedScene).instantiate()
		GameState.reset_game()
		GameState.day = d
		GameState.phase = GameState.Phase.NIGHT
		GameState.skip_day_spawn = true
		if d == 0:
			dream.debug_start = 3 # Isolated audio fixture, using the existing clearing debug entry.
		_begin()
		add_child(dream)
		if d == 0:
			await get_tree().process_frame
			var tree: Node = dream.get_node_or_null(^"TreeInteract")
			_check(is_instance_valid(tree), "Dream 0 has the authored tree")
			if is_instance_valid(tree):
				dream._axe.interact(dream._player)
				for hit in tree.chops_required:
					tree.interact(dream._player)
					await get_tree().create_timer(.49).timeout
				var deadline := get_tree().create_timer(18.0, false)
				var drone: AudioStreamPlayer
				while not is_instance_valid(drone) and deadline.time_left > 0.0:
					await get_tree().process_frame
					drone = tree.get_node_or_null(^"UnderTree") as AudioStreamPlayer
				_check(is_instance_valid(drone) and drone.playing and (drone.stream as AudioStreamOggVorbis).loop,
						"Dream 0 chopped tree starts the pinned score")
		elif d == 1:
			await get_tree().create_timer(2.0).timeout
			var ambient := dream.find_child("RedRoomMemory", true, false) as AudioStreamPlayer
			_check(ambient != null and ambient.playing and (ambient.stream as AudioStreamOggVorbis).loop and ambient.stream.resource_path.is_empty(),
					"Dream 1 phone room uses a private looping copy")
		else:
			await get_tree().create_timer(5.6).timeout
			var ambient := dream.find_child("RedRoomIntrusion", true, false) as AudioStreamPlayer
			_check(ambient != null and ambient.playing and (ambient.stream as AudioStreamOggVorbis).loop,
					"Dream 2 direct Red Room plays the intrusion loop")
		await _finish_record("dream_%d" % d)
		dream.queue_free()
		await get_tree().process_frame


func _archived_finale() -> void:
	await _new_world(3, GameState.Phase.NIGHT)
	var finale = ArchivedNight3.mount(_world)
	await get_tree().process_frame
	var actor: Node3D = finale.demon_final
	var door := _world.get_node("Храм/Здание/Structure/Doors/MainDoor") as Node3D
	var wind := _world.get_node("%Ветер") as AudioStreamPlayer3D
	_player.global_position = actor.global_position + Vector3(.0,.02,2.14)
	_player.reset_physics_interpolation()
	_player.get_node("Head/PlayerPhantomCamera").teleport_position()
	await get_tree().physics_frame
	_begin()
	for c in finale._candles:
		finale._on_candle_lit(c)
		await get_tree().create_timer(.16).timeout
	var impact := finale.get_node_or_null("AltarDoorHit") as AudioStreamPlayer3D
	_check(impact and impact.global_position.distance_to(door.global_position + Vector3.UP * .95) < .03, "third match triggers rock-solid spatial door hit on entrance")
	if impact:
		await _mcp_node(impact, "impact localized at the actual church entrance")
	await get_tree().create_timer(1.07).timeout
	finale._enter_final_silence()
	_check(not wind.playing and actor._available and actor.get_node_or_null("AltarThinking") == null, "fight to altar silence, no preemptive music")
	await get_tree().create_timer(.93).timeout
	actor.interact(_player)
	var score := actor.get_node_or_null("AltarThinking") as AudioStreamPlayer
	_check(score != null and score.playing and score.stream.resource_path.ends_with("altar_thinking.wav"), "demon first cue starts on approach only")
	if score:
		await _mcp_node(score, "actor cue after the pause")
	await get_tree().create_timer(2.4).timeout
	await _finish_record("archived_night_three_entrance_altar")
	await _drop_world()


func _endings() -> void:
	var expected := {"angel": "memory", "demon": "image", "bad": "ghosts"}
	for id: String in ["angel", "demon", "bad"]:
		GameState.last_ending = id
		var panel: Node = (load("res://scenes/ui/ending_screen.tscn") as PackedScene).instantiate()
		_begin()
		add_child(panel)
		_check(panel.get_node_or_null("EndingMusic") == null, id + " room cue precedes music")
		await get_tree().create_timer(2.7).timeout
		var tune := panel.get_node_or_null("EndingMusic") as AudioStreamPlayer
		_check(tune != null and tune.playing and tune.stream.resource_path.ends_with("ending_" + expected[id] + ".ogg"), id + " has distinct delayed score")
		if tune:
			await _mcp_node(tune, "ending " + id)
		await get_tree().create_timer(1.8).timeout
		await _finish_record("end_" + id)
		panel.queue_free()
		await get_tree().process_frame


func _new_world(day: int, phase: int) -> void:
	await _drop_world()
	GameState.reset_game()
	GameState.day = day
	GameState.phase = phase
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(day)
	_world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Игрок") as CharacterBody3D
	await get_tree().process_frame


func _drop_world() -> void:
	if is_instance_valid(_world):
		_world.queue_free()
		await get_tree().process_frame


func _begin() -> void:
	_record = AudioEffectRecord.new()
	_record.format = AudioStreamWAV.FORMAT_16_BITS
	AudioServer.add_bus_effect(0, _record)
	_record_slot = AudioServer.get_bus_effect_count(0) - 1
	_record.set_recording_active(true)


func _finish_record(name: String) -> void:
	await get_tree().process_frame
	_record.set_recording_active(false)
	var clip := _record.get_recording()
	_check(clip != null and clip.stereo and clip.get_length() >= 1.0 and clip.save_to_wav(_dir.path_join(name)) == OK,
		"recorded Master " + name)
	AudioServer.remove_bus_effect(0, _record_slot)
	_record = null
	await get_tree().process_frame


func _connect_mcp() -> WebSocketPeer:
	var server := get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		return null
	var wire := WebSocketPeer.new()
	if wire.connect_to_url("ws://127.0.0.1:%d" % server._transport.get_bound_port()) != OK:
		return null
	for frame in 110:
		wire.poll()
		if wire.get_ready_state() == WebSocketPeer.STATE_OPEN:
			wire.send_text(JSON.stringify({"auth": server._transport.get_token()}))
			for auth_frame in 120:
				wire.poll()
				if wire.get_available_packet_count() > 0:
					var hello: Variant = JSON.parse_string(wire.get_packet().get_string_from_utf8())
					return wire if hello is Dictionary and hello.get("authed", false) else null
				await get_tree().process_frame
			return null
		await get_tree().process_frame
	return null


func _mcp_node(node: Node, label: String) -> void:
	if not _socket:
		return
	_request_id += 1
	_socket.send_text(JSON.stringify({"jsonrpc": "2.0", "id": _request_id, "method": "runtime.get_node_state", "params": {"node_path": str(node.get_path())}}))
	for frame in 110:
		_socket.poll()
		while _socket.get_available_packet_count() > 0:
			var reply = JSON.parse_string(_socket.get_packet().get_string_from_utf8())
			if reply is Dictionary and reply.get("id") == _request_id:
				var result: Dictionary = reply.get("result", {})
				_check(result.has("class"), "runtime.get_node_state: %s (%s)" % [label, result.get("class", "missing")])
				return
		await get_tree().process_frame
	_check(false, "runtime MCP timed out for " + label)


func _check(ok: bool, message: String) -> void:
	_checks += 1
	print("STORY_AUDIO ", "PASS " if ok else "FAIL ", message)
	_fails += int(not ok)
