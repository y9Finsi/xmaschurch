extends Node
## Traverse both ways with the real player capsule, no jumping or warping.
func _ready() -> void:
	GameState.day = 1
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	var world := (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	var player := world.get_node("Игрок") as CharacterBody3D
	var north := world.get_node("Старое кладбище")
	var cues: Array[String] = []
	north.child_entered_tree.connect(func(node: Node):
		if node is AudioStreamPlayer:
			cues.append(node.stream.resource_path.get_file()))
	player.global_position = Vector3(-14,0,-26)
	for i in 20:
		await get_tree().physics_frame
	Input.action_press("move_forward")
	for direction in [1,-1]:
		var route: Array[Vector3] = []
		if direction==1:
			for d in range(north.GATE-3,62):
				route.append(north._point(d))
		else:
			if player._cemetery_objective != "Найдите выход с кладбища":
				push_error("Missing search objective")
				get_tree().quit(1)
				return
			if not north._blocked or north._angels[0].barrier.size.x<4. or north._angels[1].pose==0:
				push_error("Angel failed to move off-camera")
				get_tree().quit(1)
				return
			for x in [-1.,0.,1.]:
				var gate: Vector3 = north._point(36,x)+Vector3.UP
				var ray := PhysicsRayQueryParameters3D.create(gate+Vector3.FORWARD*2.,gate+Vector3.BACK*2.)
				var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
				if hit.get("collider")!=north._angels[0]:
					push_error("Gap at main entrance")
					get_tree().quit(1)
					return
			for d in range(60,north.GAP-1,-1):
				route.append(north._point(d))
			for x in range(1,24):
				route.append(north._point(north.GAP,x))
			for d in range(north.GAP-1,north.JUNCTION-1,-1):
				route.append(north._point(d,north._woodline(d)))
			for d in range(north.JUNCTION-1,north.GATE-5,-1):
				route.append(north._point(d,maxf(0.,(d-north.JUNCTION+3)*.78)))
		for goal in route:
			for frame in 90:
				var diff := goal-player.global_position
				diff.y = 0
				if diff.length() < .16:
					break
				player.rotation.y = atan2(-diff.x,-diff.z)
				await get_tree().physics_frame
			if player.global_position.distance_to(goal) > .32:
				push_error("Blocked at %s, expected %s" % [player.global_position,goal])
				get_tree().quit(1)
				return
		print("Walk OK ",player.global_position)
	if not north._turn_heard or not north._escaped or not north._forest_scare or not north._returned or not player._cemetery_objective.is_empty():
		push_error("Missing first turn, breach or forest scare")
		get_tree().quit(1)
		return
	if cues != ["stone_turn.wav", "iron_sting.wav"]:
		push_error("Expected a single turn followed by the forest sting, heard %s" % str(cues))
		get_tree().quit(1)
		return
	print("Cemetery cues OK ", cues)
	Input.action_release("move_forward")
	world.queue_free()
	await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree(),true)
	get_tree().quit()
