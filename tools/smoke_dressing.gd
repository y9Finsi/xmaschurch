extends "res://tools/smoke_roof.gd"

const ArchivedNight3 := preload("res://tools/archived_night3_fixture.gd")
## Physical defeat/retry regression using the explicit archived combat fixture.
const QALifecycle := preload("res://tools/qa_scene_lifecycle.gd")


func _ready() -> void:
	var tree := get_tree()
	var cycles := QALifecycle.requested_cycles()
	tree.create_timer(95.0 * cycles).timeout.connect(func():
		push_error("DRESSING_RESULT timed out")
		tree.quit(1)
	)
	tree.current_scene = null
	var first := Vector4i.ZERO
	var probe := QALifecycle.new()
	for i in cycles:
		await _cycle(probe)
		probe.watch(tree.current_scene)
		tree.unload_current_scene()
		await QALifecycle.settle(tree, true)
		var label := "bad/retry cycle %d" % (i + 1)
		assert(probe.expect_freed(label))
		var counts := QALifecycle.snapshot(label)
		if i == 0:
			first = counts
		else:
			assert(counts.z <= first.z and counts.w <= first.w, str([first, counts]))
	print("DRESSING_RESULT fails=0 scope=archive-only ending=bad cycles=", cycles)
	tree.quit()


func _cycle(probe: QALifecycle) -> void:
	var tree := get_tree()
	GameState.reset_game()
	GameState.day = 3
	GameState.phase = GameState.Phase.NIGHT
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	tree.change_scene_to_file("res://main.tscn")
	await tree.scene_changed
	world = tree.current_scene
	player = world.get_node("Игрок")
	var well := tree.get_first_node_in_group("finale_well") as StaticBody3D
	assert(well and (well.get_child(0) as CollisionShape3D).shape is CylinderShape3D)
	var door = world.get_node("%Здание/Structure/Doors/MainDoor")
	var first_leaf := door.get_node("Door_I_A") as Node3D
	var second_leaf := door.get_node("Door_I_B") as Node3D
	var closed_a := first_leaf.transform
	var closed_b := second_leaf.transform
	assert(first_leaf.has_node("Ручка") and second_leaf.has_node("Ручка"))
	door.set_open_immediate(true)
	assert(first_leaf.transform != closed_a and second_leaf.transform != closed_b and door.get_node("Свет порога").visible)
	door.set_open_immediate(false)
	assert(not door.get_node("Свет порога").visible)
	door.set_open_immediate(true)
	player.global_position = Vector3(-11, -0.14, 12.6)
	await tree.create_timer(0.2).timeout
	assert(await walk([Vector2(-8, 16.5), Vector2(-5.86, 16.5), Vector2(-5.86, 21.1),
		Vector2(-9.45, 21.1), Vector2(-9.45, 16.45), Vector2(0.0, 16.45), Vector2(0, 9.67)]))
	var battlefield = ArchivedNight3.mount(world)
	await tree.process_frame
	assert(battlefield._stage == battlefield.Stage.LIGHT_CANDLES)
	var world_finish := world.get_node("Системы/Эффекты экрана/PSXRect") as ColorRect
	assert(world_finish.material == battlefield._vhs_mat)
	assert(world_finish.material.get_shader_parameter("church_palette"))
	assert(not player.get_node("WorldOptics/ColorRect").visible)
	for candle in battlefield.get_node("Candles").get_children():
		candle.hold_interact()
	battlefield.cross_pickup.interact(player)
	player.global_position = Vector3(0, -0.14, 18.75)
	await tree.create_timer(0.3).timeout
	assert(battlefield._in_arena)
	var shadow = battlefield._shadows[0]
	var near_point := Vector3(well.global_position.x - 1.52, -0.16, well.global_position.z)
	var far_point := Vector3(well.global_position.x + 1.42, -0.19, well.global_position.z)
	player.global_position = near_point
	shadow.global_position = far_point
	var hp: int = battlefield._hp
	var min_radius := INF
	var distance_before: float = far_point.distance_to(near_point)
	for i in 600:
		await tree.physics_frame
		var relative: Vector3 = shadow.global_position - well.global_position
		min_radius = minf(min_radius, Vector2(relative.x, relative.z).length())
		if battlefield._hp < hp:
			break
	print("WELL rate ", shadow.global_position, " -> ", player.global_position, " radius ", min_radius, " health ", hp, " -> ", battlefield._hp, " active ", shadow.active, " engaged ", shadow._engaged)
	assert(min_radius >= 0.99, "Shadow inside the stone rim")
	assert(battlefield._hp < hp or shadow.global_position.distance_to(near_point) < distance_before - 0.85,
		"Shadow is stuck on the wrong side of the well")
	print("WELL clearance_m=%.2f" % min_radius)
	probe.watch(world)
	# Take real collision-range hits to exercise the third ending, not the dialogue shortcut.
	for i in 1150:
		if is_instance_valid(shadow) and shadow._hit_cooldown <= 0.025:
			var aim: Vector3 = shadow.global_position + Vector3(0.25, 0.06, 0.69)
			if absf(aim.x) < 9.3 and aim.z > 14.5 and aim.z < 25.1:
				player.global_position = aim
			else:
				player.global_position = shadow.global_position + Vector3(0.1, 0.06, -0.8)
		await tree.physics_frame
		if not GameState.last_ending.is_empty():
			break
	assert(GameState.last_ending == "bad")
	await tree.process_frame
	var ending := tree.current_scene
	if ending == null or ending == world:
		await tree.scene_changed
		ending = tree.current_scene
	probe.watch(ending)
	if SceneHandoff.busy:
		await SceneHandoff.destination_revealed
	ending._on_retry()
	assert(await SceneHandoff.destination_revealed == "res://main.tscn")
	assert(GameState.day == 0 and GameState.last_ending.is_empty() and not GameState.washed_night_two)
