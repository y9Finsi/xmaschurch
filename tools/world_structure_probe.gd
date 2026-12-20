extends Node

var world: Node3D
var player: CharacterBody3D
var space: PhysicsDirectSpaceState3D
var capsule: CapsuleShape3D
var failures := 0
var comparisons := 0
var baseline := false

func _ready() -> void:
	baseline = OS.get_cmdline_user_args().has("baseline")
	get_tree().create_timer(44.0).timeout.connect(func(): get_tree().quit(3))
	GameState.reset_game()
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState._load_tasks_for_day(2)
	world = preload("res://main.tscn").instantiate()
	add_child(world)
	player = world.get_node("Игрок")
	player.phase_thoughts_enabled = false
	capsule = player.get_node("CollisionShape3D").shape
	await _frames(20)
	space = world.get_world_3d().direct_space_state
	_check_porch_profile()
	await _play_porch()
	_check_cemetery()
	_check_roof()
	_check_rooms()
	print("WORLD_STRUCTURE_RESULT checks=",comparisons," fails=",failures," baseline=",baseline)
	get_tree().quit(0 if baseline or failures == 0 else 1)


func _check_porch_profile() -> void:
	var data: Array[float] = []
	for z: float in [-19.005,-19.35,-19.603,-19.853,-19.932]:
		data.append(snappedf(_floor(Vector2(12.0,z),.8), .001))
	print("WORLD_STRUCTURE_TREADS ",data)
	_check(absf(data[0]+.2)<.012 and absf(data[1]+.0655)<.012 and absf(data[2]-.0535)<.012 and absf(data[3]-.1725)<.012 and absf(data[4]-.1725)<.012,"ground, three nosings, top support matched under centerline")
	for x: float in [11.73,12.0,12.27]:
		_check(_cast(Vector3(x,-.198,-18.94),Vector3(x,.39,-19.70)), "uphill shoulder envelope %.2f" % x)
		_check(_cast(Vector3(x,.328,-19.721),Vector3(x,.50,-19.783)), "landing approach clearance %.2f" % x)
	_check(not _cast(Vector3(12.0,.328,-19.72),Vector3(12.0,.50,-19.91)), "true facade plane blocks pushing the capsule through")
	var stone := world.get_node_or_null("Двор/Сруб/Крыльцо/Подступенок на камне") as MeshInstance3D
	_check(stone != null and (_bounds(stone).position.y < -.2), "physical stair wood is seated on a stone toe partially buried in snow")


func _play_porch() -> void:
	await _place(Vector3(12.0,-.16,-18.05),0.0)
	var start := player.global_position.y
	Input.action_press("move_forward")
	await _frames(63)
	Input.action_release("move_forward")
	await _frames(4)
	var top := player.global_position
	var door: Node3D = world.get_node("Двор/Сруб/Крыльцо/Вход в баню")
	player.head.look_at(door.global_position + Vector3(.22,.23,0),Vector3.UP)
	await _frames(2)
	player.raycast.force_raycast_update()
	print("WORLD_STRUCTURE_PORCH_W start=", start, " end=",top," ray=", player.raycast.get_collider())
	_check(top.y-start>.31 and top.z > -20.12 and top.z < -19.75 and player.is_on_floor(), "normal W ascends all steps, settles atop without clipping through log facade")
	_check(player.raycast.get_collider() == door,"same real interaction hit after walking up")
	Input.action_press("interact")
	await _frames(2)
	Input.action_release("interact")
	await _frames(100)
	_check(player.global_position.y < -59.2,"E still enters bath from top landing")
	var bath := world.get_node("Двор/Баня/SaunaExitPortal") as Node3D
	await _place(Vector3(bath.global_position.x,bath.global_position.y-1.00,bath.global_position.z-1.21),PI)
	player.head.look_at(bath.global_position,Vector3.UP)
	await _frames(2)
	Input.action_press("interact")
	await _frames(2)
	Input.action_release("interact")
	await _frames(100)
	_check_return()


func _check_return() -> void:
	var back := world.get_node("Двор/Сруб/Выход из бани") as Node3D
	_check(player.global_position.distance_to(back.global_position)<.28,"unchanged bath exit marker still lands outside")


func _check_cemetery() -> void:
	var moved := world.get_node_or_null("Старое кладбище")
	if moved:
		var rows := moved.get_children().filter(func(c): return str(c.name).begins_with("Memorials "))
		_check(rows.size() == 6, "six relocated cemetery rows")
		var supported := 0
		for row in rows:
			for plot in row.get_children():
				var render: Array[Node] = plot.find_children("*", "MeshInstance3D", false, false)
				var foot := plot.get_node_or_null("Stone footing") as StaticBody3D
				var marker := plot.get_node_or_null("Marker stone collision") as StaticBody3D
				if render.size() != 2 or not foot or not marker:
					continue
				var base := _bounds(render[0])
				var top := _bounds(render[1])
				var marker_box := marker.get_child(0).shape as BoxShape3D
				if absf(base.position.y - (row.global_position.y - .218)) < .004 \
						and absf(marker_box.size.y - top.size.y * .92) < .004:
					supported += 1
		_check(supported == 49, "48 relocated graves and family grave remain grounded with fitted proxies")
		_check(_cast(Vector3(-14.,-.19,-27.), Vector3(-14.,-.19,-29.)), "rear yard approach remains clear")
		return
	var root := world.find_child("Winter memorials",true,false)
	if not root:
		_check(false, "No relocated or legacy memorial group in actual world")
		return
	var old_boxes := root.get_parent().get_children().filter(func(c): return c is StaticBody3D and (str(c.name).begins_with("Grave") or c.name=="Family stone"))
	print("WORLD_STRUCTURE_GRAVE_PROXY legacy=",old_boxes.size())
	for plot: Node3D in root.get_children():
		var render_nodes := plot.find_children("*","MeshInstance3D",false,false)
		if render_nodes.size() != 2:
			_check(false,"expected each plot to contain the same two original meshes")
			continue
		var base := _bounds(render_nodes[0])
		var marker := _bounds(render_nodes[1])
		var obstacle := plot.get_node_or_null("Marker stone collision") as StaticBody3D
		_check(absf(base.position.y+.218)<.002,"plinth is buried rather than floating %s (bottom %.3f)" % [plot.name,base.position.y])
		_check(obstacle!=null and absf((obstacle.get_child(0).shape as BoxShape3D).size.y - marker.size.y*.92)<.002,"headstone collider follows each concrete stone "+str(plot.name))
	_check(_cast(Vector3(-14.46,-.16,-4.35),Vector3(-14.46,-.16,-13.0)), "continuous 64cm capsule on cemetery side aisle")
	_check(_cast(Vector3(-12.0,-.166,-14.65),Vector3(-3.0,-.166,-14.65)), "unbroken west court to ladder approach")


func _check_roof() -> void:
	var route := world.get_node("Двор/Леса") as Node3D
	for x: float in [1.61,2.49]:
		_check(absf(_floor(Vector2(x,-13.48),.3)-(-.105))<.005,"fixed ladder bearing physically supports stile %.2f" % x)
	_check(_cast(Vector3(2.05,-.165,-14.80),Vector3(2.05,-.165,-14.06)),"bearing stays outside interaction approach capsule")
	for pair: Vector4 in [Vector4(2.05,-13.44,2.05,-5.21),Vector4(2.05,-5.21,.12,3.57)]:
		_check(_cast(Vector3(pair.x,18.413,pair.y), Vector3(pair.z,18.413,pair.w)),"capsule sweep along original elevated board span %s" % pair)
	_check(_floor(Vector2(2.05,-5.13),18.7) > 18.3,"original overlapping beam junction remains supported")


func _check_rooms() -> void:
	var k := world.get_node("Жилое крыло/Кухня")
	for p: String in ["Обстановка/DiningTable", "Стул у стола/Модель", "Рабочая зона"]:
		var n := k.get_node(p)
		var b := _bounds(n)
		print("WORLD_STRUCTURE_KITCHEN ",p," visual=",b)
	for name_text in ["WorkShelf", "RoundedFridgeCabinet", "PantryCarcass"]:
		var prop := k.find_child(name_text,true,false)
		if prop:
			print("WORLD_STRUCTURE_FURNITURE ",name_text," ", _bounds(prop))
	var bed := world.get_node("Жилое крыло/Спальня/Кровать")
	for name_text in ["Mattress","IronFrame","Quilt"]:
		print("WORLD_STRUCTURE_FURNITURE ",name_text," ", _bounds(bed.find_child(name_text,true,false)))
	print("WORLD_STRUCTURE_BED visual=",_bounds(bed.get_node("BedModel"))," proxy=",bed.size)
	_check(_cast(Vector3(13.41,.059,-.52),Vector3(13.41,.059,2.29)),"capsule keeps work aisle to fridge")
	_check(_cast(Vector3(10.64,.052,-6.01),Vector3(12.34,.052,-6.01)),"capsule clear behind the end of the bed")


func _floor(at:Vector2, height:float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(at.x,height,at.y),Vector3(at.x,height-8.0,at.y),1,[player.get_rid()])
	return space.intersect_ray(q).get("position",Vector3.INF).y


func _cast(a: Vector3,b:Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = capsule
	q.collision_mask = 1
	q.exclude = [player.get_rid()]
	q.transform.origin = a + Vector3.UP * .875
	q.motion = b-a
	var sweep := space.cast_motion(q)
	print("WORLD_STRUCTURE_SWEEP ",a," -> ",b," safe=",sweep[0])
	return sweep[0] > .996


func _bounds(root: Node) -> AABB:
	var bounds := AABB()
	var first := true
	var found := root.find_children("*","MeshInstance3D",true,false)
	if root is MeshInstance3D:
		found.append(root)
	for mesh: MeshInstance3D in found:
		if mesh.mesh and mesh.is_visible_in_tree():
			var b := mesh.global_transform * mesh.get_aabb()
			bounds = b if first else bounds.merge(b)
			first = false
	return bounds


func _check(ok: bool,label: String) -> void:
	comparisons += 1
	if not ok:
		failures += 1
	print("WORLD_STRUCTURE ", "OK " if ok else "FAIL ", label)


func _place(position:Vector3, yaw:float) -> void:
	player.global_position = position
	player.rotation.y = yaw
	player.head.rotation = Vector3.ZERO
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	await _frames(15)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
