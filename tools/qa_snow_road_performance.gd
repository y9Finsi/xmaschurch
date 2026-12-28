extends SceneTree
## Run with isolated user data in the original project:
## GODOT_MCP_RUNTIME=0 godot --headless --audio-driver Dummy --fixed-fps 60 --path . --script res://tools/qa_snow_road_performance.gd
## This is a structure/lifecycle/headless timing probe, not GPU/FPS evidence.
const DREAM := "res://scenes/dreams/dream_3.tscn"
const CHURCH := "res://main.tscn"
const Lifecycle := preload("res://tools/qa_scene_lifecycle.gd")
const ROUTE := [4.0, -16.0, -113.0, -177.0, -254.0, -297.0, -346.0]
const PROFILES := [0, 1, 0, 1, 0, 1]
var _fails := 0
var _checks := 0
var _ended := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	_fails += int(not ok)
	print("SNOW_QA ", "PASS " if ok else "FAIL ", label)


func _wait_frames(n: int) -> void:
	for i in n:
		await process_frame


func _memory(label: String) -> Dictionary:
	var snapshot := {
		"objects": int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		"resources": int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"orphans": int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
		"godot_static_bytes": OS.get_static_memory_usage(),
	}
	print("SNOW_QA MEMORY ", label, " ", snapshot)
	return snapshot


func _pct(values: Array[float], percentile: float) -> float:
	return snappedf(values[clampi(ceili(values.size() * percentile) - 1, 0, values.size() - 1)], 0.001)


func _fmt(values: Array[float]) -> Dictionary:
	values.sort()
	return {"p50_ms": _pct(values, .50), "p95_ms": _pct(values, .95), "p99_ms": _pct(values, .99), "samples": values.size()}


func _switch(scene: PackedScene, label: String) -> bool:
	var start := Time.get_ticks_usec()
	var result := change_scene_to_packed(scene)
	if result != OK:
		_check(false, label + " accepts scene change: " + error_string(result))
		return false
	await scene_changed
	print("SNOW_QA SCENE_READY ", label, " wall_ms=", (Time.get_ticks_usec() - start) / 1000.0)
	_check(current_scene != null and current_scene.scene_file_path == scene.resource_path, label + " mounted the actual packed scene")
	return current_scene != null and current_scene.scene_file_path == scene.resource_path


func _check_road(stage: Node3D) -> void:
	var road := stage.get_node("SnowRoad") as Node3D
	var track := road.get_node("UndividedTrack") as MeshInstance3D
	var berms := road.find_children("Berm*", "MeshInstance3D", false, false)
	var stubs := road.find_children("Stub*", "MeshInstance3D", false, false)
	var cigarette := road.find_children("ButtAtFirstThreshold*", "MeshInstance3D", false, false)
	var road_mesh := track.mesh as BoxMesh
	_check(road_mesh.size.is_equal_approx(Vector3(810, .45, 900)) and track.position.is_equal_approx(Vector3(0, -.231, -181)), "authored seamless track extent and position")
	var material := track.material_override as ShaderMaterial
	_check(material != null and material.resource_local_to_scene and material.shader.resource_path.ends_with("/snow_surface.gdshader"), "only one mutable road reveal material per dream instance")
	_check(berms.size() == 78 and stubs.size() == 18 and cigarette.size() == 5, "all fixed dressing instances retained")
	var correctly_shared := berms.size() == 78
	for berm: MeshInstance3D in berms:
		correctly_shared = correctly_shared and berm.mesh == (berms[0] as MeshInstance3D).mesh and berm.material_override == material
	if not berms.is_empty():
		var unit_sphere := (berms[0] as MeshInstance3D).mesh as SphereMesh
		correctly_shared = correctly_shared and unit_sphere.radius == 1.0 and unit_sphere.height == 2.0 and unit_sphere.radial_segments == 12 and unit_sphere.rings == 5
	_check(correctly_shared, "78 exact berms share one sphere mesh and road shader")
	_check(road.get_node("FloatingMemories").get_child_count() > 0 and stage.get_node("RepeatedGarages").get_child_count() >= 14, "floating models and dynamic garage bays remain staged")
	# Compare against a live capture from before the extraction when supplied.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("baseline="):
			_compare_geometry(road, arg.trim_prefix("baseline="))
	# An actual collision check at the centre, verge and both ends.
	await physics_frame
	await physics_frame
	var who := current_scene.get_node("Player") as CharacterBody3D
	var space := road.get_world_3d().direct_space_state
	var count := 0
	for ray in [[Vector3(2, 1, -100), Vector3(2, -.5, -100), &"GroundCollision"],
			[Vector3(3, 1, -100), Vector3(5, 1, -100), &"WalkableVerge"],
			[Vector3(-3, 1, -100), Vector3(-5, 1, -100), &"WalkableVerge"],
			[Vector3(2, 1, -379), Vector3(2, 1, -384), &"Limit"],
			[Vector3(2, 1, 10), Vector3(2, 1, 14), &"Limit"]]:
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(ray[0], ray[1], 1, [who.get_rid()]))
		if not hit.is_empty() and str(hit.collider.name).begins_with(ray[2]):
			count += 1
	_check(count == 5, "physics hits ground, both verges and both ends")


func _compare_geometry(road: Node3D, baseline_path: String) -> void:
	var file := FileAccess.open(baseline_path, FileAccess.READ)
	if not file:
		_check(false, "pre-change live geometry baseline opens")
		return
	var signatures: Array = file.get_var()
	var indices: Dictionary = {}
	var mismatches: Array[String] = []
	for spec: Array in signatures:
		var kind: String = spec[0]
		var occurrence: int = indices.get(kind, 0) + 1
		indices[kind] = occurrence
		var key := kind if kind in ["UndividedTrack", "GroundCollision"] else kind + "%02d" % occurrence
		var item := road.get_node_or_null(key) as Node3D
		if item == null or not item.transform.is_equal_approx(spec[1]):
			mismatches.append(key + ":transform")
			continue
		if item is MeshInstance3D:
			var s := item.mesh as SphereMesh
			var b := item.mesh as BoxMesh
			var dimensions := Vector3(s.radius, s.height, s.radial_segments) if s else b.size
			if not dimensions.is_equal_approx(spec[2]) or (s.rings if s else 0) != spec[3] or item.cast_shadow != spec[4] or item.layers != spec[5]:
				mismatches.append(key + ":mesh")
		elif item is StaticBody3D:
			if not item.get_node("Shape").shape.size.is_equal_approx(spec[2]) or item.collision_layer != spec[3] or item.collision_mask != spec[4] or item.has_meta("snow_road_verge") != spec[5]:
				mismatches.append(key + ":shape")
	_check(signatures.size() == 107 and mismatches.is_empty(), "107 original live transforms, meshes, collision shapes and render flags: " + str(mismatches))


func _check_crt(stage: Node3D, player: Node3D) -> void:
	var passage: Node = stage.get_node("MemoryPassage")
	var crt := stage.get_node("EmptyHall/MutedCRT") as OmniLight3D
	var sleeve := stage.get_node("EmptyHall/CRTOnHisSleeve") as OmniLight3D
	player.set_physics_process(false)
	player.global_position = Vector3(0, .15, -254)
	player.reset_physics_interpolation()
	await _wait_frames(180)
	var near_energy := sleeve.light_energy
	var house_energy := crt.light_energy
	_check(near_energy > .45 and near_energy < .64 and house_energy > .965 and house_energy < 1.215, "near CRT plays authored sine with sleeve distance envelope")
	passage.set_process(false)
	await _wait_frames(15)
	_check(is_equal_approx(sleeve.light_energy, near_energy) and is_equal_approx(crt.light_energy, house_energy), "stage does not overwrite paused CRT owner")
	passage.set_process(true)
	await _wait_frames(15)
	_check(not is_equal_approx(sleeve.light_energy, near_energy) and not is_equal_approx(crt.light_energy, house_energy), "same owner resumes both flicker curves")
	player.global_position = Vector3(0, .15, -191)
	player.reset_physics_interpolation()
	await _wait_frames(180)
	_check(sleeve.light_energy < .01 and crt.light_energy > .965, "sleeve attenuates and main CRT retains intentional distant glow")
	var material_count := 0
	for material: ShaderMaterial in passage._weather_materials:
		if material.get_shader_parameter(&"memory_places") == passage.pocket_places and material.get_shader_parameter(&"memory_brushes") == passage.pocket_brushes:
			material_count += 1
	_check(material_count == 3, "opaque, glass and paper see the same authored locations and live fog field")


func _watch_ink(stage: Node3D) -> Array[WeakRef]:
	var measured: Dictionary[int, WeakRef] = {}
	for path in ["SnowRoad/FloatingMemories", "SixteenStoreys/TiltedBottle/MemoriesInTheCurrent"]:
		var group := stage.get_node(path)
		for mesh: MeshInstance3D in group.find_children("*", "MeshInstance3D", true, false):
			if mesh.mesh == null:
				continue
			for surface in mesh.mesh.get_surface_count():
				var ink := mesh.get_active_material(surface) as ShaderMaterial
				if ink and ink.shader.resource_path.ends_with("/drift_ink.gdshader"):
					measured[ink.get_instance_id()] = weakref(ink)
	var result: Array[WeakRef] = []
	result.assign(measured.values())
	return result


func _run() -> void:
	if DisplayServer.get_name() != "headless":
		push_error("SNOW_QA: this probe requires a headless display. It cannot certify GPU speed.")
		quit(2)
		return
	create_timer(900.0).timeout.connect(func():
		if not _ended:
			print("SNOW_QA TIMEOUT")
			quit(3))
	var prefs: Node = root.get_node("TapePreferences")
	prefs.storage_path = "user://qa-snow-perf-%d.cfg" % OS.get_process_id()
	prefs.set_render_profile(1, false)
	var real_dummy_status: Dictionary = prefs.get_render_quality_status()
	_check(real_dummy_status.profile == 1 and real_dummy_status.effective_profile == 0 and not real_dummy_status.low_content_budget, "honest Dummy status: requested LOW, effective Original")
	var quality := prefs.get_node("RenderQuality")
	# Only the explicit content-settings A/B below simulates a display. No
	# effective viewport supersampling or GPU result is inferred from this.
	quality.set("_has_display", true)
	prefs.set_render_profile(0, false)
	var t := Time.get_ticks_usec()
	var church := load(CHURCH) as PackedScene
	var dream := load(DREAM) as PackedScene
	print("SNOW_QA COLD_RESOURCE_LOAD main_and_dream_ms=", (Time.get_ticks_usec() - t) / 1000.0)
	if not (church and dream) or not await _switch(church, "baseline church"):
		quit(3)
		return
	await Lifecycle.settle(self, true)
	_memory("baseline")
	var lifecycle := Lifecycle.new()
	var resting_samples: Array[Dictionary] = []
	var material: WeakRef
	for i in PROFILES.size():
		var profile: int = PROFILES[i]
		prefs.set_render_profile(profile, false)
		var label := "cycle=%d profile=%s" % [i + 1, "Original" if profile == 0 else "Low content simulation"]
		lifecycle.watch(current_scene)
		if not await _switch(dream, label + " dream3"):
			quit(3)
			return
		await Lifecycle.settle(self)
		_check(lifecycle.expect_freed(label + " former church"), "previous church were freed")
		var stage := current_scene.get_node("StoryStage") as Node3D
		var player := current_scene.get_node("Player") as CharacterBody3D
		var wind := stage.get_node("WindSnow") as GPUParticles3D
		_check(wind.amount == (380 if profile == 1 else 950) and is_equal_approx(wind.preprocess, 1.1 if profile == 1 else 4.0), label + " live snow amount/warmup")
		var status: Dictionary = prefs.get_render_quality_status()
		print("SNOW_QA PROFILE ", label, " driver=", status.rendering_driver, " display=", status.display_server,
			" render_device=", RenderingServer.get_rendering_device() != null, " target=", status.target_3d_scale, " viewport_setting=", status.scale)
		if i == 0:
			await _check_road(stage)
			await _check_crt(stage, player)
		material = weakref(stage.get_node("SnowRoad/UndividedTrack").material_override)
		var ink_refs := _watch_ink(stage)
		player.can_move = false
		player.set_physics_process(false)
		var loop_wall: Array[float] = []
		for z in ROUTE:
			player.global_position = Vector3(0, .15, z)
			player.reset_physics_interpolation()
			await _wait_frames(6)
			var previous_tick := Time.get_ticks_usec()
			for sample in 16:
				await process_frame
				var tick := Time.get_ticks_usec()
				loop_wall.append((tick - previous_tick) / 1000.0)
				previous_tick = tick
		print("SNOW_QA HEADLESS_LOOP_WALL ", label, " ", _fmt(loop_wall), " (not GPU frame time)")
		lifecycle.watch(current_scene)
		if not await _switch(church, label + " church"):
			quit(3)
			return
		await Lifecycle.settle(self, true)
		_check(lifecycle.expect_freed(label + " former dream"), "previous Dream 3 actors/audio/viewports freed")
		_check(material.get_ref() == null, "scene-local reveal material was freed")
		var retained_ink := 0
		for material_ref in ink_refs:
			retained_ink += int(material_ref.get_ref() != null)
		_check(ink_refs.size() > 0 and retained_ink == 0,
			"floating and submerged ink after exit (sampled %d, retained %d)" % [ink_refs.size(), retained_ink])
		resting_samples.append(_memory(label + " return"))
	var stable_ownership := true
	for key in ["resources", "nodes", "orphans"]:
		for s: Dictionary in resting_samples:
			stable_ownership = stable_ownership and s[key] == resting_samples[-1][key]
	_check(stable_ownership, "resource, node and orphan counts stable across same-scene return cycles")
	var first := resting_samples[0]
	var last := resting_samples[-1]
	print("SNOW_QA RETURN_DELTA objects=", int(last.objects) - int(first.objects),
		" godot_static_bytes=", int(last.godot_static_bytes) - int(first.godot_static_bytes), " (not OS RSS or GPU RID count)")
	quality.set("_has_display", false)
	prefs.set_render_profile(0, false)
	_ended = true
	print("SNOW_QA_RESULT checks=", _checks, " fails=", _fails, " (Dummy; no FPS, GPU, VRAM or full-game validation)")
	quit(int(_fails > 0))
