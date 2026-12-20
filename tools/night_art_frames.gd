extends "res://tools/final_world_views.gd"

const WORLDS := [
	["facade",Vector3(0.,1.61,24.90),Vector3(0.,4.25,12.1)],
	["nave",Vector3(.1,1.68,5.78),Vector3(0.,2.9,-10.1)],
	["west_inside",Vector3(-2.6,1.62,-2.72),Vector3(-6.05,3.50,-4.45)],
	["west_outside",Vector3(-9.1,2.13,-4.68),Vector3(-5.95,3.40,-4.44)],
	["altar",Vector3(.25,1.83,-6.05),Vector3(0.,1.73,-10.3)],
	["kitchen",Vector3(10.32,1.70,.45),Vector3(13.19,1.1,-.08)],
	["kitchen_sill",Vector3(11.73,1.61,.70),Vector3(14.8,1.38,.03)],
	["bedroom",Vector3(10.63,1.65,-5.67),Vector3(13.62,1.17,-5.23)],
	["bedroom_sill",Vector3(12.,1.67,-6.43),Vector3(12.,1.55,-8.99)],
	["hall",Vector3(7.41,1.64,1.65),Vector3(7.56,1.52,-2.5)],
	["office",Vector3(8.24,1.66,-6.13),Vector3(6.95,1.16,-7.87)],
	["washroom",Vector3(7.62,1.62,-3.24),Vector3(8.65,1.15,-3.99)],
	["bath_in",Vector3(.52,-58.29,-48.18),Vector3(-.65,-58.95,-51.74)],
	["shower",Vector3(2.07,-58.32,-48.55),Vector3(2.64,-58.62,-51.81)],
	["yard_bath",Vector3(8.8,1.56,-15.55),Vector3(13.15,1.0,-20.)],
	["yard_gate",Vector3(0.,1.55,15.),Vector3(1.,2.,23.)],
	["yard_descent",Vector3(-10.5,1.20,-26.),Vector3(-12.4,.8,-34.)],
	["cemetery_entrance",Vector3(-14.,-4.4,-111.),Vector3(-13.2,-5.08,-126.)],
	["cemetery_angels",Vector3(-14.,-4.39,-120.),Vector3(-14.8,-4.96,-127.5)],
	["crypt",Vector3(-14.,-4.43,-138.),Vector3(-17.5,-4.73,-144.)],
]
var capture_dir := ""
var vpr: RID

func _ready() -> void:
	get_tree().create_timer(240).timeout.connect(func(): get_tree().quit(7))
	var args := OS.get_cmdline_user_args()
	if args.size() < 2 or DisplayServer.get_name() == "headless":
		get_tree().quit(2)
		return
	capture_dir = args[0]
	Engine.max_fps = 30
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	vpr = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vpr,true)
	wire = await _connect_mcp()
	if not wire:
		push_error("NIGHT_ART no Runtime MCP")
		get_tree().quit(5)
		return
	print("NIGHT_ART_RENDERER ", RenderingServer.get_current_rendering_method(),"/",RenderingServer.get_current_rendering_driver_name())
	match args[1]:
		"world":
			for phase: String in args.slice(2):
				await _world(phase.to_int())
		"focus":
			await _world(0, false, true)
		"story":
			for day: String in args.slice(2):
				await _world(day.to_int(), true)
		"dream1":
			for slot: String in args.slice(2):
				await _dream1(slot.to_int())
		"dream23":
			for slot: String in args.slice(2):
				await _dream23(slot.to_int())
		"motion":
			await _motion(args[2].to_int())
	wire.close()
	get_tree().quit()

func _setup(path: String, day: int, phase: int, flag: int = -1) -> void:
	if is_instance_valid(world):
		get_tree().current_scene = self
		world.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	GameState.reset_game()
	GameState.day = day
	GameState.phase = phase
	GameState.has_entered_church = day > 0
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(day)
	world = (load(path) as PackedScene).instantiate()
	if flag >= 0 and "debug_start" in world:
		world.debug_start = flag
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	for i in 4:
		await get_tree().process_frame
	cam = Camera3D.new()
	cam.name = &"NightArtCamera3D"
	cam.fov = 68.
	cam.near = .055
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	world.add_child(cam)
	cam.make_current()

func _locale(position: Vector3, target: Vector3) -> void:
	cam.global_position = position
	cam.look_at(target)
	cam.reset_physics_interpolation()
	cam.make_current()

func _shot(label: String) -> void:
	cam.make_current()
	var gpu: Array[float] = []
	for i in 10:
		await RenderingServer.frame_post_draw
		if i >= 3:
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vpr))
	gpu.sort()
	var shot := await _request(wire, "runtime.screenshot", {"image_detail":"mid"})
	var img := Image.new()
	if not shot.has("image_base64") or img.load_png_from_buffer(Marshalls.base64_to_raw(shot.image_base64)) != OK:
		push_error("NIGHT_ART missing screenshot " + label)
		get_tree().quit(6)
		return
	img.save_png(capture_dir.path_join(label + ".png"))
	print("NIGHT_ART_VIEW %s gpu=%.2f draw=%d shadow=%d prim=%d cam=%s" % [
		label,gpu[3],get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME),
		get_viewport().get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),cam.global_position])

func _world(value: int, story := false, focus := false) -> void:
	var day := value if story else 2
	var phase := (1 if value == 0 else 2) if story else value
	await _setup("res://main.tscn",day,phase)
	var p := world.get_node("Игрок")
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.get_node("CanvasLayer").hide()
	var env := world.get_node("Окружение/Небо и туман")
	env.snap_to_phase()
	for view: Array in WORLDS:
		if focus:
			continue
		if story and view[0] not in ["facade","nave","west_inside","yard_gate"]:
			continue
		_locale(view[1],view[2])
		await _shot(("day%d_%s" if story else "w%d_%s") % [day if story else phase,view[0]])
	# Explicit raw recipe crops for the material revision, not part of route QA.
	if not story and phase == 0:
		_locale(Vector3(11.49,1.23,-1.21),Vector3(11.68,.49,-2.18))
		await _shot("kitchen_cabinet")
		_locale(Vector3(11.65,1.32,-.87),Vector3(11.54,.10,-.13))
		await _shot("kitchen_floor")

func _dream1(slot: int) -> void:
	await _setup("res://scenes/dreams/dream_1.tscn",0,2,slot)
	var d = world
	if slot > 0:
		d._check_start()
		await get_tree().create_timer(.35).timeout
	match slot:
		0:
			d._run_id += 1
			cam.global_transform = d.get_node("Apartment/SofaView").global_transform
			cam.rotate_y(.38)
			await _shot("d1_home")
			var kit := d.get_node("Apartment/ServiceRooms/Kitchen") as Node3D
			_locale(kit.to_global(Vector3(-.63,1.6,-5.12)),kit.to_global(Vector3(-2.47,1.49,-3.50)))
			await _shot("d1_kitchen")
		1:
			var residential := d.get_node("Yard/Residential") as Node3D
			var bay := residential.get_node("Garages/OpenTransitionBay") as Node3D
			var start := residential.get_node("GarageCameraStart") as Node3D
			_locale(start.global_position + Vector3(0.,0.,3.0),bay.to_global(Vector3(0,1.47,-1.65)))
			await _shot("d1_yard")
			for pair: Array in [["GarageCameraStart",.22],["GarageCameraMid",.58],["GarageCameraEnd",1.]]:
				d._grade_garage(pair[1],bay.get_node("WhitePortal"),bay.get_node("RevealSpill"),bay.get_node("GaragePracticals/WarmBounce"))
				cam.global_transform = residential.get_node(pair[0]).global_transform
				await _shot("d1_"+pair[0])
		2:
			d._run_id += 1
			cam.global_transform = d.story_camera.global_transform
			await _shot("d1_wake")
			cam.look_at(Vector3(7,3,22))
			await _shot("d1_west")
			cam.look_at(Vector3(17,4,48))
			await _shot("d1_rear")
		3:
			_locale(Vector3(-.7,1.62,-6.9),Vector3(0,1.2,-13.5))
			await _shot("d1_wood")
			_locale(Vector3(-.45,1.62,-11.95),Vector3(0,1.7,-13.5))
			await _shot("d1_axe")
		4:
			var finale := load("res://scenes/dreams/dream_1/finale_room.gd").new() as Node3D
			d._run_id += 1
			d._switch_set(false,false,false)
			d.add_child(finale)
			finale.create(func(): return true,func(): pass)
			cam.environment = finale.environment()
			_locale(Vector3(.21,1.60,3.55),Vector3(0,1.20,0))
			await _shot("d1_chair")
			_locale(finale.SEATED_EYE,finale.FOCUS)
			await finale.reveal()
			await _shot("d1_angel")

func _dream23(day: int) -> void:
	await _setup("res://scenes/dreams/dream_%d.tscn" % day,day,2)
	var orig := get_viewport().get_camera_3d()
	# Select the live player or stage camera rather than fabricating a new look.
	for candidate in world.find_children("*","Camera3D",true,false):
		if candidate == cam:
			continue
		orig = candidate
		if str(candidate.name) == "Camera3D":
			break
	if orig and orig != cam:
		cam.global_transform = orig.global_transform
		cam.environment = orig.environment
	await _shot("d%d_entry" % day)
	if is_instance_valid(orig) and orig != cam:
		cam.rotate_y(.58)
		await _shot("d%d_turn" % day)

func _motion(phase: int) -> void:
	await _setup("res://main.tscn",2,phase)
	world.get_node("Игрок").process_mode = Node.PROCESS_MODE_DISABLED
	world.get_node("Игрок/CanvasLayer").hide()
	world.get_node("Окружение/Небо и туман").snap_to_phase()
	var target := Vector3(14.76,1.04,-.27)
	_locale(Vector3(10.72,1.61,.18),target)
	for i in 14:
		await RenderingServer.frame_post_draw
	for i in 51:
		_locale(Vector3(10.72,1.61,.18).lerp(Vector3(13.2,1.61,.63),i/50.),target)
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.save_png(capture_dir.path_join("move%03d.png" % i))
	print("NIGHT_ART_MOTION complete")
