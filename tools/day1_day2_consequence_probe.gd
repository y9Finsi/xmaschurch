extends Node
## Both Day 1 outcomes in a real main.tscn instance. No direct breakfast
## completions or candle signals; use the real props and player E handler.

var _world: Node3D
var _player
var _checks := 0
var _fails := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	for gave in [false, true]:
		GameState.reset_game()
		GameState.day = 2
		GameState.phase = GameState.Phase.DAY
		GameState.has_entered_church = true
		GameState.skip_day_spawn = true
		GameState._load_tasks_for_day(2)
		GameState.day1_routine["day1_widow_candle"] = 1 if gave else 2
		GameState.day1_routine["fedor_gave_wood"] = gave
		GameState.start_day2_story()
		_world = (load("res://main.tscn") as PackedScene).instantiate()
		add_child(_world)
		_player = _world.get_node("Игрок")
		await _frames(6)
		var story := get_tree().get_first_node_in_group("day2_cemetery_story")
		var result := story.get_node_or_null("MorningConsequences")
		if not _check(result != null, "Day 2 morning consequences attached"):
			break
		var buns := result.get_node("FedorPasties") as StaticBody3D
		var paper := result.get_node("FedorNote") as StaticBody3D
		var stack := result.get_node("MorningWoodpile")
		var lit_slots: Array[int] = []
		for candle in get_tree().get_nodes_in_group("altar_candles"):
			if candle.lit:
				lit_slots.append(candle.slot_index)
		_check(lit_slots == [1 if gave else 2], "only the stable saved candle is lit; unrelated to Fedor")
		_check(buns.visible == gave and paper.visible == gave, "note and pasties follow Fedor's final counsel")
		_check(not (stack.get_node("Billet8") as Node3D).visible == gave, "wood is visibly missing only if given")
		_check(buns.collision_layer == 0 and buns.get_prompt().is_empty(), "pasties cannot skip widow")
		GameState.set_day2_stage(GameState.Day2Stage.RING)
		await _frames(3)
		_check(buns.collision_layer == 0 and buns.get_prompt().is_empty(), "pasties cannot skip ring")
		GameState.set_day2_stage(GameState.Day2Stage.BREAKFAST)
		await _frames(3)
		if gave:
			_place(Vector3(19.42,-.17,-22.51), paper.global_position + Vector3.UP * .12)
			await _frames(4)
			_check(_player.raycast.get_collider() == paper, "note on remaining wood is reachable")
			await _tap(&"interact")
			_check(result._note.is_open, "woodpile note opens from actual E input")
			await get_tree().create_timer(.34).timeout
			await _tap(&"interact")
			await get_tree().create_timer(.24).timeout
			_check(GameState.day1_routine.get("fedor_note_read", false) and not result._note.is_open, "woodpile note closes and records reading")
			_place(Vector3(11.35,.035,1.07), buns.global_position + Vector3.UP * .086)
			await _frames(5)
			_check(_player.raycast.get_collider() == buns, "pasties target reaches real player ray")
			await _tap(&"interact")
			await get_tree().create_timer(1.5).timeout
			_check(GameState.current_tasks["cook"] and GameState.day2_stage == GameState.Day2Stage.DUTIES, "pasties close the same breakfast quest as cooking")
			_check(not result._pastries.visible and _player.can_move, "breakfast is consumed and control returns")
		else:
			var toaster := _world.get_node("Жилое крыло/Кухня/Стол с тостером/Toaster")
			_check(buns.get_prompt().is_empty() and not toaster.get_prompt().is_empty(), "ordinary cooking remains available")
		_world.queue_free()
		await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree())
	GameState.reset_game()
	_check(not GameState.day1_routine.has("day1_widow_candle") and not GameState.day1_routine.has("fedor_gave_wood"), "new game clears Day 1 consequence state")
	print("DAY1_DAY2_CONSEQUENCE_RESULT checks=", _checks, " failures=", _fails)
	get_tree().quit(0 if _fails == 0 else 1)


func _place(at: Vector3, look: Vector3) -> void:
	_player.global_position = at
	_player.velocity = Vector3.ZERO
	var delta: Vector3 = look - _player.head.global_position
	_player.rotation.y = atan2(-delta.x, -delta.z)
	_player.head.rotation.x = atan2(delta.y, Vector2(delta.x,delta.z).length())
	_player.reset_physics_interpolation()
	_player.raycast.force_raycast_update()


func _tap(action: StringName) -> void:
	for pressed in [true, false]:
		var event := InputMap.action_get_events(action)[0].duplicate() as InputEvent
		event.pressed = pressed
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		await _frames(4)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(ok: bool, label: String) -> bool:
	_checks += 1
	_fails += int(not ok)
	print("DAY1_DAY2_CONSEQUENCE ", "PASS " if ok else "FAIL ", label)
	return ok
