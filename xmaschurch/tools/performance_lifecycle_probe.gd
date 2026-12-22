extends Node
var failures := 0

func _ready():
	get_tree().create_timer(120.0).timeout.connect(func():get_tree().quit(4))
	GameState.reset_game()
	var world := (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	var player = world.get_node("Игрок")
	var cold = world.get_node("Дни/День 0/Начальная сцена")
	var drone = cold.get_node("ColdStartDrone")
	await get_tree().process_frame
	check(not drone.playing, "no silent drone outside title")
	Input.action_press("interact")
	await get_tree().create_timer(1.25).timeout
	Input.action_release("interact")
	for i in 250:
		await get_tree().process_frame
		if drone.playing and drone.level > .05:
			break
	check(drone.playing and drone.level > .05, "title drone starts and fades in")
	await get_tree().create_timer(4.0).timeout
	check(not drone.playing and not drone.is_processing() and cold._stage == cold.Stage.DONE, "title drone stops after fade")
	var steam = world.get_node("Двор/Баня/SteamInteract")
	var wash = world.get_node("Двор/Баня/WashInteract")
	check(steam._stove == null, "no stove voice or synthesized resource outside")
	player.global_position = steam.global_position + Vector3(0.0, .15, .75)
	player.reset_physics_interpolation()
	for i in 12:
		await get_tree().physics_frame
	check(is_instance_valid(steam._stove) and steam._stove.playing, "near stove generates and plays loop")
	if is_instance_valid(steam._stove):
		wash._set_stove_quiet(true)
		player.process_mode = Node.PROCESS_MODE_DISABLED
		for i in 8:
			await get_tree().physics_frame
		check(steam._stove.playing, "choice lock leaves the quiet stove playing")
		player.process_mode = Node.PROCESS_MODE_INHERIT
		for i in 8:
			await get_tree().physics_frame
		check(is_equal_approx(steam._stove.volume_db, -43.0), "steam sound still ducks during whisper")
		wash._set_stove_quiet(false)
		check(is_equal_approx(steam._stove.volume_db, -16.0), "steam sound returns to its original level")
		var stream = steam._stove.stream
		player.global_position = Vector3(0,.08,0)
		player.reset_physics_interpolation()
		for i in 12:
			await get_tree().physics_frame
		check(not steam._stove.playing, "stove stops on leaving the bath")
		player.global_position = steam.global_position + Vector3(0,.15,.75)
		player.reset_physics_interpolation()
		for i in 12:
			await get_tree().physics_frame
		check(is_same(stream, steam._stove.stream) and steam._stove.playing, "stove reuses the same audio on return")
	world.queue_free()
	for i in 8:
		await get_tree().process_frame
	print("PERF_LIFECYCLE_RESULT fails=", failures)
	get_tree().quit(mini(failures, 1))

func check(ok: bool, message: String) -> void:
	print("PERF_LIFECYCLE ",("PASS " if ok else "FAIL "),message)
	failures += int(not ok)
