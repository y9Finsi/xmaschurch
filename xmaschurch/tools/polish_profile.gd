extends Node
## Run uncapped graphical Godot at the same resolution on both revisions.
## -- night|day [--shots=/absolute/dir] [--short]. Use --headless -- audit for startup/resource counts only.

const VIEWS := [
	["approach", Vector3(-2.2, 1.71, 21.82), Vector3(0, 4.1, 12.0)],
	["nave", Vector3(.10, 1.70, 4.35), Vector3(0, 2.90, -10.10)],
	["altar", Vector3(.25, 1.93, -6.10), Vector3(0, 1.85, -10.02)],
	["kitchen", Vector3(10.32, 1.7, .45), Vector3(13.19, 1.10, -.08)],
	["bedroom", Vector3(10.61, 1.65, -5.67), Vector3(13.62, 1.17, -5.23)],
	["roof", Vector3(2.07, 19.48, -10.65), Vector3(.1, 18.2, 2.0)],
	["sauna", Vector3(.52, 1.71, 1.82), Vector3(-.65, 1.05, -1.74)],
]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.NIGHT if args.has("night") else GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	var begin := Time.get_ticks_usec()
	var main := load("res://main.tscn") as PackedScene
	var loaded := Time.get_ticks_usec()
	var world := main.instantiate() as Node3D
	var instantiated := Time.get_ticks_usec()
	add_child(world)
	var ready := Time.get_ticks_usec()
	var lights := world.find_children("*", "Light3D", true, false)
	var visible_lights := 0
	var zero_lights := 0
	var zero_shadow_lights := 0
	for light: Light3D in lights:
		if not light.is_visible_in_tree():
			continue
		visible_lights += 1
		if is_zero_approx(light.light_energy):
			zero_lights += 1
			if light.shadow_enabled:
				zero_shadow_lights += 1
	print("PROFILE_START ", JSON.stringify({
		"load_ms": float(loaded - begin) / 1000.0,
		"instantiate_ms": float(instantiated - loaded) / 1000.0,
		"ready_ms": float(ready - instantiated) / 1000.0,
		"visible_lights": visible_lights,
		"zero_lights": zero_lights,
		"zero_shadow_lights": zero_shadow_lights,
		"phase": GameState.phase,
		"godot": Engine.get_version_info().string,
		"display": DisplayServer.get_name(),
		"renderer": RenderingServer.get_current_rendering_method(),
		"driver": RenderingServer.get_current_rendering_driver_name(),
		"device": RenderingServer.get_video_adapter_name(),
	}))
	if args.has("audit"):
		_audit(world)
		get_tree().quit()
		return
	if DisplayServer.get_name() == "headless":
		push_error("Graphical rendering is required (use -- audit for the headless inventory).")
		get_tree().quit(2)
		return

	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var player := world.get_node("Игрок") as CharacterBody3D
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("CanvasLayer").hide()
	var camera := player.get_node("Camera3D") as Camera3D
	camera.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var psx := world.get_node("Системы/Эффекты экрана/PSXRect") as ColorRect
	if not psx.is_visible_in_tree() or psx.material == null:
		push_error("PSX effect missing from benchmark")
		get_tree().quit(2)
		return
	var vp := get_viewport()
	var vr := vp.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vr, true)
	var shot_dir := ""
	for arg in args:
		if arg.begins_with("--shots="):
			shot_dir = arg.trim_prefix("--shots=")
			DirAccess.make_dir_recursive_absolute(shot_dir)
	var warmup := 24 if args.has("--short") else 75
	var samples := 40 if args.has("--short") else 160
	var sauna := world.get_node("Двор/Баня") as Node3D
	for view: Array in VIEWS:
		var offset := sauna.global_position if view[0] == "sauna" else Vector3.ZERO
		camera.global_position = view[1] + offset
		camera.look_at(view[2] + offset, Vector3.UP)
		camera.reset_physics_interpolation()
		camera.make_current()
		for i in warmup:
			await RenderingServer.frame_post_draw
		var elapsed: Array[float] = []
		var process: Array[float] = []
		var physics: Array[float] = []
		var rendering_cpu: Array[float] = []
		var rendering_gpu: Array[float] = []
		var draws: Array[float] = []
		var shadow_draws: Array[float] = []
		var primitives: Array[float] = []
		var last := Time.get_ticks_usec()
		for i in samples:
			await RenderingServer.frame_post_draw
			var now := Time.get_ticks_usec()
			elapsed.append(float(now - last) / 1000.0)
			last = now
			process.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			physics.append(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
			rendering_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vr))
			rendering_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vr))
			draws.append(float(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
			shadow_draws.append(float(vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)))
			primitives.append(float(vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)))
		print("PROFILE_VIEW ", JSON.stringify({
			"view": view[0], "viewport": str(vp.get_texture().get_size()), "samples": samples,
			"frame_ms_p50": _percentile(elapsed, .5), "frame_ms_p95": _percentile(elapsed, .95),
			"engine_process_monitor_ms_p50": _percentile(process, .5), "physics_cpu_ms_p50": _percentile(physics, .5),
			"viewport_cpu_ms_p50": _percentile(rendering_cpu, .5), "viewport_gpu_ms_p50": _percentile(rendering_gpu, .5),
			"draws_p50": _percentile(draws, .5), "shadow_draws_p50": _percentile(shadow_draws, .5),
			"primitives_p50": _percentile(primitives, .5),
			"texture_mib": Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0,
		}))
		if shot_dir != "":
			var im := vp.get_texture().get_image()
			var filename := "%s-%s.png" % ["night" if args.has("night") else "day", view[0]]
			if im == null or im.save_png(shot_dir.path_join(filename)) != OK:
				push_error("Could not write profile screenshot: " + filename)
				get_tree().quit(2)
				return
	get_tree().quit()


func _percentile(values: Array[float], fraction: float) -> float:
	values.sort()
	return snappedf(values[ceili((values.size() - 1) * fraction)], .001)


func _audit(world: Node3D) -> void:
	var surfaces := {}
	var big := {}
	var counts := {}
	for mi: MeshInstance3D in world.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree() or not mi.mesh:
			continue
		var count := mi.mesh.get_surface_count()
		counts[mi.mesh] = int(counts.get(mi.mesh, 0)) + 1
		var total_vertices := 0
		for i in count:
			total_vertices += (mi.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var mat := mi.get_active_material(i) as BaseMaterial3D
			if not mat:
				continue
			for tex: Texture2D in [mat.albedo_texture, mat.normal_texture, mat.roughness_texture, mat.ao_texture, mat.metallic_texture]:
				if tex and maxi(tex.get_width(), tex.get_height()) > 1024 and not big.has(tex):
					big[tex] = true
					print("PROFILE_BIG_TEXTURE ", JSON.stringify([tex.resource_path, tex.get_width(), tex.get_height(), str(world.get_path_to(mi))]))
		if total_vertices > 30000 and not surfaces.has(mi.mesh):
			surfaces[mi.mesh] = true
			print("PROFILE_BIG_MESH ", JSON.stringify([mi.mesh.resource_path, total_vertices, str(world.get_path_to(mi))]))
	print("PROFILE_AUDIT ", JSON.stringify({"unique_lit_meshes": counts.size(), "large_textures": big.size()}))
