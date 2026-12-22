extends Node

# Real movement, collisions and E inputs. Open the doors before timing each path.
var player
var world: Node


func _ready() -> void:
	get_tree().create_timer(150.0).timeout.connect(func(): get_tree().quit(1))
	world = preload("res://main.tscn").instantiate()
	GameState.day = 2
	GameState.phase = GameState.Phase.NIGHT
	GameState.skip_day_spawn = true
	add_child(world)
	player = world.get_node("Игрок")
	var doors := world.get_node("%Здание/Structure/Doors")
	for door in [doors.get_node("MainDoor"), doors.get_node("EastExitDoor"),
			doors.get_node("WingDoor"), world.get_node("Жилое крыло/Вход в спальню/Дверь")]:
		assert(not door.is_locked)
		door.interact()
	var wake: Vector3 = world.get_node("Точки/Пробуждение").global_position
	var porch: Vector3 = world.get_node("Двор/Сруб/Выход из бани").global_position
	player.global_position = wake
	await get_tree().create_timer(0.8).timeout
	var room := Vector2(wake.x, wake.z)
	var sauna := Vector2(porch.x, porch.z)
	var east := [
		room, Vector2(10.7, -5.6), Vector2(7.5, -5.6), Vector2(7.5, 4.95),
		Vector2(16.7, 4.95), Vector2(16.7, -10.5), sauna,
	]
	var west := [
		sauna, Vector2(12, -16), Vector2(-11, -15), Vector2(-11, 15),
		Vector2(0, 15), Vector2(0, 3.25), Vector2(4.53, 3.25), Vector2(4.53, 1.5),
		Vector2(7.5, 1.5), Vector2(7.5, -5.6), room,
	]
	await walk(east)
	await use_portal(0.0, "Вход в баню")
	assert(player.position.y < -59)
	await wash_and_choose()
	await use_portal(PI, "SaunaExitPortal")
	assert(player.position.distance_to(porch) < 0.1)
	await walk(west)
	west.reverse()
	east.reverse()
	await walk(west)
	await walk(east)
	print("ROUTES_RESULT fails=0")
	get_tree().quit()


func walk(route: Array) -> void:
	var frames := 0
	Input.action_press("move_forward")
	for point in route:
		var start := frames
		var limit := Vector2(player.position.x, player.position.z).distance_to(point) * 20 + 50
		while true:
			var delta: Vector2 = point - Vector2(player.position.x, player.position.z)
			if delta.length() < 0.07:
				break
			player.rotation.y = atan2(-delta.x, -delta.y)
			await get_tree().physics_frame
			frames += 1
			if frames - start > limit:
				push_error("Застрял у %s по пути к %s" % [player.position, point])
				get_tree().quit(1)
				return
	Input.action_release("move_forward")
	print("WALK ", float(frames) / Engine.physics_ticks_per_second, " ", player.position)


func use_portal(yaw: float, target: String) -> void:
	player.rotation.y = yaw
	await get_tree().physics_frame
	player.raycast.force_raycast_update()
	assert(player.raycast.get_collider() == world.find_child(target, true, false))
	await press_use(2)
	await get_tree().create_timer(1.5).timeout


func wash_and_choose() -> void:
	var wash = world.get_node("Двор/Баня/WashInteract")
	var path := [Vector2(0, -48.6), Vector2(2.34, -48.6), Vector2(2.34, -49.8)]
	await walk(path)
	player.rotation.y = 0
	await get_tree().physics_frame
	await press_use(18)
	assert(not wash._at_glass and not wash._water)
	await press_use(105)
	assert(wash._at_glass)
	await press_use(2)
	assert(wash._choice_ui)
	wash._choose(false)
	assert(GameState.washed_night_two and player.can_process())
	path.reverse()
	await walk(path)


func press_use(frames: int) -> void:
	Input.action_press("interact")
	for i in frames:
		await get_tree().physics_frame
	Input.action_release("interact")
	await get_tree().physics_frame
	await get_tree().physics_frame
