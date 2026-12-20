extends Node
## Deterministic gameplay-camera probe for the optional cemetery visual.
## Run using a graphical Godot build and an isolated Runtime MCP port.

var failures := 0
var world: Node3D
var player: CharacterBody3D
var cam: Camera3D
var angel: Node3D
var wire: WebSocketPeer
var home: Vector3
var target: Vector3
var output: String
var baseline: Transform3D


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Give an output directory as user argument")
		get_tree().quit(2)
		return
	output = args[0]
	get_tree().create_timer(120).timeout.connect(func():get_tree().quit(4))
	GameState.reset_game()
	GameState.day = 0
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = false
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(0)
	world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	player = world.get_node("Игрок") as CharacterBody3D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("CanvasLayer").hide()
	cam = player.get_node("Camera3D") as Camera3D
	cam.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	angel = world.get_node("Старое кладбище/Stone angel at the family plot")
	baseline = angel.global_transform
	target = angel.global_position + Vector3.UP*.85
	home = Vector3(-14,-4.55,-131)
	cam.global_position = home
	cam.look_at(target)
	cam.make_current()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await _frames(3)
	var intro := world.get_node("Дни/День 0/Начальная сцена")
	intro.process_mode = Node.PROCESS_MODE_DISABLED
	intro._ui_layer.hide()
	intro._camera.current = false
	cam.make_current()
	await _frames(5)
	wire = await _connect()
	if not wire:
		push_error("Cemetery probe requires Godot Runtime MCP")
		get_tree().quit(3)
		return

	var physical := world.get_node("Старое кладбище")
	_check(physical.find_children("Plot *","Node3D",true,false).size()==48,"48 graves in six rows")
	_check(physical.find_children("Marker stone collision","StaticBody3D",true,false).size()==49,"grave and family stone collisions")
	_check(angel.find_children("*","CollisionObject3D",true,false).is_empty(),"angel has no collider")
	_check(angel.find_children("*","Light3D",true,false).is_empty(),"angel has no light")

	var memorial := physical.get_node("Memorials -1 41")
	_check(memorial.get_child_count()==9 and memorial.get_node("Plot 1/Hand-painted headstone") is MeshInstance3D,
		"eight imported glTF memorial assemblies plus family monument")
	var torch := world.get_node_or_null("Двор/Ограда")
	_check(torch != null and torch.find_children("*","CollisionShape3D",true,false).size()>0,
		"yard fence still has its independent collision")
	for i in range(1,9):
		var marker := memorial.get_node("Plot %d/Hand-painted headstone" % i) as MeshInstance3D
		var mat := marker.material_override as ShaderMaterial
		_check(marker.mesh.get_surface_count() > 0 and mat != null and mat.get_shader_parameter("source_atlas") is Texture2D
			and mat.get_shader_parameter("relief_map") is Texture2D,
			"plot has imported mesh and actual albedo texture %d" % i)
	await _frames(36)
	_check(angel.visual_pose==0 and not angel._armed,"statue inert before opening church")
	GameState.mark_entered_church()
	await _frames(45)
	_check(angel.visual_pose==0 and angel._armed and angel._has_sight(cam),"first ordinary glance visibly arms statue on Day 0")
	GameState.day = 1
	GameState.state_changed.emit()
	await _frames(105)
	await _shot("pose0")

	var front := cam.global_position.direction_to(target)
	var partial := false
	for degree in range(15,85):
		cam.look_at(cam.global_position+front.rotated(Vector3.UP,deg_to_rad(degree)))
		if not cam.is_position_in_frustum(target) and not angel.is_fully_offscreen(cam):
			partial = true
			break
	_check(partial,"partial edge setup")
	await _frames(38)
	_check(angel.visual_pose==0,"pose stays put when even partly visible")

	var candidate: Vector3 = angel.get_parent_node_3d().to_global(angel._home + angel.OFFSETS[1])
	var found := false
	for k in range(360):
		cam.look_at(cam.global_position + front.rotated(Vector3.UP,deg_to_rad(k)))
		if angel.is_fully_offscreen(cam) and not angel._outside_box(cam,candidate,candidate):
			found = true
			break
	_check(found,"old pose out of frame while future footprint is visible")
	await _frames(35)
	_check(angel.visual_pose==0,"future exposure prevents move")
	cam.look_at(cam.global_position-front)
	await _frames(35)
	_check(angel.visual_pose==1 and angel.last_change_offscreen and angel.is_fully_offscreen(cam),"pose 1 moved only when both footprints are outside view")
	_check(angel.global_position.distance_to(baseline.origin)>1.40,"pose 1 moves by over a meter")
	await _frames(35)
	_check(angel.visual_pose==1,"continued look away never moves again")
	target = angel.global_position+Vector3.UP*.85
	cam.look_at(target)
	await _frames(30)
	await _shot("pose1")
	_check(angel.visual_pose==1 and angel._armed,"reacquisition arms next move, but none while observed")
	front = cam.global_position.direction_to(target)
	cam.look_at(cam.global_position-front)
	await _frames(36)
	_check(angel.visual_pose==2 and angel.last_change_offscreen,"second visible change after a new glance")
	_check(angel.global_position.distance_to(baseline.origin)>2.6,"pose 2 is unmistakably nearer the lane")
	target = angel.global_position+Vector3.UP*.85
	cam.look_at(target)
	await _frames(13)
	await _shot("pose2")

	GameState.has_entered_church = false
	await _frames(15)
	_check(angel.visual_pose==0 and angel.global_transform.is_equal_approx(baseline),"restart returns to original position")
	print("CEMETERY_POSE_RESULT fails=",failures)
	wire.close()
	get_tree().quit(mini(failures,1))


func _frames(count: int) -> void:
	for i in count:
		RenderingServer.force_draw(false)
		await get_tree().process_frame


func _shot(label: String) -> void:
	var a := str(angel.get_path())
	var cam_state := await _rpc("runtime.get_node_state",{"node_path":str(cam.get_path())})
	var angel_state := await _rpc("runtime.get_node_state",{"node_path":a})
	var photo := await _rpc("runtime.screenshot",{"image_response_mode":"disk","save_path":"user://screenshots/cemetery_" + label + ".png"})
	var image := Image.new()
	if photo.has("path") and image.load_png_from_buffer(FileAccess.get_file_as_bytes(photo.path))==OK:
		_check(image.save_png("%s/%s.png"%[output,label])==OK and cam_state.get("class")=="Camera3D" and not angel_state.is_empty(),"real MCP camera, angel state and "+label)
	else:
		_check(false,"MCP screenshot "+label+" returned no image")


func _connect() -> WebSocketPeer:
	var server := get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		return null
	var socket := WebSocketPeer.new()
	socket.inbound_buffer_size = 4*1024*1024
	if socket.connect_to_url("ws://127.0.0.1:%d"%server._transport.get_bound_port())!=OK:
		return null
	for i in 90:
		socket.poll()
		if socket.get_ready_state()==WebSocketPeer.STATE_OPEN:
			socket.send_text(JSON.stringify({"auth":server._transport.get_token()}))
			wire = socket
			var response := await _receive()
			return socket if response.get("authed",false) else null
		await get_tree().process_frame
	return null


func _rpc(method: String,params: Dictionary) -> Dictionary:
	wire.send_text(JSON.stringify({"jsonrpc":"2.0","id":1,"method":method,"params":params}))
	return (await _receive()).get("result",{})


func _receive() -> Dictionary:
	for i in 150:
		RenderingServer.force_draw(false)
		wire.poll()
		if wire.get_available_packet_count():
			var value: Variant = JSON.parse_string(wire.get_packet().get_string_from_utf8())
			return value if value is Dictionary else {}
		await get_tree().process_frame
	return {}


func _check(ok: bool,label: String) -> void:
	print("CEMETERY_TEST ", "ok " if ok else "FAIL ",label)
	if not ok:
		failures += 1
