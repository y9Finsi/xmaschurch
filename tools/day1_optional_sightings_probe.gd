extends Node
## Check the actual callback and reachability of the optional glimpses. The
## false route simply never turns at the kitchen window / never heads to fence.

var _checks := 0
var _fail := 0
var _player
var _world
var _kitchen


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for sees in [false, true]:
		GameState.reset_game()
		GameState.day = 1
		GameState.phase = GameState.Phase.DAY
		GameState.skip_day_spawn = true
		GameState.has_entered_church = true
		GameState._load_tasks_for_day(1)
		GameState.day1_routine["schedule_read"] = true
		GameState.day1_routine["morning_step"] = "ready"
		_world = (load("res://main.tscn") as PackedScene).instantiate()
		add_child(_world)
		_player = _world.get_node("Игрок")
		_kitchen = get_tree().get_first_node_in_group("day1_morning")._kitchen_beat
		await get_tree().create_timer(.3).timeout
		_kitchen.arm()
		if sees:
			_place(Vector3(12.30,.04,.075), Vector3(12.17, 2.72, 1.81))
		else:
			_place(Vector3(9.96,.04,-.16),Vector3(8.0,1.30,-.16))
		_check(await _until(func() -> bool: return GameState.day1_routine.get("kitchen_lamp_fallen", false), 6.2), "lamp fall never gates progress")
		if sees:
			_place(Vector3(13.38,.04,-.53), Vector3(14.942, 2.01, -.12))
			_check(await _until(func() -> bool: return GameState.day1_routine.get("woman_kitchen_seen", false), 2.3), "real camera aim sees the kitchen figure")
			_check(await _until(func() -> bool: return not _kitchen._window, .72), "direct sight consumed the figure with no second cue")
			_place(Vector3(21.6,-.17,-18.93), Vector3(27.0,.79,-18.9))
			_check(await _until(func() -> bool: return GameState.day1_routine.get("woman_yard_seen", false), 2.3), "yard sightline from inside fence marks the distant woman")
			_check(GameState.day1_routine.get("yard_tracks_seen", false), "player reacts to tracks at fence")
		else:
			_check(not GameState.day1_routine.get("woman_kitchen_seen", false), "walking past window preserves unseen flag")
			_check(not GameState.day1_routine.get("woman_yard_seen", false), "yard figure can be missed entirely")
		_world.queue_free()
		await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree())
	print("DAY1_OPTIONAL_SIGHTINGS_RESULT checks=", _checks, " failures=", _fail)
	get_tree().quit(0 if _fail == 0 else 1)


func _place(at: Vector3, look: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	var delta: Vector3 = look - _player.head.global_position
	_player.rotation.y = atan2(-delta.x, -delta.z)
	_player.head.rotation.x = atan2(delta.y, Vector2(delta.x,delta.z).length())
	_player.reset_physics_interpolation()
	_player.raycast.force_raycast_update()


func _until(callback: Callable, seconds: float) -> bool:
	var timer := get_tree().create_timer(seconds)
	while not callback.call() and timer.time_left > 0:
		await get_tree().physics_frame
	return callback.call()


func _check(value: bool, text: String) -> void:
	_checks += 1
	_fail += int(not value)
	print("DAY1_OPTIONAL_SIGHTINGS ", "PASS " if value else "FAIL ", text)
