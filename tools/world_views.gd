extends Node

# Запуск с -- bath для осмотра сцены выбора через runtime_screenshot.
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var world := preload("res://main.tscn").instantiate()
	GameState.day = 2
	GameState.phase = GameState.Phase.NIGHT
	GameState.skip_day_spawn = true
	add_child(world)
	var player = world.get_node("Игрок")
	player.can_move = false
	var spawn = world.get_node("Точки/Пробуждение")
	player.global_transform = spawn.global_transform
	if args.has("bath"):
		var wash = world.get_node("Двор/Баня/WashInteract")
		player.global_position = wash.global_position + Vector3(-0.2,-1.09,1.92)
		wash.hold_interact()
	elif args.has("porch"):
		player.global_position = Vector3(13.6,-0.2,-14.8)
		player.rotation.y = 0.3
	await get_tree().create_timer(12).timeout
	get_tree().quit()
