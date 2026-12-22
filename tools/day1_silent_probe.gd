extends Node
## Actual lectern, seated visitor, authored lines, lights and player camera.
## Set XMAS_QA_CAPTURE=1 for a normal-time capture of one route; append
## "slow" or "no-turn" after -- to select a different capture branch.
const SILENT := "day1_06_silent"
var _fail := 0
var _count := 0

func _ready() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var capture := OS.get_environment("XMAS_QA_CAPTURE") == "1"
	var routes := ["fast", "slow", "no-turn"]
	if capture:
		routes = ["no-turn" if args.has("no-turn") else ("slow" if args.has("slow") else "fast")]
	else:
		Engine.time_scale = 2.0
	for route in routes:
		await _route(route, capture)
	print("DAY1_SILENT_RESULT checks=", _count, " failures=", _fail)
	get_tree().quit(int(_fail > 0))

func _route(route: String, capture: bool) -> void:
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.EVENING
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState.day1_routine.merge({"schedule_read": true, "morning_step": "ready"}, true)
	for id in ["day1_01_oldwoman", "day1_02_man", "day1_03_boy"]:
		GameState.record_confession(id, "heard")
	var world := (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	await get_tree().process_frame
	await get_tree().physics_frame
	var queue = world.get_node("%Аналой")
	var player = world.get_node("Игрок")
	var point: Vector3 = queue.global_position
	player.global_position = Vector3(point.x - 1.25, .04, point.z + .13)
	player.velocity = Vector3.ZERO
	var d: Vector3 = (point + Vector3.UP - player.head.global_position).normalized()
	player.rotation.y = atan2(-d.x, -d.z)
	player.head.rotation.x = asin(d.y)
	player.reset_physics_interpolation()
	var seated: CharacterSprite = queue._seated.get(0)
	_check(seated != null and seated.animation == "none" and seated.pose == "head_down", route + " seated figure is motionless")
	player._call_interact(queue)
	_check(queue._cam.global_position.distance_to(player.head.global_position) < .78, route + " confession camera starts at the priest inside the nave")
	for expected in ["Здравствуйте.", "Вы хотели исповедоваться?", "Вы меня слышите?"]:
		var balloon := await _ready_line(queue, expected)
		_check(is_instance_valid(balloon), route + " reads " + expected)
		if balloon:
			if capture:
				await _hold(.47)
			balloon._advance_from_input()
	var drop := await _until(func(): return is_instance_valid(queue.get_node_or_null("SilentDroppedObject")), 3.2)
	_check(drop and queue.silhouette_sprite.pose == "tilt_3", route + " staged tilt completes before rear cue")
	if route != "no-turn":
		var old_yaw: float = queue._cam_look.x
		var glance_speed := .22 if route == "fast" else .65
		var glance := create_tween().set_trans(Tween.TRANS_SINE)
		glance.tween_method(func(t: float) -> void: queue._cam_look.x = lerpf(old_yaw, old_yaw + PI, t), 0.0, 1.0, glance_speed)
		await glance.finished
		# Keep the fast returning view long enough for the blinded movement
		# to happen; the slower route checks that it wasn't time-triggered.
		await _hold(.32 if route == "fast" else .82)
		_check(queue._scare_accent_count == 0, route + " no accent while looking away")
		var back := create_tween().set_trans(Tween.TRANS_SINE)
		back.tween_method(func(t: float) -> void: queue._cam_look.x = lerpf(old_yaw + PI, old_yaw, t), 0.0, 1.0, glance_speed)
		await back.finished
		_check(queue._scare_accent_count == 0 and queue.silhouette_sprite.visible, route + " close silhouette still visible before the accent")
		_check(queue.silhouette_sprite.pose == "distorted_close" and queue.silhouette_sprite.texture.resource_path.ends_with("distorted_close.png"),
			route + " genuinely different asymmetric crouch asset on return")
	var opening := queue._door._leaves[0] as Dictionary
	var leaf := opening["node"] as Node3D
	var base := float(opening["base_rot_y"])
	var regular := deg_to_rad(queue._door.open_angle_deg)
	var lock_before: bool = queue._door.is_locked
	var hinge := {"rock": false}
	var measure := func() -> void:
		if is_instance_valid(leaf) and absf(angle_difference(base, leaf.rotation.y)) > regular + deg_to_rad(1.1):
			hinge.rock = true
	get_tree().process_frame.connect(measure)
	var end := await _ready_line(queue, "Что за чертовщина…")
	get_tree().process_frame.disconnect(measure)
	_check(hinge.rock and queue._door.is_locked == lock_before, route + " actual hinge rebounds with lock unchanged")
	_check(is_instance_valid(end), route + " same aftermath on every route")
	_check(queue._scare_accent_count == int(route != "no-turn"), route + " only an observed return gets the loud accent")
	if end:
		if capture:
			await _hold(.6)
		end._advance_from_input()
	_check(await _until(func(): return GameState.phase == GameState.Phase.NIGHT, 2.4), route + " resolves to night")
	_check(queue._door.is_open and player.can_move and not queue.get_node("Свеча на аналое").lit, route + " door open and control returned")
	_check(queue.get_node_or_null("SilentPassageSpill") == null, route + " short practical backlight is cleaned up")
	world.queue_free()
	await preload("res://tools/qa_scene_lifecycle.gd").settle(get_tree())

func _ready_line(queue: Node, expected: String) -> ConfessionBalloon:
	var result := await _until(func() -> bool:
		var balloon := queue._balloon as ConfessionBalloon
		return is_instance_valid(balloon) and is_instance_valid(balloon.dialogue_line) and balloon.is_waiting_for_input and balloon.dialogue_line.text == expected
	, 35.0)
	return queue._balloon if result else null

func _until(pred: Callable, seconds: float) -> bool:
	var clock := get_tree().create_timer(seconds, false)
	while clock.time_left > 0.0 and not pred.call():
		await get_tree().process_frame
	return pred.call()

func _hold(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout

func _check(pass_: bool, label: String) -> void:
	_count += 1
	_fail += int(not pass_)
	print("DAY1_SILENT ", "PASS " if pass_ else "FAIL ", label)
