extends Node
## Targeted structural/physics regression test. Run only on a safe headless
## Dummy process with isolated user data; it captures no graphics.

var _checks := 0
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _check(passed: bool, label: String) -> void:
	_checks += 1
	_fails += int(not passed)
	print("AUDIT_16_20 ", "PASS " if passed else "FAIL ", label)


func _run() -> void:
	var source := load("res://scenes/dreams/dream_1.tscn") as PackedScene
	_check(source != null, "Room phone scene loads")
	if source != null:
		var dream := source.instantiate()
		for keep in ["Player", "TableSet/Phone", "TableSet/PhoneInteract/Shape", "HeroChair/SeatCenter", "AngelChair/Angelessa", "StrobeLight", "LocalSurfaceAndAir"]:
			_check(dream.has_node(keep), "Inherited phone path " + keep)
		dream.free()
	var decor := (load("res://scenes/dreams/red_room_authored.tscn") as PackedScene).instantiate()
	_check(decor.has_node("HeroChair") and decor.has_node("TableSet/PhonePractical") and decor.has_node("AngelChair/VoiceAnchor"), "Shared authored room retains seating/audio/light")
	_check(not decor.has_node("Player") and not decor.has_node("TableSet/Phone") and not decor.has_node("TableSet/PhoneInteract") and decor.get_script() == null, "Shared room has no duplicate story/controller/player/phone")
	decor.free()

	var route := (load("res://scenes/church/roof_route.tscn") as PackedScene).instantiate()
	for spec in [["Ladder/Timber",16944],["Gate/BarLow",168],["Gate/BarHigh",168],
			["Walk/BeamA/Mesh",2196],["Walk/BeamB/Mesh",2244],["Walk/CrossFooting/Mesh",420],["Walk/Supports",1596]]:
		var target := route.get_node_or_null(spec[0]) as MeshInstance3D
		_check(target != null and target.mesh != null and target.mesh.get_faces().size() == spec[1], "Original roof mesh face count " + spec[0])
	_check(route.get_node("RoofTimberArt").get_child_count() == 2, "Two authored ladder bearings")
	route.free()

	var chapel := (load("res://scenes/environment/static_world/chapel_dressing_baked.tscn") as PackedScene).instantiate()
	var yard := chapel.get_node("Winter yard and forest")
	var totals := Vector2i.ZERO
	for batch in chapel.find_children("*", "MultiMeshInstance3D", true, false):
		totals += Vector2i(1, batch.multimesh.instance_count)
	_check(totals == Vector2i(70, 320), "70 original spatial batches; 320 original instances")
	_check(chapel.get_node("Well/Well collider").is_in_group("finale_well"), "Finale well keeps collision group")
	_check(chapel.has_node("Grounded nave details/Angel with palm/Oak frame") and chapel.has_node("Sanctuary/Limestone altar"), "Chapel original hierarchy")
	_check(yard.has_node("Packed snow beside woodpile") and yard.has_node("Offcut by repair bench"), "Live yard phase inputs are authored")
	chapel.free()

	await _sauna()
	await _render_budget()
	print("AUDIT_16_20_RESULT checks=", _checks, " failures=", _fails)
	get_tree().quit(int(_fails > 0))


func _sauna() -> void:
	var sauna_source := (load("res://scenes/yard/sauna.tscn") as PackedScene).instantiate() as Node3D
	var sauna := Node3D.new()
	var interior := Node3D.new()
	interior.name = "Interior"
	sauna.add_child(interior)
	for path in ["WallBack", "FrostedPane", "Interior/WashWallRear"]:
		var original := sauna_source.get_node(path)
		var parent_to := interior if "/" in path else sauna
		parent_to.add_child(original.duplicate())
	sauna_source.free()
	add_child(sauna)
	var window := (load("res://scenes/events/day_02/sauna_open_window.tscn") as PackedScene).instantiate()
	add_child(window)
	var old := sauna.get_node("WallBack") as CSGBox3D
	var pane := sauna.get_node("FrostedPane") as CSGBox3D
	var tiles := sauna.get_node("Interior/WashWallRear/wall_grime") as MeshInstance3D
	var old_mesh := tiles.mesh
	_check(bool(window.install(sauna, pane)), "Mount baked window")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var ray_from := Vector3(2.35, 1.56, -1.7)
	var ray_to := Vector3(2.35, 1.56, -2.7)
	var hit := sauna.get_world_3d().direct_space_state
	_check(not old.visible and not old.use_collision and old_mesh != tiles.mesh, "Only cut wall presented in Night 2")
	_check(hit.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from,ray_to,1)).is_empty(), "Window opening genuinely traversable by ray")
	_check(not hit.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from + Vector3.DOWN,ray_to + Vector3.DOWN,1)).is_empty(), "Wall below opening remains solid")
	_check(window.below_sill_blocks(ray_from + Vector3.DOWN, ray_to + Vector3.DOWN), "Sightline still detects opaque sill")
	window.uninstall()
	window.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(old.visible and old.use_collision and tiles.mesh == old_mesh, "Closed cabin/materials restored outside Night 2")
	_check(not hit.intersect_ray(PhysicsRayQueryParameters3D.create(ray_from,ray_to,1)).is_empty(), "Restored solid wall blocks original aperture")
	sauna.queue_free()


func _render_budget() -> void:
	var quality := TapePreferences.get_node("RenderQuality")
	var authored_scale := get_tree().root.scaling_3d_scale
	_check(not TapePreferences.supports_render_profiles(), "Dummy hides unsupported profile UI")
	# Test only the configuration values on Dummy, not renderer capability.
	quality.set("_has_display", true)
	_check(TapePreferences.render_profile_choices() == [0, 1], "Non-Forward+ display gets Original and LOW, not false high settings")
	var snowfall := (load("res://scenes/environment/snow_particles.tscn") as PackedScene).instantiate() as GPUParticles3D
	add_child(snowfall)
	TapePreferences.set_render_profile(TapePreferences.RENDER_PROFILE_LOW, false)
	var got_scale := get_tree().root.scaling_3d_scale
	var target_scale := float(quality.get_script().get_script_constant_map()["LOW_SCALE"])
	_check(TapePreferences.uses_low_render_budget() and is_equal_approx(target_scale, .65), "LOW activates content budget and requests 0.65 viewport scale")
	print("AUDIT_16_20 Dummy viewport reported scale=", got_scale, " (renderer is not a GPU oracle)")
	_check(snowfall.amount == 980 and is_equal_approx(snowfall.preprocess, 1.1), "LOW cuts bound particle pool and warmup")
	TapePreferences.set_render_profile(TapePreferences.RENDER_PROFILE_ORIGINAL, false)
	_check(not TapePreferences.uses_low_render_budget() and is_equal_approx(get_tree().root.scaling_3d_scale, authored_scale), "Original restores viewport budget")
	_check(snowfall.amount == 2450 and is_equal_approx(snowfall.preprocess, 4.4), "Original restores authored particles")
	quality.set("_has_display", false)
	snowfall.queue_free()
	await get_tree().process_frame
