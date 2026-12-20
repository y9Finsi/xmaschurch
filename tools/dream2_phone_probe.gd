extends Node
## Real E / manual captions / topic GUI / mouse turn / Escape on Dream 1.
## Keep the driver outside current_scene so it can await the real morning.
const C := preload("res://data/dialogues/dream_2_phone_lines.gd")
const Flow := preload("res://scenes/dreams/dream_2_flow.gd")
const S := Flow.Stage

var test_portals := false
var test_pause := true
var test_reentry := false
var test_intro_hold := false


func play(dream: Node, branch: String, all_topics := false) -> bool:
	var actor: Node = dream.get_node("Player")
	var before := Vector2i(GameState.temptation,GameState.faith)
	var answered := branch != "ignore"
	var prior_result: Variant = GameState.day1_routine.get(Flow.RESULT_KEY)
	if not branch in ["answer-turn","answer-ignore-look","ignore"]:
		return _failed("unknown path " + branch)
	if not await _until(func(): return not SceneHandoff.busy, 4.):
		return _failed("dream ingress held")
	if actor._hint_full_text != C.INTRO and not await _until(func(): return actor._hint_full_text == C.INTRO,1.):
		return _failed("the room intro never appears")
	if dream._angel.visible or not dream.phone.rested or not dream._phone_audio.playing 			or dream._phone_audio.stream.get_length() < 2.39:
		return _failed("initial set is not two empty chairs and a ringing on-hook phone")
	if GameState.day1_routine.has(Flow.STARTED_KEY):
		return _failed("bedroom ring sync escaped dream entry")
	if test_portals and not await _loop_curtain(dream):
		return _failed("walk-through curtain did not emerge on opposite side")
	if not await _walk_to(actor,Vector3(0,.02,1.57)) or not await _fixture(dream,dream.phone_target):
		return _failed("first phone could not be picked up through raycast")
	if not await _until(func(): return not dream.phone.rested and dream.phone.receiver.get_parent() == actor.head,2.):
		return _failed("first phone receiver did not leave its cradle")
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
	for row in C.ARRIVAL:
		if not await _read(actor,row[1],row[0]):
			return false
	if not await _until(func(): return dream.stage == S.CHAIR,3.):
		return _failed("control did not return for seating")
	if not actor.can_move or not dream.phone.rested:
		return _failed("free control or handset return missing after first call")
	if not await _walk_to(actor,Vector3(actor.global_position.x,.02,1.13)) \
			or not await _walk_to(actor,Vector3(1.65,.02,1.13)) or not await _fixture(dream,dream.chair_target):
		return _failed("seat could not be occupied through raycast")
	if not await _until(func(): return dream.stage == S.QUESTION_MENU,3.):
		return _failed("seating did not open topic menu")
	if actor.head.position.y > 1.20 or dream._question_buttons.size() != 5:
		return _failed("posture not seated or four topics and early continue not available")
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
	if not await _read(actor,C.CONTINUE_TOPIC,C.HERO):
		return false
	if not await _read(actor,Flow.warning_detail(GameState.day1_routine),C.HERO):
		return false
	for row in C.WARNING:
		if not await _read(actor,row[1],row[0]):
			return false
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
	if dream._choice_panel.visible or not actor.can_move or not dream.phone.rested:
		source_release()
		return _failed("second-ring decision is not free gameplay")
	await _wait(.40)
	if dream.stage != S.SECOND_RING or not dream.phone.rested:
		source_release()
		return _failed("the held E that closed the warning accepted the call")
	source_release()
	await get_tree().physics_frame
	if test_pause and not await _verify_pause(dream):
		return false
	if answered:
		if not await _fixture(dream,dream.phone_target):
			return _failed("second phone could not be picked up through raycast")
		if not await _until(func(): return not dream.phone.rested and dream.phone.receiver.get_parent() == actor.head,2.0):
			return _failed("second phone receiver did not leave its cradle")
		for row in C.STRANGER:
			if not await _read(actor,row[1],row[0]):
				return false
		if not await _until(func(): return dream.stage == S.TURN,2.):
			return _failed("turn decision absent")
		if branch == "answer-turn":
			var face: Vector3 = dream._slit_face.global_position
			_mouse_aim(actor,face)
			await get_tree().physics_frame
			var facing: Vector3 = -actor.head.global_basis.z
			var to_face: Vector3 = (face-actor.head.global_position).normalized()
			if DisplayServer.get_name() == "headless" and facing.dot(to_face) < .85:
				# DisplayServerHeadless cannot hold native mouse capture. Set only
				# the look axes, then let gameplay detect the actual camera turn.
				_angle_aim(actor,face)
			if not await _until(func(): return dream.face_seen and dream._slit_face.visible,1.5):
				return _failed("looking back did not reveal the face through the slit")
		else:
			await _wait(2.5)
			if dream.face_seen or dream._slit_face.visible or dream.stage != S.TURN:
				return _failed("face shown to a player who did not turn")
			if not await _until(func(): return dream.stage == S.DEPARTURE,2.6):
				return _failed("not turning softlocked")
	else:
		var tree := get_tree()
		if not await _until(func(): return dream.stage == S.IGNORE,13.0):
			return _failed("not answering did not resolve after five rings")
		if dream.second_ring_count != 5 or dream._phone_audio.playing \
				or absf(dream._decision_elapsed-Flow.RING_LIMIT*Flow.RING_SECONDS) > .05:
			return _failed("ignore branch did not wait exactly five cycles")
		for row in C.WAKE:
			if not await _read(actor,row[1],row[0]):
				return false
		if not dream.silhouette_played or dream.face_seen:
			return _failed("ignore must show only the passing silhouette")
		if tree.paused:
			return _failed("paused tree leaked after ignore")
	var old_room: WeakRef = weakref(dream)
	await _until(func(): return old_room.get_ref() == null and not SceneHandoff.busy,10.)
	var world := get_tree().current_scene
	if world == null or world.scene_file_path != "res://main.tscn" or GameState.day != 2 or GameState.phase != GameState.Phase.DAY:
		return _failed("branch did not reach the playable Day 2 main world")
	var score := Vector2i(GameState.temptation,GameState.faith)
	if test_reentry:
		if score != before or prior_result == null or GameState.day1_routine.get(Flow.RESULT_KEY) != prior_result:
			return _failed("re-entering the dream changed the saved result or granted a second score")
	elif score != before + Vector2i(int(answered),int(not answered)) 		or not GameState.day1_routine.has(Flow.RESULT_KEY) 		or GameState.day1_routine[Flow.RESULT_KEY] != answered:
		return _failed("the wrong score or outcome survived the scene switch")
	print("DREAM2_PASS ",branch," topics=",topics," score=",score," day=",GameState.day)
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
	if actor._hint_reveal.is_active():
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
	var deadline := Time.get_ticks_msec()+4800
	Input.action_press("move_forward")
	while Time.get_ticks_msec() < deadline:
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


func _until(predicate: Callable, seconds: float) -> bool:
	var deadline := Time.get_ticks_msec() + roundi(seconds*1000.)
	while not predicate.call() and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
	return predicate.call()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds,true).timeout


func _failed(message: String) -> bool:
	push_error("DREAM2_FAIL " + message)
	return false
