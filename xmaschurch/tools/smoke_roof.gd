extends Node

const PATH := [
	Vector2(2.05, -13.53), Vector2(2.05, -5.13), Vector2(0, 3.76),
]

var standalone := true
var player: CharacterBody3D
var world: Node
var failed := false


func _ready() -> void:
	if not standalone:
		return
	get_tree().create_timer(220.0).timeout.connect(func(): get_tree().quit(1))
	for side in ["east", "front"]:
		GameState.reset_game()
		GameState.has_entered_church = true
		GameState.day = 3
		GameState.phase = GameState.Phase.DAY
		GameState._load_tasks_for_day(3)
		GameState.skip_day_spawn = true
		world = preload("res://main.tscn").instantiate()
		add_child(world)
		player = world.get_node("Игрок")
		await _run(side == "east")
		if failed:
			return
		world.queue_free()
		await get_tree().process_frame
	print("ROOF_RESULT fails=0")
	get_tree().quit()


func _run(east: bool) -> void:
	var scaffold = world.get_node("Двор/Леса")
	player.global_position = scaffold.get_node("ScaffoldFoot").global_position
	await get_tree().create_timer(0.4).timeout
	assert(not scaffold.get_node("Gate/Stop").disabled)
	var space := player.get_world_3d().direct_space_state
	var gate_ray := PhysicsRayQueryParameters3D.create(Vector3(2.05, 0.72, -14.55), Vector3(2.05, 0.72, -13.2), 1, [player.get_rid()])
	assert(not space.intersect_ray(gate_ray).is_empty(), "Перекрытие нижнего пролёта")

	var cross = world.find_child("CrossRepairInteract", true, false)
	cross.interact(player)
	assert(not cross._playing)
	var route=preload("res://tools/day3_jobs_probe.gd").new()
	route.standalone=false;add_child(route);route.grab_world(world,player)
	await route.jobs("cdw" if east else "cwd",east)
	assert(route.bad==0 and GameState.roof_work_open() and scaffold.get_node("Gate/Stop").disabled)
	player.global_position=scaffold.get_node("ScaffoldFoot").global_position;player.velocity=Vector3.ZERO
	await get_tree().create_timer(.15).timeout
	assert(await use_ladder(scaffold, false, east))
	if not await walk(PATH):
		return
	assert(absf(player.position.y - 18.35) < 0.05)
	player.rotation.y = PI
	await get_tree().physics_frame
	player.raycast.force_raycast_update()
	assert(player.raycast.get_collider() == cross, str(player.raycast.get_collider()))
	await route.repair(east)
	assert(not route.bad and GameState.current_tasks.fix_cross)
	route.queue_free()
	await get_tree().create_timer(2.2).timeout
	assert(GameState.phase == GameState.Phase.DAY)
	var descent := PATH.duplicate()
	descent.reverse()
	if not await walk(descent):
		return
	assert(await use_ladder(scaffold, true))
	assert(player.position.y < 0.15)
	assert(GameState.phase == GameState.Phase.DAY)
	var doors := world.get_node("%Здание/Structure/Doors")
	if east:
		doors.get_node("EastExitDoor").set_open_immediate(true)
		if not await walk([Vector2(4.2, -14.9), Vector2(12, -16.2), Vector2(16.7, -10.5), Vector2(16.7, 4.95), Vector2(7.5, 4.95), Vector2(7.5, 1.7)]):
			return
	else:
		doors.get_node("MainDoor").set_open_immediate(true)
		if not await walk([Vector2(2.05, -14.88), Vector2(-11, -15), Vector2(-11, 12.6), Vector2(-8, 16.5), Vector2(0, 16.5), Vector2(0, 9.7)]):
			return
	await get_tree().create_timer(2.6).timeout
	assert(GameState.phase != GameState.Phase.DAY)
	print("ROOF RETURN ", "east" if east else "front", " ", player.position)


func use_ladder(route: Node, down := false, hold := false, observe := Callable()) -> bool:
	player.rotation.y = 0.0 if down else PI
	player.head.rotation = Vector3.ZERO
	var tree := get_tree()
	await tree.physics_frame
	var endpoint := route.get_node("LadderDown" if down else "LadderUp")
	player.head.look_at(endpoint.global_position, Vector3.UP)
	player.raycast.force_raycast_update()
	assert(player.raycast.get_collider() == endpoint, "Ray не на лестнице: %s" % str(player.raycast.get_collider()))
	await _key(true)
	await tree.physics_frame
	await _key(false)
	if route.stage == route.Stage.IDLE:
		return false
	var seen := false
	for i in 1250:
		await tree.physics_frame
		if route.stage == route.Stage.REVEAL and not seen:
			seen = true
			if observe.is_valid():
				observe.call()
		if route.stage == route.Stage.IDLE:
			await _key(false)
			return player.can_move and (player.global_position.y < 0.3 if down else player.global_position.y > 18.20)
		if route.stage == route.Stage.CLIMB:
			if hold and not Input.is_action_pressed("interact"):
				await _key(true)
			elif not hold and i % 7 == 0:
				await _key(true)
				await tree.physics_frame
				await _key(false)
	await _key(false)
	return false


func _key(pressed: bool) -> void:
	var evt := InputEventAction.new()
	evt.action = &"interact"
	evt.pressed = pressed
	Input.parse_input_event(evt)
	await get_tree().process_frame


func walk(points: Array) -> bool:
	Input.action_press("move_forward")
	for point in points:
		# The western leg is 27.6 m. The current walking profile moves at
		# 3.15 m/s, so 500 ticks at 60 Hz expires while the player is still walking.
		var distance := Vector2(player.position.x, player.position.z).distance_to(point)
		var remaining := maxi(500, ceili(distance * 24.) + 90)
		while true:
			var delta: Vector2 = point - Vector2(player.position.x, player.position.z)
			if delta.length() < 0.07:
				break
			player.rotation.y = atan2(-delta.x, -delta.y)
			await get_tree().physics_frame
			remaining -= 1
			if remaining == 0:
				Input.action_release("move_forward")
				push_error("Застрял у %s по пути к %s" % [player.position, point])
				print("MOVE ", player.can_move, " ", player.is_fading, " ", player.speed, " ", player.velocity, " ", GameState.phase, " ", player.process_mode)
				for index in player.get_slide_collision_count():
					print("SLIDE ", player.get_slide_collision(index).get_collider().get_path())
				var advance := Vector3(delta.x, 0., delta.y).normalized()
				var sweep := KinematicCollision3D.new()
				if player.test_move(player.global_transform, advance * .45, sweep, .001, true, 6):
					for index in sweep.get_collision_count():
						print("CAPSULE ", sweep.get_collider(index).get_path(), " ", sweep.get_position(index), " ", sweep.get_normal(index))
				for height in [.08, .28, .64, 1.12]:
					var from := player.global_position + Vector3.UP * float(height)
					var ray := PhysicsRayQueryParameters3D.create(from, from + advance, 1, [player.get_rid()])
					var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
					if not hit.is_empty():
						print("RAY ", hit.collider.get_path(), " ", hit.position, " ", hit.normal)
				failed = true
				get_tree().quit(1)
				return false
	Input.action_release("move_forward")
	return true
