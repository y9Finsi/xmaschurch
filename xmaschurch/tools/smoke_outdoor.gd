extends Node

var failures := 0

func _ready() -> void:
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(1)
	var world := (load("res://main.tscn") as PackedScene).instantiate() as Node3D
	add_child(world)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var landscape := world.get_node("Художественный проход/Winter yard and forest")
	check(landscape.find_children("*", "CollisionObject3D", true, false).is_empty(), "scenery is non-colliding")
	check(landscape.find_children("*", "Light3D", true, false).is_empty(), "no scenery lights")
	check(world.get_node("Окружение/Горы").mesh == preload("res://assets/models/mountain_terrain_runtime.res"), "default bake is unchanged")
	for p: Vector2 in [Vector2(-24, 2), Vector2(28, 2), Vector2(2, -34), Vector2(2, 38), Vector2(-24, -34), Vector2(28, 38)]:
		var grade: float = _baked_perimeter_height(landscape.get_node("Rounded snow gullies and approach"), p)
		check(absf(grade + .192) < .018, "apron contact %s = %.3f" % [p, grade])
	var space := world.get_world_3d().direct_space_state
	for p: Vector2 in [Vector2(-11.0, 12.6), Vector2(16.7, -10.5), Vector2(0, 22), Vector2(0, 33)]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, .05, p.y), Vector3(p.x, -.32, p.y), 1))
		check(not hit.is_empty() and str(hit.collider.name) == "Земля" and absf(hit.position.y + .2) < .002,
			"unchanged collision floor %s" % p)
	var ground := world.get_node("Двор/Земля") as CSGBox3D
	var mat := ground.material as ShaderMaterial
	check(mat != null and mat.shader != null and mat.shader.resource_path.ends_with("/yard_paths.gdshader"), "tread is blended into collision floor's visual material")
	if mat == null:
		get_tree().quit(1)
		return
	check(mat.resource_local_to_scene, "compaction state is local to this gameplay world")
	for map: String in ["finish_map", "relief_map", "packed_grain", "packed_relief"]:
		check(mat.get_shader_parameter(map) is Texture2D, "registered snow input %s" % map)
	var landmarks := world.get_node("Двор/Уборка/Landmarks")
	var overlay_present := false
	for item: MeshInstance3D in landmarks.find_children("*", "MeshInstance3D", false, false):
		overlay_present = overlay_present or item.mesh is PlaneMesh
	check(not overlay_present, "no second snow plane can introduce a hard material edge")
	check(landmarks.get_node("FootprintsDay2").get_child_count() == 48, "story footprints are still separate decoration")
	var offcut := landscape.get_node("Offcut by repair bench") as MeshInstance3D
	check(not offcut.visible and is_zero_approx(mat.get_shader_parameter("compaction")), "Day 1 clean fence and uncompacted snow")
	GameState.complete_task("clean_yard")
	check(not GameState.current_tasks.clean_yard, "schedule gating also guards cleanup grants")
	GameState.day1_routine["schedule_read"] = true
	GameState.complete_task("clean_yard")
	check(is_equal_approx(mat.get_shader_parameter("compaction"), .34), "Day 1 yard cleanup changes snow wear")
	GameState.complete_task("fix_fence")
	check(not offcut.visible and not GameState.completed_repairs.has("fix_fence"), "no offcut or fake fence repair")
	GameState.set_phase(GameState.Phase.NIGHT)
	check(is_zero_approx(mat.get_shader_parameter("compaction")), "night retains contrast for narrative prints")
	world.queue_free()
	await get_tree().process_frame
	await _bath_shell()
	print("OUTDOOR_RESULT fails=", failures)
	get_tree().quit(mini(failures, 1))


func _baked_perimeter_height(perimeter: MeshInstance3D, at: Vector2) -> float:
	var faces := perimeter.mesh.get_faces()
	var up := perimeter.to_local(Vector3(at.x, 20., at.y))
	var down := perimeter.to_local(Vector3(at.x, -60., at.y))
	for i in range(0, faces.size(), 3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(up, down, faces[i], faces[i + 1], faces[i + 2])
		if hit != null:
			return perimeter.to_global(hit).y
	return INF

func check(ok: bool, label: String) -> void:
	print("OUTDOOR ", "ok " if ok else "FAIL ", label)
	if not ok:
		failures += 1


func _bath_shell() -> void:
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.NIGHT
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(2)
	var world := (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	await get_tree().physics_frame
	var sauna := world.get_node_or_null("Двор/Баня") as Node3D
	check(sauna != null, "Day 2 mounts authored sauna")
	if sauna == null:
		world.queue_free()
		return
	for name: String in ["WallBack", "WallLeft", "WallRight", "WallFrontL", "WallFrontR", "WallFrontTop", "Divider", "Interior/WashReturn"]:
		var panel := sauna.get_node(name) as CSGBox3D
		var shell_finish := panel.material as ShaderMaterial
		check(shell_finish.get_shader_parameter("join_log_courses") == true, "registered log courses on %s" % name)
		check(panel.get_instance_shader_parameter("sauna_shell_origin") == sauna.global_position, "shared nonzero cabin datum on %s" % name)
	var floor_node := sauna.get_node("Floor") as CSGBox3D
	var floor_finish := floor_node.material as ShaderMaterial
	check(floor_finish.get_shader_parameter("join_log_courses") != true and floor_finish.get_shader_parameter("bath_floor") == true,
		"tracked damp floor keeps its own plank coordinates")
	world.queue_free()
	await get_tree().process_frame
