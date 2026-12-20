extends Node3D
var camera: Camera3D
var apt: Node3D
var wire: WebSocketPeer
var evidence: String
var errors := 0

func _ready() -> void:
	evidence = OS.get_cmdline_user_args()[0]
	get_tree().create_timer(80).timeout.connect(func() -> void: get_tree().quit(5))
	apt = (load("res://scenes/dreams/dream_1/apartment.tscn") as PackedScene).instantiate()
	add_child(apt)
	camera = Camera3D.new()
	camera.name = "PlaytestCamera"
	camera.fov = 66.0
	camera.near = .05
	add_child(camera)
	camera.make_current()
	var world := WorldEnvironment.new()
	world.environment = Environment.new()
	world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world.environment.ambient_light_color = Color("#768095")
	world.environment.ambient_light_energy = .3
	add_child(world)
	camera.global_transform = apt.get_node("SofaView").global_transform
	await _frames(12)
	wire = await _connect()
	if wire == null:
		push_error("Runtime MCP auth failed")
		get_tree().quit(3)
		return
	_check(camera.is_position_in_frustum(Vector3(-.51,.85,-1.47)), "CRT is in seated field of view")
	_check(camera.is_position_in_frustum(Vector3(.73,.60,-.25)), "playing child is in seated field of view")
	await _shot("01_sofa")
	var move: Tween = apt.play_wife_entrance()
	await move.finished
	_check(apt.get_node("Family/Wife").position.distance_to(Vector3(1.28,0,-.25)) < .04, "wife walks to exact stop")
	_aim(camera.position, apt.get_node("WifeLook").global_position)
	_check(camera.is_position_in_frustum(Vector3(1.28,1.48,-.25)), "wife's face is in seated frame at stop")
	apt.wife_gesture()
	await get_tree().create_timer(.43).timeout
	await _shot("02_wife")
	var stand: Vector3 = apt.get_node("StandPoint").position
	_check(_ray(stand + Vector3(0,.25,0),stand + Vector3(0,-.20,0)).get("collider")==apt.get_node("FloorMain"),"StandPoint has solid feet floor")
	_check(_walk_segment(stand,Vector3(.12,.035,-1.10)), "player capsule clear from couch north")
	_check(_walk_segment(Vector3(.12,.035,-1.10), Vector3(3.28,.035,-1.1)), "player capsule passes living room opening")
	_check(_walk_segment(Vector3(3.28,.035,-1.10), Vector3(3.28,.035,1.3)), "player capsule walks hallway")
	_check(_ray(Vector3(3.30,1.56,-1.01), Vector3(3.94,.91,-.36)).get("collider")==apt.get_node("Cash"),"cash ray hits pickup over cabinet")
	_check(_ray(Vector3(3.38,1.55,.35), Vector3(3.38,1.15,1.92)).get("collider")==apt.get_node("ExitDoor"),"separate exit door ray")
	_aim(Vector3(3.12,1.48,-1.1),Vector3(3.83,1.05,.59))
	await _frames(7)
	await _shot("03_cash")
	apt.process_mode = Node.PROCESS_MODE_DISABLED
	apt.hide()
	var trio: Node3D = (load("res://scenes/dreams/dream_1/companions.tscn") as PackedScene).instantiate()
	add_child(trio)
	trio.position = Vector3(9,0,7)
	var fallback := BoxMesh.new()
	fallback.size=Vector3(.23,3,8)
	var wall := MeshInstance3D.new()
	wall.mesh=fallback
	add_child(wall)
	wall.position=Vector3(8.47,1.48,7)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size=Vector2(9,8)
	ground.mesh=plane
	add_child(ground)
	ground.position=Vector3(12,0,7)
	var light := OmniLight3D.new()
	light.light_color=Color("#7897bf")
	light.omni_range=8.0
	light.light_energy=2
	add_child(light)
	light.position=Vector3(11.86,2.6,7.6)
	_aim(Vector3(12.7,1.59,7.25),Vector3(9.0,.96,7.0))
	trio.play_invitation()
	await _frames(18)
	_check(trio.get_child_count()==3,"three distinct companions loaded")
	await _shot("04_companions")
	print("APARTMENT_MCP_DONE errors=",errors)
	get_tree().quit(0 if errors==0 else 1)

func _aim(from: Vector3, target: Vector3) -> void:
	camera.position = from
	camera.look_at(target,Vector3.UP)

func _walk_segment(from: Vector3, to: Vector3) -> bool:
	var shape := CapsuleShape3D.new()
	shape.height=1.75
	shape.radius=.32
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape=shape
	query.collision_mask=1
	query.transform=Transform3D(Basis.IDENTITY,from + Vector3(0,.882,0))
	query.motion=to-from
	var result := get_world_3d().direct_space_state.cast_motion(query)
	return result.size() == 2 and result[0] >= .99

func _ray(from:Vector3,to:Vector3) -> Dictionary:
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from,to,3))

func _frames(count: int) -> void:
	for i in count:
		RenderingServer.force_draw(false)
		await get_tree().process_frame

func _connect() -> WebSocketPeer:
	var server := get_node_or_null("/root/MCPRuntimeServer")
	if not server or not server._transport:
		return null
	var socket := WebSocketPeer.new()
	socket.inbound_buffer_size = 8*1024*1024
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

func _receive() -> Dictionary:
	for i in 150:
		RenderingServer.force_draw(false)
		wire.poll()
		if wire.get_available_packet_count():
			var value: Variant = JSON.parse_string(wire.get_packet().get_string_from_utf8())
			return value if value is Dictionary else {}
		await get_tree().process_frame
	return {}

func _shot(label: String) -> void:
	wire.send_text(JSON.stringify({"jsonrpc":"2.0","id":4,"method":"runtime.get_node_state","params":{"node_path":str(camera.get_path())}}))
	var cam_state: Dictionary=(await _receive()).get("result",{})
	wire.send_text(JSON.stringify({"jsonrpc":"2.0","id":5,"method":"runtime.screenshot","params":{"image_detail":"mid"}}))
	var photo: Dictionary=(await _receive()).get("result",{})
	var img:=Image.new()
	var ok: bool=photo.has("image_base64") and img.load_png_from_buffer(Marshalls.base64_to_raw(photo.image_base64))==OK
	_check(ok and cam_state.get("class")=="Camera3D" and img.save_png("%s/%s.png"%[evidence,label])==OK, "MCP camera render "+label)

func _check(ok: bool, label: String) -> void:
	if not ok: errors+=1
	print("APT_MCP ","PASS " if ok else "FAIL ",label)
