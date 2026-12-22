extends RefCounted

static func run(world: Node, east_exit_open := true) -> int:
	var player = world.get_node("Игрок")
	var space = player.get_world_3d().direct_space_state
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = player.get_node("CollisionShape3D").shape
	query.exclude = [player.get_rid()]
	query.collision_mask = 1
	var paths = [
		[Vector2(11.87,-5.1), Vector2(10.7,-5.6), Vector2(7.5,-5.6), Vector2(7.5,4.95),Vector2(16.7,4.95),Vector2(16.7,-10.5),Vector2(12,-18.55)],
		# The small western fir now occupies the old straight z=15
		# segment. Cross in front of its real trunk and the shrine,
		# still through the main entrance, not the blocked east door.
		[Vector2(7.5,1.5), Vector2(4.53,1.5),Vector2(4.53,3.25),Vector2(0,3.25),
			Vector2(0,15),Vector2(0,15.75),Vector2(-11,15.75),Vector2(-11,-14),
			Vector2(1,-16),Vector2(2,-24),Vector2(2,-27.5),Vector2(20,-27.5),Vector2(20,-17),Vector2(12,-18.55)]
	]
	if not east_exit_open:
		paths.pop_front()
	paths.append([Vector2(11.87,-5.1), Vector2(12,-8.24), Vector2(13.1,-7.94)])
	paths.append([Vector2(12,-6.1), Vector2(12.53,-6.1), Vector2(12.48,-4.75)])
	var errors := 0
	for route in paths:
		var length := 0.0
		for i in range(1,route.size()):
			var a: Vector2 = route[i-1]
			var b: Vector2 = route[i]
			length += a.distance_to(b)
			var steps := ceili(a.distance_to(b)*10)
			for j in steps+1:
				var p := a.lerp(b,float(j)/steps)
				var foot := Vector3(p.x,0,p.y)
				var floor_hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.35,foot-Vector3.UP*.32,1,[player.get_rid()]))
				query.transform = Transform3D(Basis(),(foot if floor_hit.is_empty() else floor_hit.position)+Vector3.UP*.98)
				var hits = space.intersect_shape(query)
				if floor_hit.is_empty() or hits.size():
					print("BLOCK ",foot," ", "floor" if not hits.size() else hits[0].collider.get_path())
					errors += 1
					break
		print("METRES ",length)
	for p in [Vector3(-20,.4,0),Vector3(24,.4,16),Vector3(12,.4,-30),Vector3(12,.4,28)]:
		query.transform = Transform3D(Basis(),p)
		if space.intersect_shape(query).is_empty():
			errors += 1
			print("GAP ",p)
	var target = world.get_node("Двор/Сруб/Силуэт у порога").global_position
	for point in ["Пробуждение", "У окна", "За углом"]:
		var eye = world.get_node("Точки/" + point).global_position + Vector3.UP * 1.64
		for shift in [-0.65, 0.0, 0.65]:
			var view = PhysicsRayQueryParameters3D.create(eye + Vector3.RIGHT * shift, target, 1, query.exclude)
			if space.intersect_ray(view):
				print("BLOCK view ", point, shift)
				errors += 1
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(7.5,1.6,4),target,1)).is_empty():
		errors += 1
	return errors
