extends Node
## Check the actual callback and reachability of the optional glimpses. The
## false route simply never turns at the kitchen window / never heads to fence.

var _checks := 0
var _fail := 0
var _player
var _world
var _kitchen
var _yard


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for sees in ([true] if OS.get_environment("XMAS_QA_CAPTURE") == "1" else [false, true]):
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
		_yard = get_tree().get_first_node_in_group("day1_yard")
		_kitchen.arm()
		if sees:
			_place(Vector3(12.30,.04,.075), Vector3(12.17, 2.72, 1.81))
		else:
			_place(Vector3(9.96,.04,-.16),Vector3(8.0,1.30,-.16))
		_check(await _until(func() -> bool: return GameState.day1_routine.get("kitchen_lamp_fallen", false), 7.1), "lamp fall never gates progress")
		if sees:
			var window_at := Vector3(22.42, 1.00, -.78)
			if OS.get_environment("XMAS_QA_CAPTURE") != "1":
				_place(Vector3(14.08,.04,1.74), window_at)
				await get_tree().create_timer(.66).timeout
				_check(not GameState.day1_routine.get("woman_kitchen_seen", false), "looking through the kitchen wall does not count")
			_place(Vector3(13.38,.04,-.53), window_at)
			_check(await _until(func() -> bool: return GameState.day1_routine.get("woman_kitchen_seen", false), 2.3), "camera through actual kitchen glazing sees the fence figure")
			_check(_kitchen._actor.global_position.x > 21.5 and _kitchen._actor.global_position.x < 24.0 and is_equal_approx(_kitchen._actor.pixel_size * _kitchen._actor.texture.get_height(),1.68), "full-figure art at human scale by the real fence")
			_check(await _until(func() -> bool: return not _kitchen._window, 2.2), "woman walks into pier occlusion")
			_check(_kitchen._actor.global_position.distance_to(Vector3(23.31,-.2,.889)) < .08, "retreat goes behind the actual fence pier")
			var camera := get_viewport().get_camera_3d()
			var finish: Vector3 = _kitchen._actor.global_position + Vector3.UP * 1.20
			var q := PhysicsRayQueryParameters3D.create(camera.global_position, finish, 1, [_player.get_rid(), _kitchen._panes_collider.get_rid()])
			var hit := camera.get_world_3d().direct_space_state.intersect_ray(q)
			_check(hit.get("collider") == _kitchen.get_node("KitchenFenceStoneReturn"), "physical return conceals the figure before it is hidden")
			_check(_player.can_move and _player._look_enabled, "optional beat never takes camera or movement")
			if OS.get_environment("XMAS_QA_CAPTURE") == "1":
				await get_tree().create_timer(.36).timeout
			_place(Vector3(21.6,-.17,-20.10), Vector3(27.0,1.16,-18.9))
			_check(await _until(func() -> bool: return GameState.day1_routine.get("woman_yard_seen", false), 2.3), "yard sightline through railing marks the distant woman")
			_place(Vector3(21.6,-.17,-18.93), Vector3(27.0,1.16,-18.9))
			_check(await _until(func() -> bool: return GameState.day1_routine.get("yard_tracks_seen", false), 2.3), "player reacts to tracks at fence")
			var forest_at := Vector3(26.87, 1.06, -23.27)
			_place(Vector3(18.49,-.14,-21.61), forest_at)
			_yard._forest_answer(true)
			_check(await _until(func() -> bool: return GameState.day1_routine.get("woman_forest_seen", false),2.4), "looking at the visible woodland figure sets genuine forest sighting")
			if OS.get_environment("XMAS_QA_CAPTURE") == "1":
				await get_tree().create_timer(2.3).timeout
		else:
			_check(not GameState.day1_routine.get("woman_kitchen_seen", false), "walking past window preserves unseen flag")
			_check(not GameState.day1_routine.get("woman_yard_seen", false), "yard figure can be missed entirely")
			_place(Vector3(18.49,-.14,-21.61), Vector3(13.5,1.2,-15.0))
			_yard._forest_answer(true)
			_check(await _until(func() -> bool: return _yard._forest_woman.visible, 1.5), "forest cue still plays on a missed route")
			await get_tree().create_timer(.60).timeout
			_check(not GameState.day1_routine.get("woman_forest_seen", false), "rustle alone does not set forest sighting")
			_place(Vector3(11.88,.04,-1.45), Vector3(26.87,1.06,-23.27))
			await get_tree().create_timer(.70).timeout
			_check(not GameState.day1_routine.get("woman_forest_seen", false), "aim through the rectory walls does not set forest sighting")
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
