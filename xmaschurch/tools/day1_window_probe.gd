extends Node
## Real player ray/E over the watched, missed and restored bedroom routes.
var _checks := 0
var _fails := 0
var _world: Node
var _player
var _beats
var _door
var _bed
const PANE := Vector3(12.0, 1.71, -9.0)
const RESTORED := {"night_door_checked": true, "night_window_seen": true}


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var capture := OS.get_environment("XMAS_QA_CAPTURE") == "1"
	await _watched(capture)
	if not capture:
		await _missed(false)
		await _missed(true)
		await _turned_mid_scare()
		for pose in [
			["straight",Vector3(12.0,.07,-7.55),Vector2(0.0, .02)],
			["left",Vector3(10.55,.07,-7.32),Vector2(-.65, -.21)],
			["right",Vector3(13.42,.07,-7.29),Vector2(.70, .26)],
			["near pane",Vector3(12.02,.07,-8.64),Vector2(.06, .04)],
			["oblique",Vector3(13.44,.07,-8.3),Vector2(.63, -.11)],
		]:
			await _restored(pose)
		await _already_closed()
	print("DAY1_WINDOW_RESULT checks=", _checks, " failures=", _fails)
	get_tree().quit(int(_fails > 0))


func _begin() -> void:
	await _spawn({})
	_check(not _bed.can_sleep(), "sleep blocked before checking door/window")
	_place(Vector3(12.0,.07,-6.1), PANE)
	await _wait(.24)
	_check(not _beats._heard_knock and not GameState.day1_routine.get("night_window_seen", false), "no window event before checking entrance")
	_place(_door.global_position + Vector3(0, .015, -1.02), _door.global_position + Vector3.UP * 1.35)
	_door.interact()
	_check(await _until(func(): return GameState.day1_routine.get("night_door_checked", false), 2.0), "E checks the entrance")


func _watched(capture: bool) -> void:
	await _begin()
	_place(Vector3(12.0,.07,-6.35), _beats._porch_position + Vector3.UP * .28)
	_check(await _until(func(): return GameState.day1_routine.get("woman_bedroom_distant_seen", false), 3.2), "porch silhouette actually seen through the aperture")
	_check(not is_instance_valid(_beats._close_face), "no close figure before approach")
	var porch: Node3D = _beats._night_demoness
	var rig_id: int = porch.actor.get_instance_id()
	_check(porch.actor.rig_def.id == "demon_girl_angry" and porch.actor.visible and not _beats.figure.visible,
		"porch uses the dark canonical pose, not the old ghost card")
	if capture:
		await _wait(.50)
	_place(Vector3(12.0,.07,-7.55), PANE)
	_check(await _until(func(): return not porch.actor.visible, 1.4), "porch silhouette disappears upon approach")
	_check(not is_instance_valid(_beats._close_face), "glass remains empty on the beat before the snap")
	_check(await _until(func(): return is_instance_valid(_beats._close_face), 1.0), "near figure snaps in after the short gap")
	var portrait: Node3D = _beats._close_face
	_check(_beats._scare_played and portrait.actor.get_instance_id() == rig_id, "sting starts with the same rig's close reveal")
	_check(await _until(func(): return GameState.day1_routine.get("woman_bedroom_seen", false), 1.0), "eye contact records a real night sighting")
	_check(_player.can_move and _player._look_enabled, "look and movement remain unlocked")
	_check(portrait.global_position.is_equal_approx(PANE) and portrait.actor.position.z <= -.18,
		"human-size close pose stays physically outside the pane")
	var eyes: Resource = portrait.actor.rig_def.get_layer("eyes")
	_check(portrait.actor.rig_def.id == "demon_girl_grin" and eyes.texture_path.ends_with("/grin/eyes.png"),
		"close scare uses the canonical grin and its original eyes")
	_check(not portrait.has_node("HandsAtOutsideGlass") and is_equal_approx(portrait.actor.world_height,1.78),
		"the original grin silhouette does not reintroduce a glass hand overlay")
	_check(await _until(func(): return portrait._deposit >= .30, 1.0), "exhaled condensation blooms on the glass")
	var deposit: Vector3 = portrait.get_node("BreathOnNorthGlass").global_position
	_check(absf(deposit.z-PANE.z) < .02, "deposit is at the exterior glass surface")
	_check(await _until(func(): return GameState.day1_routine.get("night_window_seen", false), 1.6), "watched beat resolves once")
	var residue: Node3D = _beats._window_condensate
	_check(is_instance_valid(residue) and not residue.actor.visible
		and residue.get_node("BreathOnNorthGlass").global_position.is_equal_approx(deposit)
		and residue.get_node("BreathOnNorthGlass").material_override.get_shader_parameter("density") > .26,
		"breath stain does not follow the actor and lingers after departure")
	if capture:
		await _wait(1.23)
	_door.set_open_immediate(true)
	_check(GameState.day1_routine.get("night_door_checked", false), "opening checked door preserves objective")
	_door.set_open_immediate(false)
	await _close("watched",Vector3(12.0,.07,-7.55),Vector2.ZERO)
	var residue_id := residue.get_instance_id() if is_instance_valid(residue) else 0
	_check(await _until(func(): return not is_instance_id_valid(residue_id), 4.1), "residue fades and frees independently of curtain closure")
	await _clear()


func _missed(saw_porch: bool) -> void:
	var route := "turned after porch" if saw_porch else "no sighting"
	await _begin()
	if saw_porch:
		_place(Vector3(12.0,.07,-6.35), _beats._porch_position + Vector3.UP * .28)
		_check(await _until(func(): return GameState.day1_routine.get("woman_bedroom_distant_seen", false), 3.2), "distant-only route sees actual porch figure")
	else:
		_place(Vector3(12.0,.07,-7.7), Vector3(12.0,1.52,-4.8))
		await _wait(.4)
		_check(_beats._heard_knock and _beats.curtain_prompt().is_empty(), "early knock leaves missed route optional")
		_place(Vector3(12.0,.07,-2.75),Vector3(12.0,1.52,-3.8))
		_check(await _until(func(): return not _beats._heard_knock, 1.0), "leaving the bedroom re-arms an unfinished approach")
	_place(Vector3(12.1,.07,-7.7), Vector3(12.1,1.52,-5.8))
	_check(await _until(func(): return _beats.curtain_prompt() == "[E] Проверить окно", 4.1), route + " can deliberately check without viewing")
	_place(Vector3(12.1,.07,-7.7), _beats._curtain_action.global_position)
	_check(_fresh_curtain_ray(), route + " check uses the actual curtain ray")
	await _tap_e()
	_check(GameState.day1_routine.get("night_window_seen", false), route + " E resolves window task")
	_check(GameState.day1_routine.get("woman_bedroom_distant_seen", false) == saw_porch
		and not GameState.day1_routine.get("woman_bedroom_seen", false)
		and not is_instance_valid(_beats._close_face) and not is_instance_valid(_beats._window_condensate),
		route + " resolves without inventing a close sighting or breath condensation")
	await _close(route,Vector3(12.0,.07,-7.55),Vector2.ZERO)
	await _clear()


func _turned_mid_scare() -> void:
	await _spawn({"night_door_checked": true})
	_place(Vector3(12.0,.07,-6.35), _beats._porch_position + Vector3.UP * .28)
	_check(await _until(func(): return GameState.day1_routine.get("woman_bedroom_distant_seen", false), 3.2), "turn-away route sees porch figure")
	_place(Vector3(12.0,.07,-7.55),PANE)
	_check(await _until(func(): return is_instance_valid(_beats._close_face), 2.0), "turn-away route reaches close beat")
	_place(Vector3(12.0,.07,-7.55),Vector3(12.0,1.65,-4.0))
	_check(await _until(func(): return GameState.day1_routine.get("night_window_seen", false), 3.6), "looking away does not leave an unfinished event")
	_check(not GameState.day1_routine.get("woman_bedroom_seen", false) and _beats._scare_played,
		"turning away after the initial scare records no eye contact")
	await _close("turned mid-scare",Vector3(12.0,.07,-7.55),Vector2.ZERO)
	await _clear()


func _restored(pose: Array) -> void:
	await _spawn(RESTORED)
	var label := "restored " + str(pose[0])
	_check(_beats.curtain_prompt() == "[E] Задёрнуть шторы" and not _beats._heard_knock, label + " offers curtain E without story replay")
	await _close(label, pose[1], pose[2])
	_check(not _beats._heard_knock and not GameState.day1_routine.get("woman_bedroom_distant_seen", false)
		and not GameState.day1_routine.get("woman_bedroom_seen", false), label + " never invents a night sighting")
	await _clear()


func _already_closed() -> void:
	var state := RESTORED.duplicate()
	state["night_curtains_closed"] = true
	await _spawn(state)
	_place(Vector3(12.0,.07,-7.55), PANE)
	_check(_beats.curtain_prompt().is_empty() and _beats._curtains.visible and _bed.can_sleep(), "closed curtains restore visually and need no second E")
	await _tap_e()
	_check(not _beats._heard_knock and not is_instance_valid(_beats._close_face) and _bed.can_sleep(), "closed curtains restore cannot replay a sighting")
	await _clear()


func _close(label: String, feet: Vector3, offset: Vector2) -> void:
	var target: Vector3 = _beats._curtain_action.global_position + Vector3(offset.x,offset.y,0)
	_place(feet, target)
	_check(_fresh_curtain_ray(), label + " first fresh live RayCast sees curtain")
	await _tap_e()
	_check(_beats._closing or _bed.can_sleep(), label + " first E starts closure without a retry")
	_check(await _until(func(): return _bed.can_sleep(), 2.2), label + " closure enables sleep")
	_check(_beats.curtain_prompt().is_empty(), label + " consumed prompt stays off")


func _spawn(saved: Dictionary) -> void:
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.NIGHT
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState.day1_routine.merge(saved, true)
	_world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(_world)
	_player = _world.get_node("Игрок")
	_beats = _world.get_node("События двора")
	_bed = _world.get_node("Жилое крыло/Спальня/Кровать")
	_door = _world.get_node("%Здание/Structure/Doors/MainDoor")
	# The physics server registers the newly instantiated world once.
	await get_tree().physics_frame


func _clear() -> void:
	_world.queue_free()
	await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree())


func _place(feet: Vector3, target: Vector3) -> void:
	_player.global_position = feet
	_player.velocity = Vector3.ZERO
	_player.force_update_transform()
	_player.head.force_update_transform()
	var d: Vector3 = target - _player.head.global_position
	_player.rotation.y = atan2(-d.x, -d.z)
	_player.head.rotation.x = atan2(d.y, Vector2(d.x,d.z).length())
	_player.reset_physics_interpolation()
	_player.force_update_transform()
	_player.head.force_update_transform()
	_player.raycast.force_update_transform()
	_player.raycast.force_raycast_update()
	_player.get_node("Head/PlayerPhantomCamera").teleport_position()



func _fresh_curtain_ray() -> bool:
	var ray: RayCast3D = _player.raycast
	if ray.get_collider() == _beats._curtain_action:
		return true
	var origin := ray.global_position
	var target := ray.to_global(ray.target_position)
	var query := PhysicsRayQueryParameters3D.create(origin,target,ray.collision_mask,[_player.get_rid()])
	var hit := ray.get_world_3d().direct_space_state.intersect_ray(query)
	print("RAY_DIAG origin=",origin," target=",target," cached=",ray.get_collider()," fresh=",hit," expected=",_beats._curtain_action.global_position)
	return false


func _tap_e() -> void:
	# Inject separate input edges from idle, as Godot receives OS events.
	# Do not enter both edges from a physics callback or one can be lost.
	await get_tree().process_frame
	Input.action_press("interact")
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().process_frame
	Input.action_release("interact")
	await get_tree().physics_frame
	await get_tree().physics_frame


func _until(pred: Callable, seconds: float) -> bool:
	var timer := get_tree().create_timer(seconds, false, true)
	while timer.time_left > 0.0 and not pred.call():
		await get_tree().physics_frame
	return pred.call()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false, true).timeout


func _check(value: bool, lesson: String) -> void:
	_checks += 1
	_fails += int(not value)
	print("DAY1_WINDOW ", "PASS " if value else "FAIL ", lesson)
