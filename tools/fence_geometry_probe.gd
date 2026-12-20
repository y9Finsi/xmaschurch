extends Node
var failures := 0
var world: Node3D
var wire: WebSocketPeer
var player: CharacterBody3D
var cam: Camera3D
var evidence: String

func _ready() -> void:
	evidence = OS.get_cmdline_user_args()[0]
	get_tree().create_timer(110).timeout.connect(func(): get_tree().quit(4))
	GameState.reset_game()
	GameState.skip_day_spawn = true
	world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	player = world.get_node("Игрок") as CharacterBody3D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("CanvasLayer").hide()
	cam = player.get_node("Camera3D") as Camera3D
	cam.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	await _frames(3)
	var intro := world.get_node("Дни/День 0/Начальная сцена")
	intro.process_mode = Node.PROCESS_MODE_DISABLED
	intro._ui_layer.hide()
	intro._camera.current = false
	cam.make_current()
	_move(Vector3(0,1.54,32.7),Vector3(0,1.26,25.7))
	await _frames(12)
	wire=await _connect()
	if not wire:
		get_tree().quit(3)
		return

	var fence := world.get_node("Двор/Ограда")
	var solid := fence.get_node("Colliders") as StaticBody3D
	var iron := fence.get_node("Ironwork")
	_check(fence.get_node("Walls").get_child_count()==1, "no duplicate legacy fence render meshes")
	var bars := 0
	var opaque_surfaces := 0
	var opaque := true
	var supported_bay_count := 0
	for visual: MultiMeshInstance3D in iron.get_children():
		var cluster := visual.multimesh
		var mesh := cluster.mesh
		if mesh.get_aabb().size.z >= .99:
			opaque_surfaces += mesh.get_surface_count()
		for i in mesh.get_surface_count():
			var mat := mesh.surface_get_material(i)
			opaque = opaque and _is_opaque_baked_finish(mat)
		for j in cluster.instance_count:
			var xf := cluster.get_instance_transform(j)
			var thickness := xf.basis.z.length()
			if thickness < .2:
				bars += 1
				var verts := mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array
				_check(verts.size()>90 and mesh.get_aabb().size.z>=.99, "volumetric rail or gate %d"%bars)
			elif thickness < .50:
				supported_bay_count += 1
				_check(xf.origin.y < -.04, "stone foot starts below ground %d"%supported_bay_count)
	_check(opaque and opaque_surfaces>0 and bars==73, "73 real opaque rail/gate instances share authored textured meshes")
	_check(supported_bay_count==72, "continuous masonry base through every bay including the repair")
	_check(solid.get_child_count()==8, "all old boundaries remain")
	var a := solid.get_node("Col_FrontL") as CollisionShape3D
	var b := solid.get_node("Col_FrontR") as CollisionShape3D
	var clear_x0 := a.position.x+(a.shape as BoxShape3D).size.x*.5
	var clear_x1 := b.position.x-(b.shape as BoxShape3D).size.x*.5
	_check(is_equal_approx(clear_x0,-1.0) and is_equal_approx(clear_x1,1.0),"actual front opening remains x=-1/+1")
	var found_entries := 0
	for cluster_node: MultiMeshInstance3D in iron.get_children():
		for j in cluster_node.multimesh.instance_count:
			var xf := cluster_node.multimesh.get_instance_transform(j)
			if is_equal_approx(xf.origin.z,28.0) and is_equal_approx(absf(xf.origin.x),1.34):
				if is_equal_approx(absf(xf.origin.x)-xf.basis.x.length()*.5,1.0):
					found_entries += 1
	_check(found_entries==2,"entry stone cheeks match aperture to millimeter")
	_check(_ray(Vector3(0,.65,29.25),Vector3(0,.65,26.7)).is_empty(),"new game centered entrance clear")
	var player_shape := CapsuleShape3D.new()
	player_shape.height=1.55
	player_shape.radius=.28
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape=player_shape
	q.collision_mask=1
	q.transform=Transform3D(Basis.IDENTITY,Vector3(0,.84,29.25))
	q.motion=Vector3(0,0,-2.55)
	var motion := cam.get_world_3d().direct_space_state.cast_motion(q)
	_check(motion.size()==2 and is_equal_approx(motion[0],1),"player-sized entrance crossing clear")
	for test in [
		[Vector3(-2,.65,29),Vector3(-2,.65,27)],
		[Vector3(2,.65,29),Vector3(2,.65,27)],
		[Vector3(-19,.65,-25),Vector3(-21,.65,-25)],
		[Vector3(23,.65,-24),Vector3(25,.65,-24)],
		[Vector3(10,.65,-29),Vector3(10,.65,-31)],
		[Vector3(23,.65,16),Vector3(25,.65,16)],
	]:
		_check(_ray(test[0],test[1]).get("collider")==solid, "fence collision where modeled run is visible: %s" %str(test[0]))
	await _shot("entry_open")
	GameState.mark_entered_church()
	await _frames(10)
	_check(_ray(Vector3(0,.65,29.25),Vector3(0,.65,26.7)).get("collider")==fence.get_node("GatePassage/Snowdrift"),"snowdrift still blocks after arrival")
	GameState.day=1
	GameState.phase=GameState.Phase.DAY
	GameState._load_tasks_for_day(1)
	world.get_node("Окружение/Небо и туман")._last=Vector4i(-1,-1,-1,-1)
	GameState.state_changed.emit()
	await _frames(30)
	await _shot("entry_closed")
	_move(Vector3(20.40,1.51,14.7),Vector3(24.02,.88,16.0))
	await _frames(14)
	var broken := fence.get_node("Walls/RepairBay/Broken") as Node3D
	var fixed := fence.get_node("Walls/RepairBay/Fixed") as Node3D
	var repair := fence.get_node("FenceRepair") as StaticBody3D
	_check(fixed.visible and not broken.visible and fixed.get_child_count()==1 and repair.collision_layer==0,
		"Day 1 already has the intact panel without a repair interaction")
	repair.hold_interact()
	await _frames(16)
	_check(fixed.visible and not broken.visible and fixed.get_child_count()==1 and repair.collision_layer==0,
		"legacy action leaves intact panel without recording a fake repair")
	_check(not GameState.completed_repairs.has("fix_fence"), "no fake repair state")
	_check(_ray(Vector3(23,.65,16),Vector3(25,.65,16)).get("collider")==solid,"same east blocking geometry on Day 1")
	await _shot("east_fixed")
	_move(Vector3(-13.1,1.56,-3.5),Vector3(-17.9,.63,-10.3))
	await _frames(12)
	await _shot("west_cemetery")
	print("FENCE_REPEAT_RESULT fails=",failures)
	wire.close()
	get_tree().quit(mini(failures,1))

func _is_opaque_baked_finish(mat: Material) -> bool:
	if mat is BaseMaterial3D:
		return mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and mat.albedo_texture != null
	return mat is ShaderMaterial and mat.shader == preload("res://assets/shaders/yard_atlas_finish.gdshader") \
		and not mat.shader.code.contains("ALPHA") and mat.get_shader_parameter("source_atlas") is Texture2D \
		and mat.get_shader_parameter("relief_map") is Texture2D


func _move(from: Vector3,to: Vector3) -> void:
	cam.global_position=from
	cam.look_at(to)
	cam.make_current()

func _ray(a: Vector3,b: Vector3) -> Dictionary:
	return cam.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a,b,1))

func _check(ok: bool,label: String) -> void:
	if not ok:
		failures+=1
	print("FENCE_MCP ","OK " if ok else "FAIL ",label)

func _shot(label: String) -> void:
	wire.send_text(JSON.stringify({"jsonrpc":"2.0","id":4,"method":"runtime.get_node_state","params":{"node_path":str(cam.get_path())}}))
	var cam_state: Dictionary=(await _receive()).get("result",{})
	wire.send_text(JSON.stringify({"jsonrpc":"2.0","id":5,"method":"runtime.screenshot","params":{"image_response_mode":"disk","save_path":"user://screenshots/fence_" + label + ".png"}}))
	var photo: Dictionary=(await _receive()).get("result",{})
	var img:=Image.new()
	var ok: bool=photo.has("path") and img.load_png_from_buffer(FileAccess.get_file_as_bytes(photo.path))==OK
	_check(ok and cam_state.get("class")=="Camera3D" and img.save_png("%s/%s.png"%[evidence,label])==OK,"MCP actual camera/render: "+label)


func _frames(count: int) -> void:
	for i in count:
		RenderingServer.force_draw(false)
		await get_tree().process_frame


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


func _receive() -> Dictionary:
	for i in 150:
		RenderingServer.force_draw(false)
		wire.poll()
		if wire.get_available_packet_count():
			var value: Variant = JSON.parse_string(wire.get_packet().get_string_from_utf8())
			return value if value is Dictionary else {}
		await get_tree().process_frame
	return {}


