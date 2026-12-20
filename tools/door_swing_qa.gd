extends Node
## Route through a real E-pressed leaf while the animation is moving, from both sides.
## Pose resets and starting points are controlled; locomotion never is.

const SUITE := [
	["main","Храм/Здание/Structure/Doors/MainDoor",.23],
	["east","Храм/Здание/Structure/Doors/EastExitDoor",0.0],
	["wing","Храм/Здание/Structure/Doors/WingDoor",.13],
	["kitchen","Храм/Здание/Structure/Doors/KitchenDoor",0.0],
	["bedroom","Жилое крыло/Вход в спальню/Дверь",0.0],
]
var world: Node3D
var player: CharacterBody3D
var ray: RayCast3D
var room: PhysicsDirectSpaceState3D
var failures := 0


func _ready() -> void:
	get_tree().create_timer(90.0).timeout.connect(func():get_tree().quit(3))
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(2)
	world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	player = world.get_node("Игрок")
	player.phase_thoughts_enabled = false
	ray = player.get_node("Head/RayCast3D")
	await _frames(12)
	room = world.get_world_3d().direct_space_state
	for panel: Array in SUITE:
		var door := world.get_node(panel[1]) as Node3D
		for side in [1.0, -1.0]:
			await _swing(door, panel[0], float(panel[2]), side)
			_door_clearance(door, "%s/%s" % [panel[0], side])
		_door_topology(door, panel[0])
	await _leaf_passthrough()
	await _bath(false)
	await _bath(true)
	print("DOOR_SWING_RESULT fails=",failures)
	get_tree().quit(mini(failures,1))


func _swing(door: Node3D,label: String,lane: float,side: float) -> void:
	door.set_open_immediate(false)
	var tag := "%s/%s"%[label,side]
	# Avoid portal threshold stones and surface safety offsets; the line is
	# at the same lateral position before, during and after the swing.
	var forward := door.global_basis.z.normalized() * side
	var x := door.global_basis.x.normalized()
	var plane := door.global_position + x*lane
	var near := plane+forward*.70
	var far := plane-forward*.91
	await _place(near,-forward)
	player.rotation.y = atan2(forward.x,forward.z)
	await _frames(3)
	ray.force_raycast_update()
	var target := ray.get_collider()
	if not target or not door.is_ancestor_of(target) or not target.has_method("interact"):
		_check(false,"E ray "+tag+" missed: "+str(target))
		return
	var before: Array[float] = []
	for item in door._leaves:
		before.append(item["node"].rotation.y)
	var tau := -1
	var crossed := -1
	var moving := 0
	var overlaps := 0
	Input.action_press("interact")
	Input.action_press("move_forward")
	for i in 76:
		await get_tree().physics_frame
		if i==1:
			Input.action_release("interact")
		if door.is_open and tau<0:
			tau = i
		var incomplete := false
		for j in before.size():
			var leaf := door._leaves[j]["node"] as Node3D
			var angle := absf(leaf.rotation.y-before[j])
			if angle > .026 and angle < absf(deg_to_rad(door.open_angle_deg))-.026:
				incomplete = true
		if incomplete:
			moving += 1
			var hit := _shape_here()
			for body in hit:
				if door.is_ancestor_of(body.collider):
					overlaps += 1
					break
		var signed := (player.global_position-plane).dot(forward)
		if crossed<0 and signed < -.07:
			crossed = i
		if signed < -.84:
			break
	Input.action_release("move_forward")
	Input.action_release("interact")
	var finished := player.global_position.distance_to(Vector3(far.x,player.global_position.y,far.z)) < .24
	_check(tau>=0 and moving>=3,"E triggered and route sampled while rotating "+tag)
	_check(overlaps == 0, "no capsule contact with moving leaf " + tag)
	_check(crossed>=0 and finished,"crossed without remaining blocked "+tag)
	print("DOOR_SWING ",tag," E_frame=",tau," mid_frames=",moving," crossed_frame=",crossed,
		" overlaps_frames=",overlaps," finish=",player.global_position," plane=",plane)
	await _frames(16)


func _door_clearance(door: Node3D,label: String) -> void:
	# Capsule clearance at a station through the leaf plane after real E opens it;
	# the cast computes usable shoulder-centre width, not the 3D mesh width.
	var dir := door.global_basis.z.normalized()
	var orth := door.global_basis.x.normalized()
	var area := door.global_position
	var clear := []
	for j in range(-12,13):
		var off := float(j)*.035
		var start := area + orth*off + dir*.48
		var good := true
		for i in 7:
			var pos := start-dir*(i*.16)
			if not _at_clear(pos):
				good = false
				break
		if good:
			clear.push_back(off)
	_check(not clear.is_empty(),"fully opened has capsule clearance "+label)
	var usable := float(clear.size())*.035
	print("DOOR_WIDTH ",label," sampled_center_width=",usable," usable_throat_at_least=",usable+.64,
		" includes frame/furniture")


func _door_topology(door: Node3D, label: String) -> void:
	for item in door._leaves:
		var mesh := item["node"] as MeshInstance3D
		var tris := 0
		var missing := 0
		for i in mesh.mesh.get_surface_count():
			var arr := mesh.mesh.surface_get_arrays(i)
			var vertices := arr[Mesh.ARRAY_VERTEX] as PackedVector3Array
			var normals := arr[Mesh.ARRAY_NORMAL] as PackedVector3Array
			var index := arr[Mesh.ARRAY_INDEX] as PackedInt32Array
			tris += maxi(index.size(),vertices.size() if index.is_empty() else 0) / 3
			missing += int(normals.size() != vertices.size())
		var shapes := mesh.find_children("*","CollisionShape3D",true,false)
		var kinds := []
		for collider: CollisionShape3D in shapes:
			if collider.shape and not collider.disabled:
				kinds.push_back(collider.shape.get_class())
		_check(not kinds.is_empty(),"active collider inherits actual leaf hinge "+label)
		_check(tris>0 and missing==0,"renderable triangle/normal arrays "+label)
		print("DOOR_TOPOLOGY ",label," ",mesh.name," tris=",tris," normal_array_misses=",missing,
			" sizes=",mesh.get_aabb().size," active_shapes=",kinds)


func _bath(swing: bool) -> void:
	var porch := world.get_node("Двор/Сруб") as Node3D
	var portal := porch.get_node("Крыльцо/Вход в баню") as Node3D
	var label := "swing" if swing else "closed"
	var actor := world.get_node("События двора")
	actor._set_door_open(false)
	var from := portal.global_position
	await _place(Vector3(from.x+.22,0,from.z+1.92),Vector3.FORWARD)
	if swing:
		actor._set_door_open(true)
	Input.action_press("move_forward")
	await _frames(14)
	Input.action_release("move_forward")
	ray.force_raycast_update()
	var body := ray.get_collider()
	_check(body==portal,"bath E ray "+label)
	if body==portal:
		Input.action_press("interact")
		await _frames(2)
		Input.action_release("interact")
		await _frames(100)
	_check(player.global_position.y < -59.3,"bath portal in "+label)
	if player.global_position.y >= -59.3:
		return
	var leave := world.get_node("Двор/Баня/SaunaExitPortal") as Node3D
	await _place(Vector3(leave.global_position.x,leave.global_position.y-1.13,leave.global_position.z-1.24),Vector3.BACK)
	ray.force_raycast_update()
	_check(ray.get_collider()==leave,"bath return E ray "+label)
	if ray.get_collider()==leave:
		Input.action_press("interact")
		await _frames(2)
		Input.action_release("interact")
		await _frames(100)
	_check(player.global_position.y > -1.0,"bath portal out "+label)


func _at_clear(pos: Vector3) -> bool:
	var floor := room.intersect_ray(PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.38,pos-Vector3.UP*.45,1,[player.get_rid()]))
	var p := floor.position as Vector3 if not floor.is_empty() else pos
	var hits := room.intersect_shape(_shape_query(p+Vector3.UP*.94))
	return hits.is_empty()


func _shape_here() -> Array[Dictionary]:
	return room.intersect_shape(_shape_query(player.global_position+Vector3.UP*.893))


func _shape_query(location: Vector3) -> PhysicsShapeQueryParameters3D:
	var params := PhysicsShapeQueryParameters3D.new()
	params.shape = (player.get_node("CollisionShape3D") as CollisionShape3D).shape
	params.exclude = [player.get_rid()]
	params.collision_mask = 1
	params.transform = Transform3D(Basis.IDENTITY,location)
	return params


func _place(pos: Vector3,direction: Vector3) -> void:
	var sample := room.intersect_ray(PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.44,pos-Vector3.UP*.52,1,[player.get_rid()]))
	player.global_position = (sample.position as Vector3 if not sample.is_empty() else pos)+Vector3.UP*.025
	player.velocity = Vector3.ZERO
	player.rotation.y = atan2(-direction.x,-direction.z)
	player.get_node("Head").rotation.x = 0.0
	await _frames(3)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(value: bool,label: String) -> void:
	print("DOOR_CHECK ", "OK " if value else "FAIL ",label)
	if not value:
		failures += 1


func _leaf_passthrough() -> void:
	var door := world.get_node("Храм/Здание/Structure/Doors/KitchenDoor")
	door.set_open_immediate(false)
	var leaf := door._leaves[0]["node"] as MeshInstance3D
	var solid := door._leaves[0]["bodies"][0] as PhysicsBody3D
	var closed_center := leaf.to_global(leaf.get_aabb().get_center())
	var closed_floor := Vector3(closed_center.x,door.global_position.y,closed_center.z)
	var frame := door.find_child("*Frame",true,false) as Node
	var side: Vector3 = door.global_basis.z.normalized()
	await _place(closed_floor + side*.68,-side)
	var old_layer := solid.collision_layer
	var old_exceptions := player.get_collision_exceptions()
	door.interact()
	_check(solid in player.get_collision_exceptions() and solid.collision_layer == old_layer,
		"leaf-only collision exception applies before opening moves")
	if frame:
		var frame_bodies := frame.find_children("*","PhysicsBody3D",true,false)
		var frame_safe := true
		for frame_body in frame_bodies:
			frame_safe = frame_safe and frame_body not in player.get_collision_exceptions()
		_check(frame_safe,"doorframe untouched by pass-through")
	await _frames(26)
	_check(solid not in player.get_collision_exceptions(),"open leaf becomes solid again after clear")
	door.interact()
	await _place(closed_floor,-side)
	await _frames(27)
	_check(not door.is_open and solid in player.get_collision_exceptions(),"closed swing waits for an overlapping player to clear")
	Input.action_press("move_back")
	await _frames(24)
	Input.action_release("move_back")
	_check((player.global_position-closed_floor).dot(side) > .5,"the player walks out under own input")
	await _frames(8)
	_check(player.get_collision_exceptions() == old_exceptions,"solid closed door restores all collision pairs")

	Input.action_press("move_forward")
	await _frames(28)
	Input.action_release("move_forward")
	_check((player.global_position-closed_floor).dot(side) > .15, "restored closed leaf blocks re-entry")
