extends Node
## Real E / manual captions / topic GUI / mouse turn / Escape on Dream 1.
## Keep the driver outside current_scene so it can await the real morning.
const C := preload("res://data/dialogues/dream_2_phone_lines.gd")
const Flow := preload("res://scenes/dreams/dream_1_flow.gd")
const S := Flow.Stage

var test_portals := false
var test_pause := true
var test_reentry := false
var test_intro_hold := false
var capture := false
var seat_angle := "front"
var story_case := "none"


func _mark(label: String) -> void:
	if capture:
		print("QA_MARK ",Engine.get_process_frames()," ",label)


func play(dream: Node, branch: String, all_topics := false) -> bool:
	var actor: Node = dream.get_node("Player")
	var before := Vector2i(GameState.temptation,GameState.faith)
	var answered := branch.begins_with("answer")
	var prior_result: Variant = GameState.day1_routine.get(Flow.RESULT_KEY)
	if not branch in ["answer-turn","answer-late-turn","answer-ignore-look","ignore","ignore-no-look"]:
		return _failed("unknown path " + branch)
	if not await _until(func(): return not SceneHandoff.busy, 4.):
		return _failed("dream ingress held")
	if actor._hint_full_text != C.INTRO and not await _until(func(): return actor._hint_full_text == C.INTRO,1.):
		return _failed("the room intro never appears")
	if dream._angel.visible or not dream.phone.rested or not dream._phone_audio.playing 			or dream._phone_audio.stream.get_length() < 2.39:
		return _failed("initial set is not two empty chairs and a ringing on-hook phone")
	if GameState.day1_routine.has(Flow.STARTED_KEY):
		return _failed("bedroom ring sync escaped dream entry")
	_mark("room_intro")
	if test_portals and not await _loop_curtain(dream):
		return _failed("walk-through curtain did not emerge on opposite side")
	# Approach through normal walking from opposite directions on different
	# routes. A fixture setup near the receiver reproduces fastest E on entry.
	var north := branch in ["answer-turn","ignore"]
	if north and not test_portals:
		actor.global_position = Vector3(.0,.018,-.84)
		actor.reset_physics_interpolation()
		await get_tree().physics_frame
	elif not await _walk_to(actor,Vector3(0,.02,1.57)):
		return _failed("walking to first phone")
	var first_foot: Vector3 = actor.global_position
	if not await _fixture(dream,dream.phone_target):
		return _failed("first phone could not be picked up through raycast")
	_mark("first_receiver_accepted")
	var first_yaw: float = actor.rotation.y
	if not await _until(func(): return not dream.phone.rested and dream.phone.receiver.get_parent() == actor.head,2.):
		return _failed("first phone receiver did not leave its cradle")
	if actor.global_position.distance_to(first_foot) > .08 or absf(angle_difference(actor.rotation.y,first_yaw)) > .02:
		return _failed("pickup moved or turned the capsule")
	if not actor.hint_label.visible or actor._hint_full_text != C.INTRO:
		return _failed("intro clipped while receiving")
	_mark("first_receiver_at_ear")
	if not await _until(func(): return dream._intro_readable >= Flow.INTRO_READ_TIME, 5.):
		return _failed("the console showed intro without a legible hold")
	_mark("intro_readable")
	for row in C.FAMILY:
		if not await _read(actor,row[1],row[0]):
			return false
		if dream._angel.visible:
			return _failed("Angel revealed before disconnect")
	for row in C.DISCONNECTED:
		if not await _read(actor,row[1],row[0]):
			return false
	if not await _read(actor,C.BEHIND[1],C.BEHIND[0]):
		return false
	if not dream._angel.visible:
		return _failed("Angel missing from chair")
	_mark("angel_voice")
	var reveal_yaw: float = actor.rotation.y
	if not await _until(func(): return dream.phone.rested,1.5):
		return _failed("first receiver did not return")
	if absf(angle_difference(actor.rotation.y,reveal_yaw)) > .02:
		return _failed("Angelessa reveal forced player yaw")
	if branch != "answer-ignore-look":
		await _turn_to(actor,dream._angel_voice.global_position)
		_mark("angel_look")
	for row in C.ARRIVAL:
		if not await _read(actor,row[1],row[0]):
			return false
	if branch == "answer-ignore-look" and absf(angle_difference(actor.rotation.y,reveal_yaw)) > .02:
		return _failed("Angelessa timeout forced player yaw")
	if not await _until(func(): return dream.stage == S.CHAIR,3.):
		return _failed("control did not return for seating")
	if not actor.can_move or not dream.phone.rested:
		return _failed("free control or handset return missing after first call")
	if north and not test_portals:
		if not await _walk_to(actor,Vector3(.98,.02,-.84)) or not await _walk_to(actor,Vector3(.98,.02,.22)):
			return _failed("north approach blocked on way to seating")
	else:
		if not await _walk_to(actor,Vector3(.98,.02,1.35)) or not await _walk_to(actor,Vector3(.98,.02,.22)):
			return _failed("south approach blocked on way to seating")
	var chair := dream.chair_target as StaticBody3D
	var local_approach := Vector3(0.,.018,1.02)
	if seat_angle == "left":
		local_approach = Vector3(-.86,.018,.63)
		if not await _walk_to(actor,Vector3(.98,.02,-.84)):
			return _failed("left approach route to chair")
	elif seat_angle == "right":
		local_approach = Vector3(.86,.018,.63)
	if not await _walk_to(actor,chair.to_global(local_approach)):
		return _failed("could not reach real chair approach " + seat_angle)
	var seat_foot: Vector3 = actor.global_position
	var seat_start_cam: Camera3D = get_viewport().get_camera_3d()
	if seat_start_cam == null:
		return _failed("missing active camera before seat")
	if not await _fixture(dream,chair):
		return _failed("seat could not be occupied through raycast: " + seat_angle)
	_mark("seat_start_"+seat_angle)
	if dream.stage != S.SEATING or not dream._question_buttons.is_empty():
		return _failed("chair skipped physical transition")
	if test_pause and not capture:
		await _tap(&"pause")
		if not get_tree().paused:
			return _failed("seat did not accept Escape while physically settling")
		var paused_at: Vector3 = actor.global_position
		await _wait(.22)
		if dream.stage != S.SEATING or actor.global_position.distance_to(paused_at) > .001:
			return _failed("seat path moved while paused")
		await _tap(&"pause")
	var previous_foot: Vector3 = actor.global_position
	var deadline := Engine.get_physics_frames()+180
	while dream.stage == S.SEATING and Engine.get_physics_frames() < deadline:
		await get_tree().physics_frame
		var here: Vector3 = actor.global_position
		if here.distance_to(previous_foot) > .13 or get_viewport().get_camera_3d() != seat_start_cam:
			return _failed("seat snapped the capsule or replaced the camera")
		previous_foot = here
	if dream.stage != S.QUESTION_MENU:
		return _failed("seating did not open topic menu: " + seat_angle)
	var local_seated: Vector3 = chair.to_local(actor.global_position)
	var local_anchor: Vector3 = dream._seat_center.position
	if Vector2(local_seated.x,local_seated.z).distance_to(Vector2(local_anchor.x,local_anchor.z)) > .022 \
			or actor.global_position.distance_to(seat_foot) < .35:
		return _failed("capsule did not occupy authored center")
	if absf(actor.head.position.y-Flow.SEAT_EYE) > .022 or dream._question_buttons.size() != 5 or not dream._seat_exception:
		return _failed("posture not seated or topic menu unavailable")
	if test_pause and not capture:
		var previous_focus := get_viewport().gui_get_focus_owner()
		await _tap(&"pause")
		if not get_tree().paused:
			return _failed("seated menu did not pause")
		await _tap(&"pause")
		if get_tree().paused or get_viewport().gui_get_focus_owner() != previous_focus:
			return _failed("seated menu did not regain keyboard focus after Escape")
	_mark("seat_center_"+seat_angle)
	print("DREAM2_SEAT PASS angle=",seat_angle," local=",local_seated," start=",chair.to_local(seat_foot)," movement=",actor.global_position.distance_to(seat_foot))
	var topics: Array[String] = []
	if all_topics:
		topics = ["people","body","why","search"]
	elif branch == "answer-ignore-look":
		topics = ["search"]
	for key in topics:
		if not await _pick(dream,key):
			return false
		for row in C.TOPICS[key][1]:
			if not await _read(actor,row[1],row[0]):
				return false
		if not await _until(func(): return dream.stage == S.QUESTION_MENU,2.0):
			return _failed("reply did not return to questions: " + key)
		if dream._question_buttons.has(key) or not dream.asked_topics.has(key):
			return _failed("question can be repeated: " + key)
	if dream.asked_topics.size() != topics.size() or not await _pick(dream,"continue"):
		return _failed("early continue unavailable")
	var before_warning := _warning_expected()
	if str(dream._question_buttons["continue"].text) != str(before_warning[0]):
		return _failed("wrong menu label for story case " + story_case)
	for row: Array in before_warning[1]:
		if not await _read(actor,row[1],row[0]):
			return false
	_mark("warning_"+story_case)
	print("DREAM2_SIGHTING PASS ",story_case," path=",before_warning[1])
	for i in range(C.DONT_ANSWER.size()):
		var row: Array = C.DONT_ANSWER[i]
		if i < C.DONT_ANSWER.size()-1:
			if not await _read(actor,row[1],row[0]):
				return false
		elif not await _read(actor,row[1],row[0],true):
			return false
	if not await _until(func(): return dream.stage == S.SECOND_RING,3.):
		source_release()
		return _failed("no free second-ring decision")
	if dream._choice_panel.visible or not actor.can_move or not dream.phone.rested or dream._seat_exception \
			or absf(actor.head.position.y-Flow.STANDING_EYE) > .018:
		source_release()
		return _failed("second-ring decision is not free gameplay")
	await _wait(.40)
	if dream.stage != S.SECOND_RING or not dream.phone.rested:
		source_release()
		return _failed("the held E that closed the warning accepted the call")
	source_release()
	await get_tree().physics_frame
	_mark("second_ring_control")
	if test_pause and not capture and not await _verify_pause(dream):
		return false
	if answered:
		var second_foot: Vector3 = actor.global_position
		if not await _fixture(dream,dream.phone_target):
			return _failed("second phone could not be picked up through raycast")
		_mark("second_receiver_accepted")
		var second_yaw: float = actor.rotation.y
		if not await _until(func(): return not dream.phone.rested and dream.phone.receiver.get_parent() == actor.head,2.0):
			return _failed("second phone receiver did not leave its cradle")
		if actor.global_position.distance_to(second_foot) > .08 or absf(angle_difference(actor.rotation.y,second_yaw)) > .02:
			return _failed("second pickup moved or turned the capsule")
		for i in 2:
			var row: Array = C.STRANGER[i]
			if not await _read(actor,row[1],row[0]):
				return false
		var turn: Array = C.STRANGER[2]
		if not await _until(func(): return dream.stage == S.TURN and actor._hint_manual and actor._hint_full_text == turn[1],2.):
			return _failed("turn detector was not armed with the caption")
		_mark("turn_caption")
		if branch == "answer-turn":
			if not actor._hint_reveal.is_active():
				return _failed("the early route did not run while the line was printing")
			await _turn_to(actor,dream._slit_face.global_position,true)
			if not await _until(func(): return dream.face_seen and dream._slit_face.visible,1.):
				return _failed("the first intentional turn was discarded while printing")
			if not actor._hint_manual or dream._turn_caption_closed or not actor._hint_reveal.is_active():
				return _failed("early face did not overlap actual printing, or closed the line")
			_mark("face_visible_while_printing")
			if not await _verify_slit(dream):
				return false
			if not actor._hint_manual or dream._turn_caption_closed:
				return _failed("seam blackout dismissed the still-open caption")
		elif branch == "answer-ignore-look":
			await _wait(Flow.LOOK_WINDOW + .22 if not capture else 1.0)
			if dream.stage != S.TURN or dream._turn_elapsed > .03 or dream.face_seen:
				return _failed("leaving the caption open spent the separate look window")
		if not await _read(actor,turn[1],turn[0]):
			return false
		if branch == "answer-late-turn":
			await _wait(.66)
			if dream.face_seen or dream.stage != S.TURN:
				return _failed("the face did not wait for a late intentional turn")
			await _turn_to(actor,dream._slit_face.global_position)
			if not await _until(func(): return dream.face_seen and dream._slit_face.visible,1.):
				return _failed("looking back after reading did not reveal the face")
			_mark("face_visible_after_caption")
			if not await _verify_slit(dream):
				return false
		elif branch == "answer-ignore-look":
			await _wait(2.3)
			if dream.face_seen or dream._slit_face.visible or dream._seam_black.visible or dream.stage != S.TURN:
				return _failed("face shown to a player who did not turn")
		if not await _until(func(): return dream.stage == S.DEPARTURE,5.0):
			return _failed("answer branch did not depart")
		_mark("answer_cut")
	else:
		# An off-axis player can follow the west sound or let it go by.
		await _turn_to(actor,actor.head.global_position+Vector3(0,0,4))
		if not await _until(func(): return dream.stage == S.IGNORE,13.0):
			return _failed("not answering did not resolve after five rings")
		_mark("fifth_ring_complete")
		if dream.second_ring_count != 5 or absf(dream._decision_elapsed-Flow.RING_LIMIT*Flow.RING_SECONDS) > .05:
			return _failed("ignore branch did not wait exactly five cycles")
		if not await _until(func(): return not dream._phone_audio.playing, .35):
			return _failed("unanswered ringing persisted after the fifth cycle")
		var expect_shadow := branch == "ignore"
		if expect_shadow:
			await _turn_to(actor,dream._shadow_anchor.global_position)
			if not await _until(func(): return dream.silhouette_played and dream._slit_shadow.visible,2.0):
				return _failed("west cue in view did not reveal the passage")
			_mark("silhouette_visible")
			if not await _until(func(): return not dream._slit_shadow.visible,2.2):
				return _failed("west silhouette never cleared")
			await _turn_to(actor,dream._angel_voice.global_position)
		var ignore_yaw: float = actor.rotation.y
		for row in C.WAKE:
			if not await _read(actor,row[1],row[0]):
				return false
		if dream.silhouette_played != expect_shadow or dream.face_seen:
			return _failed("ignore branch did not honor gaze, or showed the wrong figure")
		if absf(angle_difference(actor.rotation.y,ignore_yaw)) > .02:
			return _failed("ignore branch forced player yaw toward the Angel")
		if get_tree().paused:
			return _failed("paused tree leaked after ignore")
		if not await _until(func(): return dream.has_node("DropCamera"),1.5):
			return _failed("ignore branch did not fall")
		_mark("fall_begins")
		if not await _until(func(): return not dream._drop_streaks.visible and dream._curtain_cover.color.a >= .999,1.8):
			return _failed("fall did not reach full dark before laugh")
		_mark("dark_laugh")
	var old_room: WeakRef = weakref(dream)
	# A cold probe (unlike the continuous campaign) may be loading both
	# main and the required sauna on background threads. Bound that wait
	# using real time, not only the animated/accelerated QA clock.
	if not await preload("res://tools/festive_campaign_driver.gd").wait_scene(get_tree(), "res://main.tscn", 38.0):
		return _failed("branch did not complete the covered Day 2 handoff")
	if old_room.get_ref() != null:
		return _failed("phone room survived the completed Day 2 handoff")
	var world := get_tree().current_scene
	if world == null or world.scene_file_path != "res://main.tscn" or GameState.day != 2 or GameState.phase != GameState.Phase.DAY:
		return _failed("branch did not reach the playable Day 2 main world")
	var returned := world.get_node("Игрок")
	if not await _until(func(): return returned.can_move and not returned.is_fading and returned.is_on_floor(),12.):
		return _failed("Day 2 did not return controls")
	_mark("day2_control")
	var score := Vector2i(GameState.temptation,GameState.faith)
	if test_reentry:
		if score != before or prior_result == null or GameState.day1_routine.get(Flow.RESULT_KEY) != prior_result:
			return _failed("re-entering the dream changed the saved result or granted a second score")
	elif score != before + Vector2i(int(answered),int(not answered)) 		or not GameState.day1_routine.has(Flow.RESULT_KEY) 		or GameState.day1_routine[Flow.RESULT_KEY] != answered:
		return _failed("the wrong score or outcome survived the scene switch")
	print("DREAM2_PASS ",branch," topics=",topics," score=",score," day=",GameState.day)
	return true


func _warning_expected() -> Array:
	match story_case:
		"both": return [C.CONTINUE_TOPIC,[[C.HERO,C.CONTINUE_TOPIC],[C.HERO,C.WARN_DAY_AND_BED]]+C.WARNING]
		"day": return ["Я видел какую-то женщину возле храма.",[[C.HERO,"Я видел какую-то женщину возле храма."]]+C.WARNING]
		"night": return ["Перед сном у моего окна кто-то стоял.",[[C.HERO,"Перед сном у моего окна кто-то стоял."]]+C.WARNING_NIGHT_START+C.WARNING.slice(4)]
	# Investigating the window is not a sighting. The negative case is
	# intentionally loaded with the corresponding completed-task flags.
	return [C.CONTINUE_NEUTRAL,C.WARNING_UNSEEN]


func _verify_slit(dream: Node) -> bool:
	if dream._seam_beat != Flow.Seam.EYE:
		return _failed("curtain opened past the eye stage without dwelling")
	await _wait(.17)
	_mark("seam_one_eye")
	if not await _until(func(): return dream._seam_beat == Flow.Seam.OPEN,.60):
		return _failed("curtain did not open after the eye")
	if not await _until(func(): return dream._seam_beat == Flow.Seam.GRIN,.54):
		return _failed("recognizable grin cel missing from the opening")
	_mark("seam_grin")
	if not await _until(func(): return dream._seam_beat == Flow.Seam.SLAM,.76):
		return _failed("she stayed in the opening instead of slamming it")
	_mark("seam_slam")
	if not await _until(func(): return dream._seam_beat == Flow.Seam.DARK,.20):
		return _failed("slamming the cloth did not cut to black")
	if dream._slit_face.visible or not dream._seam_black.visible:
		return _failed("face persisted after closure or room did not go black")
	_mark("seam_dark")
	return true


func source_release() -> void:
	Input.action_release("interact")
	var evt := InputEventAction.new()
	evt.action = &"interact"
	evt.pressed = false
	get_viewport().push_input(evt,true)


func _tap(action: StringName) -> void:
	for down in [true,false]:
		var event := InputEventAction.new()
		event.action = action
		event.pressed = down
		get_viewport().push_input(event,true)
		await get_tree().process_frame


func _read(actor: Node, expected: String, speaker: String, hold_e := false) -> bool:
	if not await _until(func(): return actor._hint_manual and actor._hint_full_text == expected,9.):
		return _failed("missing authored caption '%s' (current '%s')" % [expected,actor._hint_full_text])
	var expected_speaker := "" if speaker == C.HERO else speaker
	if actor._hint_speaker.text != expected_speaker:
		return _failed("wrong speaker for " + expected)
	if capture:
		if not await _until(func(): return not actor._hint_reveal.is_active(),5.8):
			return _failed("caption failed to print at natural speed")
		await _wait(.64)
	elif actor._hint_reveal.is_active():
		await _tap(&"interact")
		if actor._hint_reveal.is_active() or not actor._hint_manual:
			return _failed("first input skipped rather than completing reveal")
	if test_intro_hold and expected == "Алло?":
		await _wait(3.5)
		if not actor._hint_manual or actor._hint_full_text != expected:
			return _failed("family caption advanced without the player")
	if hold_e:
		var e := InputEventAction.new()
		e.action = &"interact"
		e.pressed = true
		Input.action_press("interact")
		get_viewport().push_input(e,true)
		await get_tree().physics_frame
	else:
		await _tap(&"interact")
	print("DREAM2_CAPTION ",speaker,": ",expected)
	return true


func _walk_to(actor: Node,at: Vector3) -> bool:
	var goal := Vector2(at.x,at.z)
	var deadline := Engine.get_physics_frames()+roundi(4.8*Engine.physics_ticks_per_second)
	Input.action_press("move_forward")
	while Engine.get_physics_frames() < deadline:
		var position: Vector3 = actor.global_position
		if Vector2(position.x,position.z).distance_to(goal) < .16:
			Input.action_release("move_forward")
			await get_tree().physics_frame
			return true
		_angle_aim(actor,Vector3(at.x,actor.head.global_position.y,at.z))
		await get_tree().physics_frame
	Input.action_release("move_forward")
	return _failed("walking blocked on the path to a fixture")


func _fixture(dream: Node, target: StaticBody3D) -> bool:
	var actor: Node = dream._player
	var shape: CollisionShape3D = target.get_node("Shape")
	# Look from the position reached with normal walking/seating controls.
	_angle_aim(actor,shape.global_position)
	await get_tree().physics_frame
	await get_tree().physics_frame
	actor.raycast.force_raycast_update()
	var display_ready := await _until(func(): return actor.raycast.get_collider() == target and not target.get_prompt().is_empty() and actor.prompt_label.visible, .35)
	if not display_ready:
		print("DREAM2_FIXTURE_MISS ", target.name, " collider=",actor.raycast.get_collider()," distance=",actor.head.global_position.distance_to(target.global_position), " prompt=",target.get_prompt()," hud=",actor.prompt_label.visible," fixture=",target.get("fixture")," stage=",dream.stage)
		return false
	var before: int = dream.stage
	Input.action_press("interact")
	await get_tree().physics_frame
	await get_tree().process_frame
	Input.action_release("interact")
	return await _until(func(): return dream.stage != before,1.)


func _pick(dream: Node,key: String) -> bool:
	var button: Button = dream._question_buttons.get(key)
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		return _failed("GUI button not available: " + key)
	button.grab_focus()
	await _tap(&"ui_accept")
	if not await _until(func(): return dream.stage != S.QUESTION_MENU,1.):
		return _failed("keyboard confirmation didn't pick: " + key)
	return true


func _verify_pause(dream: Node) -> bool:
	await _tap(&"pause")
	if not get_tree().paused:
		return _failed("real Escape did not pause ringing decision")
	var old: float = dream._decision_elapsed
	var rings: int = dream.second_ring_count
	await get_tree().create_timer(2.65,true).timeout
	if absf(old-dream._decision_elapsed) > .0001 or dream.second_ring_count != rings:
		return _failed("ring deadline moved while the game was paused")
	await _tap(&"pause")
	if get_tree().paused:
		return _failed("Escape did not resume decision")
	return true


func _loop_curtain(dream: Node) -> bool:
	var actor: Node = dream._player
	actor.global_position = Vector3(4.31,.018,Flow.PORTAL_Z)
	actor.rotation.y = -PI*.5
	actor.head.rotation.x = 0.
	Input.action_press("move_forward")
	var passed := await _until(func(): return dream.portal_passes == 1,2.3)
	Input.action_release("move_forward")
	await _wait(.35)
	return passed and actor.global_position.x < -4.0 and dream.stage == S.FIRST_RING


func _angle_aim(actor: Node,point: Vector3) -> void:
	var to: Vector3 = point - actor.head.global_position
	actor.rotation.y = atan2(-to.x,-to.z)
	actor.head.rotation.x = atan2(to.y,Vector2(to.x,to.z).length())


func _mouse_aim(actor: Node,point: Vector3) -> void:
	var to: Vector3 = point - actor.head.global_position
	var desired_yaw := atan2(-to.x,-to.z)
	var desired_pitch := atan2(to.y,Vector2(to.x,to.z).length())
	var factor: float = actor.mouse_sensitivity * TapePreferences.look
	var event := InputEventMouseMotion.new()
	event.relative = Vector2(-angle_difference(actor.rotation.y,desired_yaw),actor.head.rotation.x-desired_pitch)/factor
	get_viewport().push_input(event,true)


func _turn_to(actor: Node, point: Vector3, immediate := false) -> void:
	if capture and not immediate:
		var from: Vector3 = -actor.head.global_basis.z
		var to: Vector3 = actor.head.global_position.direction_to(point)
		for i in range(1,13):
			var direction := from.slerp(to,smoothstep(0.,1.,float(i)/12.))
			_angle_aim(actor,actor.head.global_position+direction)
			await get_tree().physics_frame
	else:
		_mouse_aim(actor,point)
		# No capture in headless/hidden embedding. The driver only supplies
		# the same view axes; gameplay still owns the turn and sight tests.
		await get_tree().physics_frame
		var facing: Vector3 = -actor.head.global_basis.z
		var desired: Vector3 = actor.head.global_position.direction_to(point)
		if facing.dot(desired) < .95:
			_angle_aim(actor,point)
	await get_tree().physics_frame


func _until(predicate: Callable, seconds: float) -> bool:
	var deadline := Engine.get_physics_frames() + roundi(seconds*Engine.physics_ticks_per_second)
	while not predicate.call() and Engine.get_physics_frames() < deadline:
		await get_tree().physics_frame
	return predicate.call()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,true).timeout


func _failed(message: String) -> bool:
	push_error("DREAM2_FAIL " + message)
	return false
