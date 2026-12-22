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
		var grade: float = landscape._seat(p)
		check(absf(grade + .192) < .018, "apron contact %s = %.3f" % [p, grade])
	var space := world.get_world_3d().direct_space_state
	for p: Vector2 in [Vector2(-11.0, 12.6), Vector2(16.7, -10.5), Vector2(0, 22), Vector2(0, 33)]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(p.x, .05, p.y), Vector3(p.x, -.32, p.y), 1))
		check(not hit.is_empty() and str(hit.collider.name) == "Земля" and absf(hit.position.y + .2) < .002,
			"unchanged collision floor %s" % p)
	var tracks := world.get_node("Двор/Уборка/Landmarks").get_child(2) as MeshInstance3D
	if not tracks or not tracks.mesh is PlaneMesh:
		for m: MeshInstance3D in world.get_node("Двор/Уборка/Landmarks").find_children("*","MeshInstance3D", false, false):
			if m.mesh is PlaneMesh:
				tracks = m
				break
	var mat := tracks.mesh.material as ShaderMaterial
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
	print("OUTDOOR_RESULT fails=", failures)
	get_tree().quit(mini(failures, 1))

func check(ok: bool, label: String) -> void:
	print("OUTDOOR ", "ok " if ok else "FAIL ", label)
	if not ok:
		failures += 1
