extends Node
## Regression: real main.tscn and F1 phase controls, isolated test HOME.
const MCP := preload("res://tools/tape_mcp_probe.gd")
const PixelDither := preload("res://scripts/pixel_dither.gd")
var tree: SceneTree
var checks := 0
var failed := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL "), message)
	if not ok:
		failed += 1

func press(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await tree.process_frame

func settle() -> void:
	await tree.create_timer(6.0, true).timeout

func run() -> void:
	tree = get_tree()
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not OS.get_user_data_dir().begins_with(args[0].path_join("Library/Application Support/")) or DisplayServer.get_name() != "headless":
		printerr("Require isolated HOME and headless QA")
		tree.quit(2)
		return
	tree.create_timer(150).timeout.connect(func(): printerr("Author interior QA timeout"); tree.quit(3))
	tree.current_scene = null
	var mcp := MCP.new()
	check(await mcp.open(self), "Authenticated own Runtime MCP")
	await press(KEY_F1)
	var entry: Dictionary = DebugMenu._locations.filter(func(item: Dictionary):return item.id == "church_day1_morning").front()
	for row in DebugMenu._list_vbox.get_children():
		if row is HBoxContainer and row.get_child(0).text == entry.title:
			(row.get_child(0) as Button).pressed.emit()
			break
	while DebugMenu._jump_in_progress:
		await tree.process_frame
	await settle()
	var player := DebugMenu._get_player()
	var camera := tree.root.get_camera_3d()
	check(tree.current_scene.scene_file_path == "res://main.tscn" and GameState.day == 1 and player != null and camera == player.get_node_or_null("Camera3D"), "F1 Day 1 actual gameplay camera")
	if camera == null or player == null:
		tree.quit(1)
		return
	check(not (await mcp.read_node(camera)).is_empty(), "Runtime MCP reads actual camera")
	var base_fov := camera.fov
	var base_cull := camera.cull_mask
	var inside_pose := player.global_transform
	var values := [
		["day", "day_inside", 4.66, 620., 69., 20.32, 1.818922, .0289, .15, Vector3(35.3,15.4,.07), .3705],
		["evening", "evening_inside", 2.32, 521., 94., 18.62, .88175267, .0412, .30, Vector3(42.6,5.,.14), .3705],
		["night", "night_inside", 1.15, 953., 63., 15.72, 1.27626586, .0894, .86, Vector3(50.6,9.8,.10), .234],
	]
	for item in values:
		await press(KEY_F1)
		(DebugMenu._phase_buttons[item[0]] as Button).pressed.emit()
		await press(KEY_F1)
		await settle()
		var status := WorldCameraLook.get_look_status()
		print("STATUS ", item[0], " ", JSON.stringify(status))
		check(status.photo_context == item[1] and status.author_interior_profile == item[1], item[0] + " interior context")
		var dither := WorldCameraLook.get_pixel_dither_status()
		check(dither.active and dither.settings == PixelDither.default_settings() and dither.lookup_size == Vector2i.ZERO, item[0] + " global approved PixelDither")
		check(absf(status.photo_fstop - item[2]) < .001 and absf(status.photo_iso - item[3]) < .001 and absf(status.photo_shutter_seconds - 1.0/item[4]) < .00001 and absf(status.photo_base_ev-item[5]) < .001, item[0] + " exact optics")
		check(absf(status.photo_exposure_multiplier - item[6]) < .002 and absf(status.grain-item[7]) < .0002 and absf(status.vignette-item[8]) < .0002, item[0] + " exposure/grain/vignette parity")
		check(absf(status.effective_lut_strength-item[10]) < .0001 and (status.grade_owner == "interior_canvas" if item[0] == "night" else status.grade_owner in ["native", "canvas"]), item[0] + " LUT ownership and strength")
		var env := camera.get_world_3d().environment
		if WorldCameraLook._native_supported:
			check((env.adjustment_color_correction == null and env.has_meta(WorldCameraLook.CANVAS_GRADE_META) and WorldCameraLook._use_display_grade) if item[0] == "night" else (env.adjustment_color_correction != null and not env.has_meta(WorldCameraLook.CANVAS_GRADE_META) and not WorldCameraLook._use_display_grade), item[0] + " single LUT owner, no double grade")
		var dof := camera.attributes as CameraAttributesPractical
		var expected_dof: Vector3 = item[9]
		check(dof != null and dof.dof_blur_far_enabled and not dof.dof_blur_near_enabled and absf(dof.dof_blur_far_distance - expected_dof.x) < .001 and absf(dof.dof_blur_far_transition - expected_dof.y) < .001 and absf(dof.dof_blur_amount-expected_dof.z) < .001, item[0] + " far DOF")
		check(camera.fov == base_fov and camera.cull_mask == base_cull and tree.root.get_camera_3d() == camera, item[0] + " unchanged FOV, cull mask, active camera")
		# Enter actual CameraLab: untouched auto must reproduce normal gameplay.
		await press(KEY_F1)
		var btn := DebugMenu._ui.find_child("CameraLabButton",true,false) as Button
		btn.pressed.emit()
		await tree.process_frame
		var lab: Node = DebugMenu._camera_lab
		var config: Dictionary = lab.get_config()
		check(lab.active and absf(config.photography.exposure_multiplier-item[6]) < .002 and absf(config.photography.grain-item[7]) < .0002 and absf(config.photography.vignette-item[8]) < .0002 and absf(config.lut.effective_strength-item[10]) < .0001, item[0] + " CameraLab auto exports live look")
		check(config.dof.far_enabled and absf(config.dof.far_distance_m-expected_dof.x) < .001, item[0] + " CameraLab inherits DOF")
		var preset: int = lab.OPTICS_KEYS.find(item[1])
		(lab._controls.preset as OptionButton).select(preset)
		(lab._controls.preset as OptionButton).item_selected.emit(preset)
		var explicit: Dictionary = lab.get_config()
		check(absf(explicit.photography.exposure_multiplier-item[6]) < .0001 and absf(explicit.photography.grain-item[7]) < .0001 and absf(explicit.photography.vignette-item[8]) < .0001 and absf(explicit.lut.effective_strength-item[10]) < .0001 and explicit.dof.far_enabled and absf(explicit.dof.far_distance_m-expected_dof.x)<.001, item[0] + " named preset reproduces original exported look")
		await press(KEY_ESCAPE)
		await tree.process_frame
		check(not lab.active and tree.root.get_camera_3d() == camera and not tree.paused, item[0] + " exits to normal camera")
	# Move the PLAYER only in this isolated test, keeping real lighting bounds.
	player.global_position = Vector3(0, .1, 25.)
	player.get_node("Head/PlayerPhantomCamera").teleport_position()
	await settle()
	var out := WorldCameraLook.get_look_status()
	check(out.photo_context == "night_outside" and out.author_interior_profile.is_empty() and absf(out.effective_lut_strength - .3705) < .0001, "Exterior uses unchanged original LUT/profile")
	check(camera.attributes == null and not out.gameplay_dof_active, "Exterior restores original camera attributes")
	check(WorldCameraLook.get_pixel_dither_status().active and WorldCameraLook.get_pixel_dither_status().settings == PixelDither.default_settings(), "Exterior retains global PixelDither")
	check(camera.get_world_3d().environment.adjustment_color_correction != null and not camera.get_world_3d().environment.has_meta(WorldCameraLook.CANVAS_GRADE_META), "Exterior restores native LUT slot")
	player.global_transform = inside_pose
	player.get_node("Head/PlayerPhantomCamera").teleport_position()
	await settle()
	check(WorldCameraLook.get_look_status().author_interior_profile == "night_inside" and camera.attributes is CameraAttributesPractical, "Re-entry restores night DOF and interior profile")
	# A real standalone cinematic camera must not inherit the player's DOF or custom grade.
	var cut := Camera3D.new()
	tree.current_scene.add_child(cut)
	cut.global_transform = camera.global_transform
	cut.make_current()
	await tree.process_frame
	await settle()
	var cut_status := WorldCameraLook.get_look_status()
	check(cut.attributes == null and camera.attributes == null and cut_status.author_interior_profile.is_empty() and cut_status.grade_owner in ["native", "canvas"], "Scripted camera remains authored; player DOF restored")
	check(WorldCameraLook.get_pixel_dither_status().active and WorldCameraLook.get_pixel_dither_status().settings == PixelDither.default_settings(), "Scripted gameplay camera receives approved PixelDither")
	camera.make_current()
	cut.queue_free()
	await settle()
	check(WorldCameraLook.get_look_status().author_interior_profile == "night_inside", "Returning to player restores interior")
	print("AUTHOR INTERIORS ", checks-failed, "/",checks)
	tree.quit(0 if failed == 0 else 1)
