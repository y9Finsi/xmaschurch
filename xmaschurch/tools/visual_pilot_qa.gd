extends Node3D
const REF_DREAM := "res://scenes/dreams/dream_1.tscn"
const REF_WORLD := "res://main.tscn"
var out := ""
var actor: Node3D
var cam: Camera3D
var world: Node3D

func _ready() -> void:
	out = OS.get_cmdline_user_args()[0]
	get_tree().create_timer(100.0).timeout.connect(func(): get_tree().quit(5))
	_run.call_deferred()

func _run() -> void:
	if "forest-only" in OS.get_cmdline_user_args():
		await _run_forest()
		print("VISUAL_PILOT_RESULT ok")
		get_tree().quit()
		return
	if "apartment-only" in OS.get_cmdline_user_args():
		await _run_apartment()
		print("VISUAL_PILOT_RESULT ok")
		get_tree().quit()
		return
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.NIGHT
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(1)
	world = (load(REF_WORLD) as PackedScene).instantiate()
	add_child(world)
	actor = world.get_node("Игрок")
	_init_camera(actor)
	var cemetery = world.get_node("Старое кладбище")
	var start: Vector3 = cemetery._point(cemetery.GATE - 3.)
	var bend: Vector3 = cemetery._point(cemetery.GATE + 23.)
	var low: Vector3 = cemetery._point(cemetery.GATE + 57.)
	if "cinematic" in OS.get_cmdline_user_args():
		var altar := world.get_node("Храм/Мебель/Аналой") as Node3D
		await _capture("church-front",Vector3(0.,.10,31.),Vector3(0.,4.,9.))
		await _capture("church-nave-night",Vector3(.7,.01,3.65),altar.global_position)
		await _capture("church-rear-orientation",Vector3(-10.89,-2.18,-66.),Vector3(-13.,1.,-28.))
	await _capture("church-gate",start,cemetery._point(cemetery.GATE+16.))
	await _capture("church-descent",bend,cemetery._point(cemetery.GATE+46.))
	await _capture("church-return",low,Vector3(-7.,1.15,-28.))
	for phase in [GameState.Phase.DAY, GameState.Phase.EVENING]:
		GameState.phase = phase
		GameState.state_changed.emit()
		world.get_node("Окружение/Небо и туман").snap_to_phase()
		await _capture("church-phase-%d" % phase,bend,cemetery._point(cemetery.GATE+46.))
		if "cinematic" in OS.get_cmdline_user_args() and phase == GameState.Phase.EVENING:
			await _capture("church-nave",Vector3(.7,.01,3.65),(world.get_node("Храм/Мебель/Аналой") as Node3D).global_position)
	if "extras" in OS.get_cmdline_user_args():
		var room := world.get_node("Двор/Баня/Interior") as Node3D
		await _capture("sauna",room.to_global(Vector3(-1.35,.07,-.43)),room.to_global(Vector3(.45,0.,-1.56)))
		var tomb := cemetery.get_node("Memorials -1 41/Plot 1/Hand-painted headstone") as Node3D
		var point := tomb.global_position
		await _capture("cemetery-stone",point + Vector3(.45,-.20,2.0), point - Vector3.UP*.69)
	if "church-only" in OS.get_cmdline_user_args():
		print("VISUAL_PILOT_RESULT ok")
		get_tree().quit()
		return
	world.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	await _run_apartment()
	print("VISUAL_PILOT_RESULT ok")
	get_tree().quit()

func _run_apartment() -> void:
	world = (load(REF_DREAM) as PackedScene).instantiate()
	add_child(world)
	world._set_stage(world.Stage.CASH)
	actor = world.get_node("Player")
	_init_camera(actor)
	var apt := world.get_node("Apartment") as Node3D
	await _capture("apartment-window",apt.to_global(Vector3(.40,0.0,.87)),apt.to_global(Vector3(-2.72,.60,-.36)))
	await _capture("apartment-room",apt.to_global(Vector3(2.17,0.0,.45)),apt.to_global(Vector3(-2.1,.45,-.55)))

func _run_forest() -> void:
	world = (load(REF_DREAM) as PackedScene).instantiate()
	add_child(world)
	world._switch_set(false, false, true)
	world._set_stage(world.Stage.CHOP)
	actor = world.get_node("Player")
	_init_camera(actor)
	await _capture("dream-forest", Vector3(1.7,.02,1.7), Vector3(.1,0.,-9.))
	await _capture("dream-forest-close", Vector3(-.92,0.,-9.9),Vector3(0.,.55,-13.5))


func _init_camera(player: Node3D) -> void:
	player.process_mode = Node.PROCESS_MODE_DISABLED
	for layer in player.find_children("*","CanvasLayer",true,false):
		if layer.name == "CanvasLayer":
			layer.hide()
	cam = player.get_node("Camera3D")
	var pcam := cam.get_node_or_null("PhantomCameraHost")
	if pcam:
		pcam.process_mode = Node.PROCESS_MODE_DISABLED
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _capture(tag: String, feet: Vector3, goal: Vector3) -> void:
	cam.global_position = feet + Vector3.UP * 1.57
	cam.look_at(goal + Vector3.UP,Vector3.UP)
	cam.make_current()
	for frame in 12:
		await get_tree().process_frame
	RenderingServer.force_draw(true, 0.0)
	RenderingServer.force_sync()
	var path := out.path_join(tag+".png")
	var error := get_viewport().get_texture().get_image().save_png(path)
	assert(error == OK)
	print("VISUAL_SHOT ", tag, " at=",cam.global_position,
		" draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	if "metrics" in OS.get_cmdline_user_args():
		await _sample(tag)

func _sample(tag: String) -> void:
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var draw: Array[float] = []
	var tris: Array[float] = []
	var gpu: Array[float] = []
	for frame in 38:
		await get_tree().process_frame
		RenderingServer.force_draw(true, 0.0)
		if frame < 8:
			continue
		draw.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		tris.append(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	for samples in [draw,tris,gpu]:
		samples.sort()
	print("VISUAL_MEDIAN ",tag," draws=",draw[15]," primitives=",tris[15]," gpu_ms=",gpu[15])

