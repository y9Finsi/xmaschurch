extends Node3D

const TICK := preload("res://assets/audio/foley_b/clock_tick.ogg")

func _ready() -> void:
	var door := get_node("%Здание/Structure/Doors/MainDoor")
	var threshold := door.get_node("Свет порога") as Node3D
	door.open_changed.connect(func(open: bool): threshold.visible = open)
	threshold.visible = door.is_open
	var clock := AudioStreamPlayer3D.new()
	get_node("%Напольные часы").add_child(clock)
	clock.position = Vector3(0, 1.56, 0)
	clock.stream = TICK
	clock.max_distance = 24 if GameState.day == 0 else 9
	clock.volume_db = -23
	var timer := Timer.new()
	add_child(timer)
	timer.timeout.connect(func():
		if (GameState.day == 0 and GameState.has_entered_church) or (GameState.day > 0 and GameState.phase != GameState.Phase.NIGHT):
			clock.pitch_scale = 0.98 if clock.pitch_scale > 1.0 else 1.02
			clock.play()
	)
	timer.start(1.0)
