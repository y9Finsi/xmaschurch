extends Node

func _ready() -> void:
	var output := OS.get_cmdline_user_args()[0]
	GameState.day = 2
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	var world := preload("res://main.tscn").instantiate()
	add_child(world)
	var player := world.get_node("Игрок")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.get_node("CanvasLayer").hide()
	var camera := player.get_node("Camera3D") as Camera3D
	camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera.get_node("PhantomCameraHost").process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().process_frame
	camera.make_current()
	for phase in [0,1,2]:
		GameState.phase = phase
		world.get_node("Окружение/Небо и туман").snap_to_phase()
		for view in [
			["square", Vector3(.7,1.48,24.9), Vector3(-1.45,3.52,12.5)],
			["nave", Vector3(.15,1.76,5.78), Vector3(0,3.52,-10.85)],
			["rose", Vector3(.2,1.65,2.9), Vector3(.15,.35,-3.4)],
			["back", Vector3(13.6,1.4,-14.8), Vector3(12,2,-21)],
			["gate", Vector3(0,1.55,15), Vector3(1,2,23)]]:
			camera.global_position = view[1]
			camera.look_at(view[2])
			for i in 5:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(output.path_join(str(phase)+view[0]+".png"))
	print("PHASE_FRAMES completed")
	world.queue_free()
	for i in 3:
		await get_tree().process_frame
	get_tree().quit()
