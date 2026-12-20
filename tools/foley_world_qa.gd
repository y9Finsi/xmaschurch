extends Node

const AUDIO := "res://assets/audio/foley_b/"
var checks := 0
var fails := 0
var world: Node3D
var player: CharacterBody3D
var wire: WebSocketPeer

func _ready() -> void:
	get_tree().create_timer(32.0).timeout.connect(func(): get_tree().quit(9))
	var mcp := OS.get_cmdline_user_args().has("mcp")
	if mcp:
		wire = await _connect_mcp()
		_check(wire != null, "real Godot Runtime MCP websocket")
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(1)
	world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	player = world.get_node("%Игрок")
	player.phase_thoughts_enabled = false
	await _frames(9)
	await _feet()
	await _door()
	await _wolf()
	await _bell()
	await _stove()
	for n in ["wind_forest", "wind_gust", "wash_loop", "stove_bed"]:
		var stream := load(AUDIO+n+".ogg") as AudioStreamOggVorbis
		_check(stream.loop and stream.get_length() >= 3.5, "imported recorded loop " + n)
	var wind := world.get_node("%Ветер") as AudioStreamPlayer3D
	_check(wind.playing and wind.stream.resource_path.ends_with("wind_forest.ogg"), "actual world uses recorded wind")
	await _playtest_balance(wind)
	if wire:
		await _mcp_node(wind)
		wire.close()
	print("FOLEY_RESULT checks=",checks," fails=",fails)
	get_tree().quit(int(fails > 0))

func _feet() -> void:
	for item in [["snow",Vector3(0,-.16,23.0)],["wood",Vector3(11.3,.032,-4.72)],["stone",Vector3(0,.026,9.22)]]:
		_place(item[1])
		player.rotation.y = 0.0
		var step := player._step_player as AudioStreamPlayer3D
		await _frames(4)
		Input.action_press("move_forward")
		await _frames(21)
		Input.action_release("move_forward")
		_check(step.stream != null and step.stream.resource_path.get_file().begins_with("step_"+item[0]+"_"),
			"walking input selects "+item[0]+" stream")
		if item[0]=="snow" and wire:
			await _mcp_node(step)
		var seen := {}
		var previous := ""
		var ok := true
		for i in 24:
			player._play_ground_step()
			var s := step.stream.resource_path.get_file()
			ok = ok and s != previous
			seen[s] = true
			previous = s
		_check(ok and seen.size() >= 3, "no adjacent repeats and at least three real clips "+item[0])

func _door() -> void:
	var door := world.get_node("Храм/Здание/Structure/Doors/MainDoor")
	door.set_open_immediate(false)
	_place(Vector3(.23,.03,12.74))
	player.rotation.y=0.0
	await _frames(9)
	player.raycast.force_raycast_update()
	var collider := player.raycast.get_collider() as Node
	_check(collider != null and door.is_ancestor_of(collider), "E aimed at the physical temple leaf")
	Input.action_press("interact")
	await _frames(3)
	Input.action_release("interact")
	var snd := door._audio as AudioStreamPlayer3D
	_check(door.is_open and snd.playing and snd.stream.resource_path.get_file()=="door_temple_open.ogg", "E plays a recorded heavy door, from hinge")
	if wire:
		await _mcp_node(snd)
	await _frames(10)

func _wolf() -> void:
	var yard := world.get_node("События двора")
	_place(Vector3(-5,-.16,23.0))
	await _frames(8)
	var wolves := []
	for node in yard.get_children():
		if node is AudioStreamPlayer3D and node.stream and node.stream.resource_path.ends_with("forest_wolf.ogg"):
			wolves.append(node)
	_check(yard._wolf_played and wolves.size()==1, "exactly one far field recording on quiet Day 1 forecourt")
	if wolves.size()==1:
		var wolf := wolves[0] as AudioStreamPlayer3D
		_check(wolf.global_position.distance_to(player.global_position)>15.0 and wolf.volume_db <= -20.0,
			"wolf localized well beyond player at low gain")
	_place(Vector3(-4,-.16,24.0))
	await _frames(8)
	var count := 0
	for node in yard.get_children():
		if node is AudioStreamPlayer3D and node.stream and node.stream.resource_path.ends_with("forest_wolf.ogg"):
			count+=1
	_check(count==1, "no second wolf on revisit while first still plays")

func _bell() -> void:
	var flow := world.get_node("Системы/Смена дня")
	flow._play_tower_bell()
	var bell := flow.get_node_or_null("EveningTowerBell") as AudioStreamPlayer3D
	_check(bell != null and bell.playing and bell.global_position.y > 10.0 and bell.stream.resource_path.ends_with("bell_single.ogg"),
		"bell is a single recorded source in the bell tower")
	if wire and bell:
		await _mcp_node(bell)

func _stove() -> void:
	var stove := world.get_node("Двор/Баня/SteamInteract")
	var wash := world.get_node("Двор/Баня/WashInteract")
	_check(stove._stove == null, "no campfire voice active outside the room")
	_place(stove.global_position + Vector3(0,-1.0,.5))
	await _frames(9)
	var bed := stove._stove as AudioStreamPlayer3D
	_check(bed != null and bed.playing and bed.stream.resource_path.ends_with("stove_bed.ogg"), "near stove plays live sampled fire bed")
	wash.begin_hold()
	var shower := wash._water as AudioStreamPlayer3D
	_check(shower != null and shower.playing and shower.stream.resource_path.ends_with("wash_loop.ogg"), "hold arms actual shower recording")
	wash.end_hold()
	_check(wash._water == null and not shower.playing, "releasing the input stops shower immediately")
	if bed:
		wash._set_stove_quiet(true)
		_check(is_equal_approx(bed.volume_db,-43.), "decision ducks stove")
		wash._set_stove_quiet(false)
		_check(is_equal_approx(bed.volume_db,-16.), "decision restores stove")
		if wire:
			await _mcp_node(bed)
		_place(Vector3(2,-.17,20))
		await _frames(6)
		_check(not bed.playing, "stove remains silent outside")
		_place(stove.global_position + Vector3(0,-1.0,.5))
		await _frames(6)
		_check(stove._stove==bed and bed.playing, "reuses the same stove event on re-entry")

func _place(to: Vector3) -> void:
	player.global_position = to
	player.velocity = Vector3.ZERO
	player.get_node("Head").rotation.x = 0
	player.reset_physics_interpolation()

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _check(ok: bool, msg: String) -> void:
	checks += 1
	print("FOLEY ", "OK " if ok else "FAIL ", msg)
	if not ok:
		fails += 1

func _mcp_node(node: Node) -> void:
	var state := await _request(wire, "runtime.get_node_state", {"node_path":str(node.get_path())})
	_check(state.get("class")=="AudioStreamPlayer3D", "MCP actual AudioStreamPlayer3D " + node.name)

func _connect_mcp() -> WebSocketPeer:
	# Authenticate only to this test run's own local runtime; no token is logged.
	var server := get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		return null
	for i in 120:
		if server._transport.get_bound_port() > 0:
			break
		await get_tree().process_frame
	if server._transport.get_bound_port() < 1:
		return null
	var wire := WebSocketPeer.new()
	wire.inbound_buffer_size = 4 * 1024 * 1024
	if wire.connect_to_url("ws://127.0.0.1:%d" % server._transport.get_bound_port()) != OK:
		return null
	for i in 90:
		wire.poll()
		if wire.get_ready_state() == WebSocketPeer.STATE_OPEN:
			wire.send_text(JSON.stringify({"auth": server._transport.get_token()}))
			var response := await _receive(wire)
			return wire if response.get("authed", false) else null
		if wire.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	return null


func _request(wire: WebSocketPeer, method: String, params: Dictionary) -> Dictionary:
	wire.send_text(JSON.stringify({"jsonrpc": "2.0", "id": 1, "method": method, "params": params}))
	return (await _receive(wire)).get("result", {})


func _receive(wire: WebSocketPeer) -> Dictionary:
	for i in 150:
		RenderingServer.force_draw(false)
		wire.poll()
		if wire.get_available_packet_count() > 0:
			var res: Variant = JSON.parse_string(wire.get_packet().get_string_from_utf8())
			if res is Dictionary:
				return res
		if wire.get_ready_state() == WebSocketPeer.STATE_CLOSED:
			break
		await get_tree().process_frame
	return {}


func _playtest_balance(wind: AudioStreamPlayer3D) -> void:
	var flow := world.get_node("Системы/Смена дня")
	for item in [[GameState.Phase.DAY, -23.0], [GameState.Phase.EVENING, -21.0], [GameState.Phase.NIGHT, -17.0]]:
		flow._apply_phase_visuals(item[0], true)
		_check(is_equal_approx(wind.volume_db, item[1]), "exterior gain in phase " + str(item[0]))
	var confessional := world.get_node("%Аналой")
	confessional._current = confessional.confessions[0]
	assert(not confessional._current.bless_fails)
	confessional._bless_progress = .99
	Input.action_press("interact")
	confessional._update_bless(.07)
	Input.action_release("interact")
	var gesture: AudioStreamPlayer3D
	for child in confessional._cam.get_children():
		if child is AudioStreamPlayer3D and child.stream and child.stream.resource_path.ends_with("/blessing_fabric.ogg"):
			gesture = child
	_check(gesture != null and gesture.playing and gesture.stream.get_length() < .5, "successful blessing plays the dedicated short fabric gesture")
	if wire and gesture:
		await _mcp_node(gesture)
