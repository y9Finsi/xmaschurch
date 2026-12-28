extends Node
## Invoked only with isolated HOME, headless. Never touch the real clipboard.
const MCP := preload("res://tools/tape_mcp_probe.gd")
const PixelDither := preload("res://scripts/pixel_dither.gd")
var checks := 0
var failed := 0
var tree: SceneTree

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	print(("PASS " if ok else "FAIL "), what)
	if not ok:
		failed += 1

func press(code: Key, physical := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		if physical:
			event.physical_keycode = code
		else:
			event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await tree.process_frame

func hold(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)

func open_lab() -> Node:
	await press(KEY_F1)
	check(DebugMenu._menu_open and tree.paused, "F1 opens and pauses world")
	var button := DebugMenu._ui.find_child("CameraLabButton", true, false) as Button
	check(button != null, "Debug-only camera button exists")
	if button == null:
		return null
	button.pressed.emit()
	await tree.process_frame
	return DebugMenu._camera_lab


func check_palette_lattice() -> void:
	var parsed := PixelDither.parse_palette("#000000, #aB12cd; FFFFFF")
	check(parsed.ok and parsed.colors == ["#000000", "#AB12CD", "#FFFFFF"], "Ordered HEX normalization without asset loading")
	check(not PixelDither.parse_palette("bad #123456").ok and not PixelDither.parse_palette("#000000").ok, "Malformed/short palettes rejected")
	var colors: Array = PixelDither.EGA16
	var lookup := PixelDither.build_lookup(16, colors)
	var equal := lookup != null and lookup.get_width() == 256 and lookup.get_height() == 16
	var count := 0
	var float_mismatches := 0
	var non_ties := 0
	if lookup != null:
		for b in 16:
			for g in 16:
				for r in 16:
					var v := Vector3(r / 15., g / 15., b / 15.)
					var best := Color.BLACK
					var min_distance := 0x7FFFFFFF
					var float_best := Color.BLACK
					var float_distance := INF
					var float_best_exact := 0
					for entry in colors:
						var c := Color.html(entry)
						var dr := 255*r - 15*roundi(c.r*255.)
						var dg := 255*g - 15*roundi(c.g*255.)
						var db := 255*b - 15*roundi(c.b*255.)
						var exact := dr*dr + dg*dg + db*db
						if exact < min_distance:
							min_distance = exact
							best = c
						var fdr := v.x - c.r
						var fdg := v.y - c.g
						var fdb := v.z - c.b
						var distance := fdr*fdr + fdg*fdg + fdb*fdb
						if distance < float_distance:
							float_distance = distance
							float_best = c
							float_best_exact = exact
					var actual := lookup.get_pixel(r + g * 16, b)
					if actual.to_html(false).to_upper() == best.to_html(false).to_upper():
						count += 1
					if actual.to_html(false).to_upper() != float_best.to_html(false).to_upper():
						float_mismatches += 1
						if float_best_exact != min_distance:
							non_ties += 1
	check(equal and count == 4096, "All 4096 EGA lattice cells match exact brute-force nearest palette: %d/4096" % count)
	check(non_ties == 0, "Original floating nearest search differs only on mathematical ties: %d ties, %d non-ties" % [float_mismatches, non_ties])
	var tie := PixelDither.build_lookup(3, ["#FF0000", "#0000FF"])
	check(tie.get_pixel(4, 1).to_html(false).to_upper() == "FF0000", "Equal-distance tie retains first ordered palette color")

func test_pixel_dither(lab: Node) -> void:
	var legacy: float = WorldCameraLook.get_look_status().psx
	var status := WorldCameraLook.get_pixel_dither_status()
	check(status.active and lab._controls.pixel_enabled.button_pressed and is_equal_approx(status.legacy_psx_effective, legacy * .92), "Author's approved default active, legacy PSX crossfaded by .08")
	check(status.settings == PixelDither.default_settings() and status.lookup_size == Vector2i.ZERO, "CameraLab starts with exact author RGB preset and no lookup")
	var jump := lab._panel.find_child("PixelDitherShortcut", true, false) as Button
	check(jump != null, "PixelDither shortcut in actual camera menu")
	if jump != null:
		jump.pressed.emit()
		await tree.process_frame
		var scroll := lab._panel.find_children("*", "ScrollContainer", true, false).front() as ScrollContainer
		check(scroll.scroll_vertical > 0, "Shortcut scrolls directly to PixelDither controls")
	(lab._controls.ev_trim as HSlider).value = .25
	(lab._controls.fov as HSlider).value = 90
	(lab._controls.pixel_mode as OptionButton).select(0)
	(lab._controls.pixel_mode as OptionButton).item_selected.emit(0)
	(lab._controls.pixel_enabled as CheckButton).button_pressed = true
	status = WorldCameraLook.get_pixel_dither_status()
	check(status.active and status.lookup_size == Vector2i.ZERO and WorldCameraLook._finish.get_shader_parameter("pixel_dither_use_palette") == false, "RGB mode active without palette lookup")
	(lab._controls.pixel_intensity as HSlider).value = 1.
	status = WorldCameraLook.get_pixel_dither_status()
	check(is_zero_approx(status.legacy_psx_effective), "Full intensity replaces legacy PSX")
	(lab._controls.pixel_intensity as HSlider).value = 0.
	status = WorldCameraLook.get_pixel_dither_status()
	check(not status.active and is_equal_approx(status.legacy_psx_effective, legacy) and WorldCameraLook._finish.get_shader_parameter("pixel_dither_enabled") == false, "Zero intensity fully restores legacy PSX while toggle stays on")
	(lab._controls.pixel_intensity as HSlider).value = .65
	(lab._controls.pixel_mode as OptionButton).select(1)
	(lab._controls.pixel_mode as OptionButton).item_selected.emit(1)
	(lab._controls.pixel_levels as HSlider).value = 7
	(lab._controls.pixel_threshold as HSlider).value = .37
	(lab._controls.pixel_size as HSlider).value = 8
	(lab._controls.pixel_ordered as CheckButton).button_pressed = true
	(lab._controls.pixel_dither_size as HSlider).value = 5
	lab._pixel_palette_input.text = "#102030, #EEDDCC, #556677"
	for button in lab._panel.find_children("*", "Button", true, false):
		if button.text == "Применить HEX-палитру":
			button.pressed.emit()
			break
	status = WorldCameraLook.get_pixel_dither_status()
	check(status.active and status.lookup_size == Vector2i(49, 7) and status.settings.palette_hex == ["#102030", "#EEDDCC", "#556677"], "Palette mode builds tiny exact lattice and preserves ordered custom HEX")
	var shader := WorldCameraLook._finish
	check(shader.get_shader_parameter("pixel_dither_levels") == 7 and shader.get_shader_parameter("pixel_dither_scale") == 8 and shader.get_shader_parameter("pixel_dither_ordered") == true and shader.get_shader_parameter("pixel_dither_size") == 5 and is_equal_approx(float(shader.get_shader_parameter("pixel_dither_threshold")), .37), "All real PixelDither shader uniforms receive live controls")
	check(is_equal_approx(status.legacy_psx_effective, legacy * .35), "Intensity crossfades existing PSX")
	var lookup_id: int = WorldCameraLook._pixel_dither_lookup.get_instance_id()
	(lab._controls.pixel_intensity as HSlider).value = .63
	(lab._controls.pixel_threshold as HSlider).value = .42
	check(WorldCameraLook._pixel_dither_lookup.get_instance_id() == lookup_id, "Non-palette controls do not rebuild lookup")
	lab._pixel_palette_input.text = "#GGGGGG, #FFFFFF"
	lab._apply_custom_palette()
	check(lab._pixel_dither_settings().palette_hex == ["#102030", "#EEDDCC", "#556677"] and WorldCameraLook._pixel_dither_lookup.get_instance_id() == lookup_id, "Invalid HEX leaves active palette intact")
	var config: Variant = JSON.parse_string(lab.get_pixel_dither_json())
	check(config is Dictionary and config.schema == "xmaschurch.pixeldither" and config.version == 1 and config.settings.levels == 7 and config.settings.pixel_size == 8 and config.settings.dithering_size == 5 and config.settings.dithering and is_equal_approx(config.settings.intensity, .63) and is_equal_approx(config.settings.threshold, .42) and config.settings.palette_hex == ["#102030", "#EEDDCC", "#556677"], "Separate JSON export contains exact settings and ordered HEX")
	check(not lab.get_config().has("pixel_dither"), "Existing optics configuration stays independent")
	for button in lab._panel.find_children("*", "Button", true, false):
		if button.text == "Скопировать PixelDither":
			button.pressed.emit()
			check("Clipboard недоступен" in lab._status.text, "Separate copy button handles headless clipboard without touching user data")
			break
	lab.reset_profile()
	check(WorldCameraLook.get_pixel_dither_status().active and lab._pixel_dither_settings().palette_hex == config.settings.palette_hex, "Reset optics leaves PixelDither preset active")
	(lab._controls.ev_trim as HSlider).value = .25
	(lab._controls.fov as HSlider).value = 90
	for button in lab._panel.find_children("*", "Button", true, false):
		if button.text == "Сброс PixelDither":
			button.pressed.emit()
			break
	check(WorldCameraLook.get_pixel_dither_status().active and lab._pixel_dither_settings() == PixelDither.default_settings() and is_equal_approx(lab.camera.fov, 90.) and is_equal_approx(lab._value("ev_trim"), .25), "PixelDither reset restores approved default and preserves optics")
	lab.reset_profile()


func run() -> void:
	tree = get_tree()
	var args := OS.get_cmdline_user_args()
	var native := "native" in args
	var isolated := OS.get_environment("GODOT_QA_OUTPUT").path_join("home") if native else (args[0] if not args.is_empty() else "")
	if isolated.is_empty() or not OS.get_user_data_dir().begins_with(isolated.path_join("Library/Application Support/")) or (not native and DisplayServer.get_name() != "headless"):
		printerr("Camera QA requires isolated macOS HOME and --headless or guarded native runner")
		tree.quit(2)
		return
	var timer := tree.create_timer(150)
	timer.timeout.connect(func(): printerr("Camera QA timeout"); tree.quit(3))
	tree.current_scene = null
	var mcp := MCP.new()
	check(await mcp.open(self), "Authenticated local Runtime MCP")
	# Real authored gameplay scene, entered through the existing location menu.
	await press(KEY_F1)
	var entry: Dictionary = DebugMenu._locations.filter(func(item: Dictionary):return item.id == "dream_1_walk").front()
	for row in DebugMenu._list_vbox.get_children():
		if row is HBoxContainer and row.get_child(0).text == entry.title:
			(row.get_child(0) as Button).pressed.emit()
			break
	while DebugMenu._jump_in_progress:
		await tree.process_frame
	for i in 12:
		await tree.process_frame
	var scene := tree.current_scene
	var original := tree.root.get_camera_3d()
	var player := DebugMenu._get_player()
	check(original != null and player != null, "Real dream location entered")
	var dream_status := WorldCameraLook.get_look_status()
	check(dream_status.directed_dream and dream_status.author_interior_profile.is_empty() and not dream_status.gameplay_dof_active and is_equal_approx(dream_status.effective_lut_strength, .234), "Directed dream keeps original grade and optics; no authored gameplay DOF")
	var production_dither := WorldCameraLook.get_pixel_dither_status()
	check(production_dither.active and production_dither.settings == PixelDither.default_settings() and production_dither.lookup_size == Vector2i.ZERO, "Gameplay dream receives exact author preset without debug camera")
	var production_shader := WorldCameraLook._finish
	check(production_shader.get_shader_parameter("pixel_dither_enabled") == true and production_shader.get_shader_parameter("pixel_dither_use_palette") == false and production_shader.get_shader_parameter("pixel_dither_levels") == 3 and production_shader.get_shader_parameter("pixel_dither_scale") == 6 and production_shader.get_shader_parameter("pixel_dither_size") == 6 and production_shader.get_shader_parameter("pixel_dither_ordered") == true and is_equal_approx(float(production_shader.get_shader_parameter("pixel_dither_threshold")), .29) and is_equal_approx(float(production_shader.get_shader_parameter("pixel_dither_intensity")), .08), "Exact user-approved production shader uniforms")
	if original == null or player == null:
		tree.quit(1)
		return
	var day := GameState.day
	var phase := GameState.phase
	var body_pose := player.global_transform
	var original_pose := original.global_transform
	var movement: bool = player.can_move
	var mouse := Input.mouse_mode
	var lab: Node = await open_lab()
	check(is_instance_valid(lab) and lab.active and tree.paused, "Photo mode replaces F1 but freezes tree")
	if not is_instance_valid(lab) or not lab.active:
		tree.quit(1)
		return
	var camera: Camera3D = lab.camera
	check(tree.root.get_camera_3d() == camera and camera != original, "Independent active camera")
	check(camera.global_position.distance_to(original.get_camera_transform().origin) < .001, "Starts at gameplay viewpoint")
	check(not lab.flying and lab._panel.visible, "Controls initially visible")
	var state := await mcp.read_node(camera)
	check(not state.is_empty(), "MCP reads photo camera node")
	if native:
		# Never change the physical pasteboard or force a window foreground.
		# Capture the actual in-game F1 photo panel and a live changed lens.
		for i in 12:
			await tree.process_frame
		var panel_image: Image = await mcp.screenshot()
		check(panel_image != null and not panel_image.is_empty(), "MCP native panel capture")
		if panel_image != null:
			panel_image.save_png(OS.get_environment("GODOT_QA_OUTPUT").path_join("camera-panel.png"))
		(lab._controls.ev_trim as HSlider).value = .75
		(lab._controls.grain as HSlider).value = .04
		(lab._controls.fov as HSlider).value = 92
		(lab._controls.lut as OptionButton).select(1)
		(lab._controls.lut as OptionButton).item_selected.emit(1)
		lab._panel.hide()
		for i in 12:
			await tree.process_frame
		var modified: Image = await mcp.screenshot()
		check(modified != null and not modified.is_empty(), "MCP native changed lens capture")
		if modified != null:
			modified.save_png(OS.get_environment("GODOT_QA_OUTPUT").path_join("camera-modified.png"))
		check(is_equal_approx(camera.fov, 92.) and WorldCameraLook.get_look_status().grade_owner == "debug_off", "Native camera and LUT changes")
		await press(KEY_ESCAPE)
		check(not lab.active and tree.root.get_camera_3d() == original and not tree.paused, "Native Esc restores game")
		print("CAMERA LAB NATIVE ", checks - failed, "/", checks)
		tree.quit(0 if failed == 0 else 1)
		return
	check_palette_lattice()
	await test_pixel_dither(lab)
	await press(KEY_TAB)
	check(lab.flying and not lab._panel.visible, "Tab enters captured flight")
	var start := camera.position
	hold(KEY_W, true)
	for i in 20:
		await tree.process_frame
	hold(KEY_W, false)
	hold(KEY_SPACE, true)
	for i in 20:
		await tree.process_frame
	hold(KEY_SPACE, false)
	check(camera.position.distance_to(start) > .2 and camera.position.y > start.y + .1, "WASD and vertical flight move camera")
	var aim := camera.rotation
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(70, 30)
	Input.parse_input_event(motion)
	await tree.process_frame
	check(not camera.rotation.is_equal_approx(aim), "Mouse rotates preview")
	check(player.global_transform.is_equal_approx(body_pose) and original.global_transform.is_equal_approx(original_pose), "Body and authored camera unchanged during flight")
	check(GameState.day == day and GameState.phase == phase, "Story state unchanged")
	await press(KEY_TAB)
	check(not lab.flying and lab._panel.visible, "Tab restores slider UI")
	(lab._controls.preset as OptionButton).select(5)
	(lab._controls.preset as OptionButton).item_selected.emit(5)
	(lab._controls.iso as HSlider).value = 1600
	(lab._controls.fstop as HSlider).value = 2.0
	(lab._controls.shutter as HSlider).value = 50
	(lab._controls.ev_trim as HSlider).value = .75
	(lab._controls.grain as HSlider).value = .04
	(lab._controls.fov as HSlider).value = 92
	check(is_equal_approx(camera.fov, 92.), "FOV immediately applies to preview only")
	var status := WorldCameraLook.get_look_status()
	check(is_equal_approx(status.photo_iso, 1600.) and is_equal_approx(status.photo_fstop, 2.) and is_equal_approx(status.photo_shutter_seconds, .02), "ISO, aperture & shutter reach global photographic finish")
	check(status.photo_exposure_multiplier > 1.1 and is_equal_approx(status.grain, .04), "EV and grain immediately applied")
	(lab._controls.lut as OptionButton).select(1)
	(lab._controls.lut as OptionButton).item_selected.emit(1)
	check(WorldCameraLook.get_look_status().grade_owner == "debug_off", "LUT disabled via local preview")
	(lab._controls.lut as OptionButton).select(2)
	(lab._controls.lut as OptionButton).item_selected.emit(2)
	(lab._controls.lut_strength as HSlider).value = .5
	check(WorldCameraLook.get_look_status().grade_owner == "debug_canvas", "Explicit LUT preview uses existing single pass")
	if not lab._controls.dof_far.disabled:
		(lab._controls.dof_far as CheckButton).button_pressed = true
		(lab._controls.far_distance as HSlider).value = 12.
		check(camera.attributes is CameraAttributesPractical and camera.attributes.dof_blur_far_enabled and is_equal_approx(camera.attributes.dof_blur_far_distance, 12.), "Private DOF attributes updated")
	var data: Variant = JSON.parse_string(lab.get_config_json())
	check(data is Dictionary and data.schema == "xmaschurch.camera_lab" and data.version == 1 and data.scene == scene.scene_file_path, "Readable versioned JSON identifies real scene")
	check(data.photography.iso == 1600 and data.camera.fov_degrees == 92 and data.pose.position.size() == 3 and data.lut.blend == .5, "JSON includes exact values, camera pose and LUT")
	# Headless clipboard backend is isolated from macOS pasteboard. Exercise
	# the actual copy button without touching the user's clipboard.
	for node in lab._panel.find_children("*", "Button", true, false):
		if node.text == "Скопировать конфиг":
			node.pressed.emit()
			check("Clipboard недоступен" in lab._status.text, "Copy config button handles headless clipboard without touching macOS")
			break
	lab.reset_profile()
	check(is_equal_approx(camera.fov, original.fov) and lab._selected("preset") == 0 and lab._selected("lut") == 0, "Reset restores authored optics and camera")
	lab._reset_pose()
	check(camera.global_position.distance_to(original.get_camera_transform().origin) < .001, "Reset pose returns to initial viewpoint")
	(lab._controls.pixel_enabled as CheckButton).button_pressed = true
	check(WorldCameraLook.get_pixel_dither_status().active, "PixelDither active before leaving camera lab")
	await press(KEY_ESCAPE)
	check(WorldCameraLook.get_pixel_dither_status().active and WorldCameraLook.get_pixel_dither_status().settings == PixelDither.default_settings() and WorldCameraLook.get_pixel_dither_status().lookup_size == Vector2i.ZERO, "Exit restores author preset and removes temporary lookup")
	check(not lab.active and not tree.paused and tree.root.get_camera_3d() == original and Input.mouse_mode == mouse, "Esc restores camera, pause and mouse")
	check(player.can_move == movement, "Gameplay movement restored")
	# Re-enter, use F1 to return to debugging locations and then travel.
	lab = await open_lab()
	check(lab.active, "Can re-enter camera lab")
	await press(KEY_F1)
	check(not lab.active and DebugMenu._menu_open and tree.paused, "F1 returns to location selector")
	await press(KEY_F1)
	lab = await open_lab()
	check(lab.active, "Can open again before scene handoff")
	# External transition must unwind while the original scene is exiting.
	tree.unload_current_scene()
	await tree.process_frame
	check(not lab.active and not tree.paused and not is_instance_valid(lab.camera), "Scene unload releases pause/camera ownership")
	check(not WorldCameraLook.get_pixel_dither_status().active, "Scene unload disables world effect until next gameplay camera")
	check(lab.available() == OS.is_debug_build(), "Availability equals engine debug-build guard")
	print("CAMERA LAB ", checks - failed, "/", checks)
	tree.quit(0 if failed == 0 else 1)
