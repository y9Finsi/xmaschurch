extends Node

var world: Node3D
var failures := PackedStringArray()


func _ready() -> void:
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	world = preload("res://main.tscn").instantiate()
	add_child(world)
	var player := world.get_node("Игрок") as CharacterBody3D
	player.global_position = Vector3(0.0, 0.18, 21.0)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.20).timeout
	var art := world.get_node("Художественный проход")
	check(not art.has_node("Portal") and not art.has_node("Gable angel"), "Unwanted doorway decoration")
	var angel := art.get_node_or_null("Sanctuary/Sanctuary angel with cross") as Node3D
	check(angel != null, "Missing cross-bearing statue")
	if angel:
		var top := ray(angel.global_position + Vector3.UP * 0.05, angel.global_position - Vector3.UP * 0.20)
		check(not top.is_empty() and absf(top["position"].y - angel.global_position.y) < 0.032, "Altar statue off its support")
	var frames := art.get_node("Grounded nave details")
	check(frames.get_child_count() == 2, "Expected two prints, not a repeated pattern")
	for child in frames.get_children():
		var frame := child as Node3D
		var p := frame.global_position
		var hit := ray(p - Vector3.RIGHT * 0.25, p + Vector3.RIGHT * 0.22)
		check(not hit.is_empty() and absf(hit["position"].x - p.x - .02) < 0.012, str(frame.name) + " backing misses its wall")
	check(not art.has_node("Choir furniture"), "Removed gallery still has furniture")
	for z: float in [7.55, 8.55, 9.55, 10.55, 11.25]:
		var ground := ray(Vector3(-4.48, 3.65, z), Vector3(-4.48, -.10, z))
		check(not ground.is_empty() and absf(ground["position"].y) < 0.025, "Former stair lane blocked or raised at Z=" + str(z))

	await check_main_door()
	await check_vestibule_walk(player)
	print("ART_RESULT fails=", failures.size(), " | statue, prints, ground-floor vestibule and both church leaves")
	for message in failures:
		push_error(message)
	get_tree().quit(0 if failures.is_empty() else 1)


func check_main_door() -> void:
	var door = world.get_node("%Здание/Structure/Doors/MainDoor")
	door.set_open_immediate(false)
	await get_tree().physics_frame
	var leaves: Array[MeshInstance3D] = []
	var initial: Array[Vector3] = []
	for leaf_name in ["Door_I_A", "Door_I_B"]:
		var leaf := door.get_node(leaf_name) as MeshInstance3D
		leaves.append(leaf)
		initial.append((leaf.get_node("Ручка") as MeshInstance3D).global_position)
		for fixture_name in ["Ручка", "Засов"]:
			var fixture := leaf.get_node(fixture_name) as MeshInstance3D
			var surface := leaf_surface(leaf.mesh, fixture.position)
			var gap := surface - (fixture.position.z + fixture.mesh.get_aabb().end.z)
			print("ART_LEAF ", leaf_name, " ", fixture_name, " contact_mm=", snappedf(-gap * 1000.0, 0.1))
			check(gap <= 0.001 and gap > -0.024, str(leaf_name, "/", fixture_name) + " not seated into actual mesh")
	check(not ray(Vector3(.73, 1.15, 13.9), Vector3(.73, 1.15, 10.8)).is_empty(), "Door missing collision while closed")
	door.interact()
	await get_tree().create_timer(0.16).timeout
	for i in leaves.size():
		var handle := leaves[i].get_node("Ручка") as MeshInstance3D
		check(handle.global_position.distance_to(initial[i]) > .3, "Hardware does not follow its leaf during rotation")
	await get_tree().create_timer(0.20).timeout
	check(door.is_open and ray(Vector3(.73, 1.15, 13.9), Vector3(.73, 1.15, 11.7)).is_empty(), "Open leaves obstruct front portal")
	door.interact()
	await get_tree().create_timer(0.38).timeout
	for i in leaves.size():
		var handle := leaves[i].get_node("Ручка") as MeshInstance3D
		check(handle.global_position.distance_to(initial[i]) < .003, "Furniture collides or fails to close at original transform")
	check(not door.is_open, "Door does not return to closed")


func check_vestibule_walk(player: CharacterBody3D) -> void:
	player.global_position = Vector3(-4.48,.045,10.72)
	player.rotation.y = 0.0
	player.process_mode = Node.PROCESS_MODE_INHERIT
	player.velocity = Vector3.ZERO
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_press("move_forward")
	for i in 120:
		await get_tree().physics_frame
		if player.global_position.z < 7.25:
			break
	Input.action_release("move_forward")
	print("ART_VESTIBULE reached=", player.global_position)
	check(player.global_position.z < 7.50 and absf(player.global_position.y) < 0.04, "Former stair lane is not walkable at grade")


func leaf_surface(mesh: Mesh, p: Vector3) -> float:
	var faces := mesh.get_faces()
	var surface := 0.5
	for i in range(0, faces.size(), 3):
		var point: Variant = Geometry3D.segment_intersects_triangle(
			Vector3(p.x, p.y, -0.5), Vector3(p.x, p.y, 0.5), faces[i], faces[i + 1], faces[i + 2])
		if point is Vector3:
			surface = minf(surface, point.z)
	return surface


func ray(from: Vector3, to: Vector3) -> Dictionary:
	return world.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1))


func check(ok: bool, context: String) -> void:
	if not ok:
		failures.append(context)
