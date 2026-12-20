extends Node
## Regression using the live startup, morning scripts, cooking/minigames,
## camera, player capsule and cemetery geometry. Only indoor fixture setup
## warps; both outbound/escape segments use actual movement.
const S = GameState.Day2Stage
var world: Node
var cemetery: Node3D
var player: CharacterBody3D
var story: Node3D
var failures := 0
var count := 0
var frames_dir := ""
var accepted := false
var auto_caption := true
var took_silhouette := false
var _mcp: RefCounted


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := OS.get_cmdline_user_args()
	accepted = "allow" in args
	for arg in args:
		if arg.begins_with("/"):
			frames_dir = arg
	call_deferred("_run")


func _check(ok: bool, what: String) -> void:
	count += 1
	failures += int(not ok)
	print("DAY2 ", "PASS " if ok else "FAIL ", what)


func _tick(n := 1) -> void:
	for _frame in n:
		await get_tree().physics_frame


func _press(key: int) -> void:
	for down in [true,false]:
		var button := InputEventKey.new()
		button.keycode = key
		button.pressed = down
		Input.parse_input_event(button)
		await get_tree().process_frame


func _flow_until(target: int, limit := 800) -> void:
	for _frame in limit:
		if int(GameState.day2_stage) == target and not story._locked:
			break
		if auto_caption and player._hint_manual:
			await _press(KEY_ENTER)
		else:
			var no := _button(story._horror_ui,"Включить на эту сцену" if accepted else "Играть без микрофона")
			if no:
				no.pressed.emit()
			await _tick()


func _button(root: Node, title: String) -> Button:
	for button: Button in root.find_children("*","Button",true,false):
		if button.text == title:
			return button
	return null


func _place(at: Vector3, gaze: Vector3) -> void:
	player.global_position = at
	player.velocity = Vector3.ZERO
	_look(gaze)
	player.reset_physics_interpolation()


func _look(gaze: Vector3) -> void:
	var head: Node3D = player.get_node("Head")
	var diff := gaze - head.global_position
	player.rotation.y = atan2(-diff.x,-diff.z)
	head.rotation.x = atan2(diff.y,Vector2(diff.x,diff.z).length())


func _use_fixture(target: Node3D, test_name: String) -> void:
	# Spawn near the household prop, then exercise the player's real ray/E.
	var from := target.global_position+Vector3(-.99,0.,.1)
	if target == story._grave:
		from = target.global_position+Vector3(.99,0.,1.02)
	_place(from,target.global_position+Vector3.UP*.85)
	await _tick(6)
	player.raycast.force_raycast_update()
	_check(player.raycast.get_collider() == target, test_name + " reachable ray")
	if player.raycast.get_collider() != target:
		print("DAY2 TARGET collision ",player.raycast.get_collider()," wanted ",target, " from ",player.global_position)
		target.interact()
	else:
		Input.action_press("interact")
		await _tick(3)
		Input.action_release("interact")
		await _tick(3)
		if not story._locked:
			# InputEvent joins real UI path even on a headless driver.
			await _press(KEY_E)
	_check(story._locked,test_name + " interaction starts")


func _walk(d: float, x: float) -> bool:
	return await _walk_world(story.to_global(story._site(d,x)))


func _walk_world(goal: Vector3) -> bool:
	var paused_here := false
	Input.action_press("move_forward")
	for frame in 145:
		if story._locked:
			if not took_silhouette and is_instance_valid(story._shade):
				took_silhouette = true
				await _tick(35)
				await _shot("03-silhouette")
			Input.action_release("move_forward")
			paused_here = true
			await _tick()
			if player._hint_manual:
				await _press(KEY_ENTER)
			continue
		if paused_here:
			Input.action_press("move_forward")
			paused_here = false
		var diff := goal - player.global_position
		if Vector2(diff.x,diff.z).length() < .26:
			Input.action_release("move_forward")
			return true
		_look(goal+Vector3.UP*1.56)
		await _tick()
	Input.action_release("move_forward")
	print("DAY2 WALK stopped ",player.global_position, " expected ",goal)
	return false


func _shot(name: String) -> void:
	if frames_dir.is_empty() or DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	var view: Image
	if is_instance_valid(_mcp):
		view = await _mcp.screenshot()
		_check(view != null, "Runtime MCP screenshot " + name)
	if view == null:
		view = get_viewport().get_texture().get_image()
	view.save_png(frames_dir.path_join(name+".png"))


func _run() -> void:
	GameState.reset_game()
	GameState.day=2
	GameState.phase=GameState.Phase.DAY
	GameState.has_entered_church=true
	GameState._load_tasks_for_day(2)
	world = load("res://main.tscn").instantiate()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	cemetery=world.get_node("Старое кладбище")
	player=world.get_node("Игрок")
	story=cemetery.get_node("Day2CemeteryStory")
	await _tick(112)
	if not frames_dir.is_empty() and DisplayServer.get_name() != "headless":
		_mcp = preload("res://tools/tape_mcp_probe.gd").new()
		if not await _mcp.open(self):
			_mcp = null
		_check(_mcp != null, "Runtime MCP authentication")
		if _mcp:
			var info: Dictionary = await _mcp.read_node(story)
			_check(not info.is_empty(), "Runtime MCP reads Day2 controller node")
	_check(GameState.day2_story_active and GameState.day2_stage==S.MORNING and player.can_move, "normal Day 2 arrival arms the visitor")
	GameState.complete_task("clean_yard")
	var blocked_organ := world.get_node("Храм/Мебель/Орган")
	blocked_organ.interact(player)
	var spots: Array = world.get_node("Двор/Уборка")._spots
	for spot in spots:
		spot.hold_interact()
	_check(not GameState.current_tasks.clean_yard and player.can_move and not spots[0].is_cleaned, "pre-breakfast duties do not consume tasks or lock later progression")
	await _use_fixture(story._woman,"visitor")
	await _shot("01-visitor")
	await _flow_until(S.RING)
	_check(story._ring.visible and "кольцо" in story._woman.get_prompt(),"handed-over ring is a separate interaction")
	story._woman.interact()
	await _tick(16)
	await _shot("02-ring")
	await _flow_until(S.BREAKFAST)
	_check(GameState.day2_stage==S.BREAKFAST and not story._woman.visible,"ring inspection prompts breakfast")
	var bread := world.find_child("ToastItem",true,false)
	var toaster := world.find_child("Toaster",true,false)
	var can := world.find_child("DrinkCan",true,false)
	bread.interact(player)
	toaster.interact(player)
	for _frame in 150:
		if toaster.progress >= .64: break
		await get_tree().process_frame
	toaster.interact(player)
	toaster.interact(player)
	can.interact(player)
	_check(GameState.current_tasks.cook and GameState.day2_stage==S.DUTIES,"real breakfast minigame consumes toast and opens duties")
	for spot in world.get_node("Двор/Уборка")._spots:
		if spot.required_for_cleanup and spot.available_today():
			spot.hold_interact()
	var organ := world.get_node("Храм/Мебель/Орган")
	organ.interact(player)
	for sequence in organ._minigame.ROUND_SEQUENCES:
		while not organ._minigame._accepting_input:
			await get_tree().process_frame
		for key in sequence:
			organ._minigame._on_key_pressed(key)
	await _flow_until(S.MOLEBEN)
	_check(GameState.phase==GameState.Phase.EVENING and GameState.day2_stage==S.MOLEBEN, "actual chores and organ open Evening at the lectern")
	await _tick(60)
	_check(GameState.phase==GameState.Phase.EVENING and not GameState.needs_wash(),"night does not advance autonomously")
	var desk := world.get_node("%Аналой")
	_check("молебен" in desk.get_prompt(),"lectern exposes the Day 2 moleben")
	desk.interact()
	await _flow_until(S.PILGRIMAGE)
	_check(GameState.phase==GameState.Phase.NIGHT and not GameState.needs_wash(), "moleben opens dark cemetery route, bath waits")
	_check(not world.get_node("Жилое крыло/Спальня/Кровать").can_sleep(),"bed cannot skip cemetery")
	_place(Vector3(-14,0,-26),Vector3(-14,1.6,-40))
	await _tick(11)
	for d in range(cemetery.GATE-3,39):
		if not await _walk(d,0.):
			_check(false, "outbound path blocked at %s" % d)
			get_tree().quit(1)
			return
		if is_instance_valid(story._shade) and story._shade.visible:
			await _shot("03-silhouette")
	var out_ok := GameState.day2_stage==S.LITIA
	_check(out_ok and story._silhouette_done, "full downhill capsule walk plays the silhouette, returns control")
	await _walk(43,0.)
	await _walk(47.1,0.)
	await _walk(47.1,-1.1)
	_look(story._grave.global_position+Vector3.UP*.77)
	await _tick(24)
	await _shot("04-grave")
	player.raycast.force_raycast_update()
	_check(player.raycast.get_collider() == story._grave,"grave readable and selectable from burial aisle")
	story._grave.interact()
	await _flow_until(S.SEARCH)
	_check(GameState.day2_stage==S.SEARCH and story._tree.visible,"litiya followed by fallen tree and playable search")
	_check(not story._mic.active,"no physical microphone capture in this automated QA")
	var meter: Node = story._mic
	for n in 20:
		meter._measure(-22.,1./60.)
	_check(meter.level>.70,"simulated loudness raises response envelope")
	for n in 90:
		meter._measure(-60.,1./60.)
	_check(meter.level<.06,"simulated quiet decays the response envelope")
	var gate: Vector3 = story.to_global(story._site(36.0))+Vector3.UP*.85
	_look(gate)
	await _tick(60)
	await _shot("05-tree")
	var hit := player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(gate+Vector3.FORWARD,gate+Vector3.BACK))
	_check(hit.get("collider") == story._entry, "tree closes real entrance collision")
	await _escape_and_reveal(47)
	if story._angels.size()==3:
		var actor: Node3D = story._angels[1].node
		_look(actor.global_position+Vector3.UP*1.1)
		await _tick(10)
		var initial := actor.global_position
		await _tick(65)
		_check(initial.is_equal_approx(actor.global_position),"observed angels freeze")
		_look(player.global_position + (player.global_position-actor.global_position).normalized()*2.0+Vector3.UP*1.5)
		await _tick(72)
		_check(actor.global_position.distance_to(initial)>.36,"unseen angels move along escape trail")
		await _flow_until(S.SEARCH,950)
	_check(GameState.day2_retry==1 and GameState.day2_stage==S.SEARCH and cemetery.day2_breach_station()==43, "actual catch restores search and switches to alternate breach")
	_check(story._tree.visible and story._grave.get_prompt().is_empty(), "catch does not replay or reset litia")
	await _escape_and_reveal(43)
	var at_station: float = cemetery.GATE - 30. - cemetery.to_local(player.global_position).z
	for d in range(floori(at_station),cemetery.JUNCTION-1,-1):
		if not await _walk(d,cemetery._woodline(d)):
			_check(false,"alternate return is blocked at %s" % d)
			break
	for d in range(cemetery.JUNCTION-1,cemetery.GATE-4,-1):
		if not await _walk(d,maxf(0.,(d-cemetery.JUNCTION+3)*.78)):
			_check(false,"return trail blocked at %s" % d)
			break
	_check(GameState.day2_stage in [S.ESCAPED,S.CHASE] and not GameState.needs_wash(),"return needs the church, not just the end of forest")
	var yard_route: Array[Vector3] = [
		Vector3(-14.,-.19,-26.),Vector3(-14.,-.19,-21.),Vector3(-13.2,-.19,-16.),
		Vector3(-12.4,-.19,-12.),Vector3(-12.4,-.19,-8.),Vector3(-12.4,-.19,-4.),
		Vector3(-12.4,-.19,0.),Vector3(-12.4,-.19,4.),Vector3(-12.4,-.19,8.),
		Vector3(-12.4,-.19,12.),Vector3(-8.,-.19,14.),Vector3(-4.,-.18,14.),
		Vector3(0.,-.05,13.5),
	]
	var can_reach := true
	for waypoint in yard_route:
		if not await _walk_world(waypoint):
			can_reach = false
			break
	_check(can_reach,"first-person return across the monastery courtyard")
	if can_reach:
		var entry := world.get_node("%Здание/Structure/Doors/MainDoor")
		if not entry.is_open:
			entry.interact()
			await _tick(45)
		await _walk_world(Vector3(0.,.11,8.5))
		await _tick(25)
	else:
		# Keep checking the Area3D bookkeeping but fail the real route above.
		_place(Vector3(0.,.11,8.0),Vector3(0.,1.5,-7.))
		await _tick(25)
	_check(GameState.day2_stage==S.COMPLETE and GameState.needs_wash(), "enter actual church area completes journey and restores planned bath")
	_check(story._angels.is_empty() and not story._mic.active,"church stops angels and live sound input")
	print("DAY2 RESULT checks=",count," failures=",failures," permission_button=",accepted)
	world.queue_free()
	await _tick(4)
	get_tree().quit(1 if failures else 0)


func _escape_and_reveal(gap: int) -> void:
	await _walk(49.,0.)
	await _walk(42.0 if gap==43 else float(gap),0.)
	for x in range(1,21):
		if x==14 and gap==43:
			await _walk(42.0,14.)
			await _walk(43.,14.)
		if not await _walk(42.0 if gap==43 and x<14 else float(gap),float(x)):
			_check(false,"reachable breach %s at X=%s" % [gap,x])
			return
	_check(GameState.day2_stage==S.ESCAPED,"walk through physical breach %s" % gap)
	for d in range(gap-1,gap-17,-1):
		await _walk(d,cemetery._woodline(d))
		if story._behind_sound:
			break
	var p: Vector3 = story._reveal_point
	_look(p+Vector3.UP)
	await _tick(20)
	_check(story._scare_shown and story._behind_sound and story._angels.size()==3,"one scare, positional warning, then real first turn reveals three angels")
	await _shot("06-angels-%s" % gap)
