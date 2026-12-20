extends "res://tools/smoke_roof.gd"
## These checks sample real player-width routes and aim the live interaction ray.


func _ready() -> void:
	var tree := get_tree()
	tree.create_timer(60.0).timeout.connect(func():
		push_error("LAYOUT_RESULT timeout")
		tree.quit(1)
	)
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(2)
	world = preload("res://main.tscn").instantiate()
	add_child(world)
	player = world.get_node("Игрок")
	var doors := world.get_node("%Здание/Structure/Doors")
	for d in [doors.get_node("MainDoor"), doors.get_node("EastExitDoor"), doors.get_node("KitchenDoor"),
			doors.get_node("WingDoor"), world.get_node("Жилое крыло/Вход в спальню/Дверь")]:
		d.set_open_immediate(true)
	player.global_position = Vector3(7.5, 0.03, 0)
	await tree.create_timer(0.23).timeout
	assert(await walk([Vector2(10.4, 0), Vector2(12.35, -0.89)]))
	var kitchen := world.get_node("Жилое крыло/Кухня/Стол с тостером")
	var bread := kitchen.get_node("BreadPoint/ToastItem") as RigidBody3D
	var toaster := kitchen.get_node("Toaster") as StaticBody3D
	var drink := kitchen.get_node("DrinkCan") as StaticBody3D
	assert(_aims(bread, bread.global_position), "Хлеб вне луча")
	assert(_aims(toaster, toaster.global_position + Vector3.UP * 0.14), "Тостер вне луча")
	assert(_aims(drink, drink.global_position + Vector3.UP * 0.12), "Банка вне луча")
	player.head.rotation = Vector3.ZERO
	assert(await walk([Vector2(10.4, 0), Vector2(7.5, 0), Vector2(7.5, -5.6),
		Vector2(11.94,-5.58), Vector2(12.42,-5.58), Vector2(12.42,-4.73)]))
	var bed := world.get_node("Жилое крыло/Спальня/Кровать") as CSGBox3D
	assert(_aims(bed, bed.global_position + Vector3.UP * 0.1), "Кровать вне луча")
	player.head.rotation = Vector3.ZERO
	assert(await walk([Vector2(12.42,-5.8), Vector2(12,-8.24), Vector2(13.05,-7.93)]))
	var closet := world.get_node("Жилое крыло/Спальня/Шкаф") as Node3D
	assert(player.global_position.distance_to(closet.global_position) < 2.04)
	player.global_position = Vector3(16.7, -0.17, 4.95)
	await tree.create_timer(0.14).timeout
	assert(await walk([Vector2(16.7,8.4), Vector2(16.7,13.6), Vector2(22.6,16.0)]))
	var repair := world.get_node("Двор/Ограда/FenceRepair") as StaticBody3D
	assert(repair.is_fixed and repair.get_prompt().is_empty() and repair.collision_layer == 0)
	repair.hold_interact()
	assert(not GameState.completed_repairs.has("fix_fence"), "Ограда цела без фиктивного ремонта")
	var space := player.get_world_3d().direct_space_state
	for points in [
		[Vector3(22.9,1.84,16.0),Vector3(24.8,1.84,16.0)],
		[Vector3(-12.0,1.84,27.1),Vector3(-12.0,1.84,28.95)],
		[Vector3(11.0,1.84,-28.8),Vector3(11.0,1.84,-30.9)],
	]:
		var query := PhysicsRayQueryParameters3D.create(points[0],points[1],1,[player.get_rid()])
		assert(not space.intersect_ray(query).is_empty(), "Верх ограды без коллизии")
	print("LAYOUT_RESULT fails=0 kitchen bedroom fence shelter")
	tree.quit()


func _aims(target: Node3D, point: Vector3) -> bool:
	player.head.look_at(point, Vector3.UP)
	player.raycast.force_raycast_update()
	return player.raycast.get_collider() == target
