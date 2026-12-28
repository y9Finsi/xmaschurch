extends Node

const FestiveCampaign := preload("res://tools/festive_campaign_driver.gd")
## Regression using the live startup, morning scripts, cooking/minigames,
## camera, player capsule and cemetery geometry. Only indoor fixture setup
## warps; both outbound/escape segments use actual movement.
const S = GameState.Day2Stage
const B = GameState.Day2Bath
var standalone:=true
var retries := 0
var night_only := false
var require_mcp := false
var inputs := 0
var recorder: Node
var walking:=false
var photo_only := false
var avoid_scare_view := 0.
var last_read_line := ""
var seam_observed:=Transform3D.IDENTITY
var seam_lens:=0.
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
	if not standalone:return
	var args := OS.get_cmdline_user_args()
	accepted = "accept" in args
	retries = 2 if "retry" in args else 0
	night_only = "night" in args
	require_mcp = "mcp" in args
	photo_only = "photo" in args
	avoid_scare_view = -12. if "chase-look-down" in args else (12. if "chase-look-up" in args else 0.)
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
	if _mcp and key==KEY_ENTER and is_instance_valid(player) and player._hint_manual:
		var line:String=player.hint_label.text
		if last_read_line!=line:
			last_read_line=line
			await get_tree().create_timer(clampf(.026*line.length(),.85,2.8),false).timeout
	if _mcp:
		await _key_input(key,true);await _tick(2);await _key_input(key,false);return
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
			var no := _button(story._horror_ui,"Играть без микрофона")
			if no: await _click(no)
			await _tick()


func _button(root: Node, title: String) -> Button:
	if not is_instance_valid(root):return null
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
	# Physics probe can set its own view deterministically. Rendered proofs use
	# ordinary local mouse motion and authenticated MCP input when changing direction.
	var head: Node3D = player.get_node("Head")
	var diff := gaze - head.global_position
	var yaw:=atan2(-diff.x,-diff.z)
	var pitch:=atan2(diff.y,Vector2(diff.x,diff.z).length())
	if _mcp and DisplayServer.get_name()!="headless":
		var gain:float=player.mouse_sensitivity*TapePreferences.look
		var motion:=InputEventMouseMotion.new()
		motion.relative=Vector2(-angle_difference(player.rotation.y,yaw),head.rotation.x-pitch)/gain
		# Dispatched to this instance only, never the user's global pointing device.
		get_viewport().push_input(motion,true)
	else:
		player.rotation.y = yaw
		head.rotation.x = pitch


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
		return
	else:
		Input.action_press("interact")
		await _tick(3)
		Input.action_release("interact")
		await _tick(3)
		if not story._locked:
			# InputEvent joins real UI path even on a headless driver.
			await _press(KEY_E)
	_check(story._locked,test_name + " interaction starts")


func _forward(on:bool)->void:
	if walking==on:return
	walking=on
	if _mcp:await _key_input(KEY_W,on)
	elif on:Input.action_press("move_forward")
	else:Input.action_release("move_forward")


func _walk(d: float, x: float) -> bool:
	return await _walk_world(story.to_global(story._site(d,x)))


func _walk_world(goal: Vector3) -> bool:
	var paused_here := false
	await _forward(true)
	for frame in 520:
		if story._locked:
			if not took_silhouette and is_instance_valid(story._shade):
				took_silhouette = true
				await _tick(35)
				var vp := story._shade.get_node_or_null("PerchedRigViewport") as SubViewport
				var puppet := vp.get_node_or_null("PerchedRig") as SpriteRig if vp else null
				var perched := story._shade.get_node_or_null("Силуэт Демонессы на ветви") as MeshInstance3D
				_check(puppet != null and puppet.get_layer_keys().size() >= 9, "actual branch silhouette uses articulated demon rig")
				_check(vp != null and perched != null and perched.material_override is ShaderMaterial and perched.material_override.get_shader_parameter("portrait") == vp.get_texture(), "perched material receives same live rig alpha")
				await _shot("03-silhouette")
			await _forward(false)
			paused_here = true
			await _tick()
			if player._hint_manual:
				await _press(KEY_ENTER)
			continue
		if paused_here:
			await _forward(true)
			paused_here = false
		var diff := goal - player.global_position
		if Vector2(diff.x,diff.z).length() < .16:
			await _forward(false)
			return true
		# Keep the horizon steady over near waypoints; only interaction shots pitch down.
		var eyes:Vector3=player.get_node("Head").global_position
		var look_height := clampf((goal.y-player.global_position.y)*.21,-.10,.10)
		if GameState.day2_stage in [S.ESCAPED,S.CHASE] and not is_zero_approx(avoid_scare_view):
			look_height = avoid_scare_view * Vector2(diff.x,diff.z).length()
		_look(Vector3(goal.x,eyes.y+look_height,goal.z))
		await _tick()
	await _forward(false)
	print("DAY2 WALK stopped ",player.global_position, " expected ",goal)
	return false


func _shot(name: String) -> void:
	if frames_dir.is_empty() or DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	var view: Image
	if is_instance_valid(_mcp):
		var path:="user://screenshots/day2_"+name+".png"
		var response:Dictionary=await _mcp._send("runtime.screenshot",{"image_response_mode":"disk","save_path":path})
		if response.has("path") and FileAccess.file_exists(path):view=Image.load_from_file(path)
		_check(view != null, "Runtime MCP screenshot " + name)
	if view == null:
		view = get_viewport().get_texture().get_image()
	view.save_png(frames_dir.path_join(name+".png"))


func _visual_beat(tag:String)->void:
	var arm:Node=story._hands
	match tag:
		"ладони_грязь","ладони_чистые":
			var clean:=tag=="ладони_чистые"
			var shown:bool=arm.arms.is_bound()
			var eye:Camera3D = arm.eye
			for i in arm.arms._parts.size():
				var side:MeshInstance3D = arm.arms._parts[i]
				var bounds:AABB = side.global_transform * side.custom_aabb
				var palm:Vector3 = arm.arms.palm_world(&"r" if i==0 else &"l")
				var trace:=PhysicsRayQueryParameters3D.create(eye.global_position,palm,1,[player.get_rid()])
				shown=shown and side.is_visible_in_tree() and bounds.has_point(eye.global_position) and eye.is_position_in_frustum(palm)
				shown=shown and player.get_world_3d().direct_space_state.intersect_ray(trace).is_empty()
			_check(shown and arm.lift>.97 and (arm.soil<.02 if clean else arm.soil>.98),
				"both real WRAD hands visible at "+tag)
		"дочь_встреча":
			var stage:Node=story._evening.room
			var face:Vector3=stage.child.global_position+Vector3.UP*1.25
			_check(stage.room.scene_file_path.ends_with("dream_0/apartment.tscn") and stage.eye.get_world_3d()!=player.get_world_3d() and stage.eye.is_position_in_frustum(face) and stage.daughter.current.id == "girl_vision_down" and stage.child.get_node_or_null("Подарок дочери") == null and not stage.child.get_node("Actor").is_visible_in_tree(), "real retained sofa-room frames the daughter with both hands lowered")
		"тень_до_поворота":
			_check(story._spoken_scare and story._shadow_elapsed<.77 and story.cemetery._angels.all(func(n):return n.pose==0), "ground shadow starts before any statue changes its pose")
		"шов_до":
			seam_observed=player.get_node("Head").global_transform
			seam_lens=get_viewport().get_camera_3d().fov
		"шов_после":
			var restored:Transform3D=player.get_node("Head").global_transform
			var drift:=restored.origin.distance_to(seam_observed.origin)
			var angle:=restored.basis.z.angle_to(seam_observed.basis.z)
			_check(drift<.025 and angle<.025 and absf(get_viewport().get_camera_3d().fov-seam_lens)<.015 and is_instance_valid(story._evening.water) and story._evening.water.playing,"same physical tile gaze restored; water resumes")
		"улыбка_стекло":
			var actor:Node3D=story._evening.demon
			var pane:Node3D=story._evening._pane
			var eye:=get_viewport().get_camera_3d()
			var pt:Vector3=actor.finale_world_eyes()
			var space:=player.get_world_3d().direct_space_state
			var high:=space.intersect_ray(PhysicsRayQueryParameters3D.create(eye.global_position,pt,1,[player.get_rid()]))
			var low:=space.intersect_ray(PhysicsRayQueryParameters3D.create(eye.global_position,actor.global_position+Vector3.UP*.18,1,[player.get_rid()]))
			_check(high.is_empty() and not low.is_empty(), "physical aperture transmits eye ray, real lower wall blocks boots")
			_check(actor.visible and story._evening._opening.below_sill_blocks(eye.global_position,actor.global_position+Vector3.UP*.18) and eye.is_position_in_frustum(pt) and pt.z<pane.global_position.z and not story._evening.sauna.get_node("SaunaScareSprite").visible,"one original demoness framed behind glass")
	if frames_dir.is_empty() or DisplayServer.get_name()=="headless":return
	var wanted:Dictionary={"дочь_встреча":"12-daughter","тень_до_поворота":"05b-shadow","наблюдатели_калитка":"07a-watcher-position","ладони_грязь":"08-dirt","наблюдатели_баня":"08c-cabin","ладони_чистые":"09-clean","шов_до":"10-tile-before","улыбка_стекло":"11-window","шов_после":"13-tile-after","вышел_из_бани":"14-porch"}
	if not wanted.has(tag):return
	if tag=="вышел_из_бани":
		while is_instance_valid(player) and player.is_fading:await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var frame:=get_viewport().get_texture().get_image()
	if frame and not frame.is_empty():frame.save_png(frames_dir.path_join(str(wanted[tag])+".png"))


func _run() -> void:
	# This QA observer must survive both genuine scene transitions.
	if get_tree().current_scene==self: get_tree().current_scene=null
	GameState.reset_game()
	if OS.get_cmdline_user_args().has("rebuild-fixtures"):
		await _rebuild_fixtures()
		return
	if night_only:
		await _start_at_f1()
		return
	GameState.day=2
	GameState.phase=GameState.Phase.DAY
	GameState.has_entered_church=true
	GameState._load_tasks_for_day(2)
	world = load("res://main.tscn").instantiate()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	get_tree().root.add_child(world)
	get_tree().current_scene=world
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
	for _frame in 220:
		if toaster.progress >= .64: break
		await get_tree().physics_frame
	print("DAY2 breakfast progress=",toaster.progress," state=",toaster.state)
	toaster.interact(player)
	toaster.interact(player)
	can.interact(player)
	_check(GameState.current_tasks.cook and GameState.day2_stage==S.DUTIES,"real breakfast minigame consumes toast and opens duties")
	for spot in world.get_node("Двор/Уборка")._spots:
		if spot.required_for_cleanup and spot.available_today():
			spot.hold_interact()
	var organ := world.get_node("Храм/Мебель/Орган")
	organ.interact(player)
	if not is_instance_valid(organ._minigame):
		_check(false,"actual organ opens after breakfast");get_tree().quit(1);return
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
	await _night_route()


func _rebuild_fixtures()->void:
	# These are reconstruction fixtures, not the recorded physical route. Verify
	# existing GameState survives a real free/recreate of all main-world nodes.
	var tree:=get_tree()
	GameState.day=2;GameState.phase=GameState.Phase.NIGHT;GameState.has_entered_church=true
	GameState._load_tasks_for_day(2);GameState.day2_story_active=true
	GameState.day2_stage=S.COMPLETE;GameState.churchyard_latched=true
	GameState.day2_ring_placed=true;GameState.night_beat_day=2
	_mcp=preload("res://tools/tape_mcp_probe.gd").new()
	if not await _mcp.open(self):return _fail_end("MCP fixture connection")
	var prev:WeakRef
	for phase_id in [B.FIRST_LADLE,B.VISION,B.CHOICE,B.ANSWERED,B.LEFT]:
		GameState.day2_bath=phase_id
		if phase_id==B.ANSWERED:
			GameState.day2_bath=B.CHOICE;GameState.record_bath_answer(false)
		elif phase_id==B.LEFT:
			GameState.day2_bath=B.DRESSED;GameState.leave_day2_bath()
		var faith:=int(GameState.faith);var tempt:=int(GameState.temptation)
		# The project's F1/location loader explicitly distinguishes world
		# reconstruction from actually starting the next morning.
		GameState.skip_day_spawn=true
		if tree.change_scene_to_file("res://main.tscn")!=OK:return _fail_end("rebuild main")
		await tree.scene_changed;await _tick(115)
		world=tree.current_scene;player=world.get_node("Игрок");cemetery=world.get_node("Старое кладбище")
		story=cemetery.get_node("Day2CemeteryStory")
		var e:Node=story._evening;var read:Dictionary=await _mcp.read_node(e)
		_check(not read.is_empty() and not read.has("error") and (prev==null or prev.get_ref()==null),"rebuilt evening controller replaces previous instance: "+str(phase_id))
		prev=weakref(e)
		var rail:Node=world.get_node("Двор/Ограда/Ironwork")
		_check(GameState.churchyard_latched and rail.is_gate_settled(&"Churchyard",true) and GameState.day2_ring_placed,"rear barrier and original ring retained: "+str(phase_id))
		_check(faith==GameState.faith and tempt==GameState.temptation and not is_instance_valid(e.room) and not is_instance_valid(e.water),"no duplicated score, stale camera or water after rebuild: "+str(phase_id))
		if phase_id<=B.CHOICE:
			_check(story._angels.size()==3 and story._angels.all(func(o):return o.node.global_position.x>24.),"same-stage observers reconstruct outside east rails")
		else:_check(story._angels.is_empty(),"figures stay gone after chosen promise")
		if phase_id==B.VISION:_check(GameState.day2_bath==B.SECOND_LADLE,"rebuilding during vision restores accessible shower checkpoint")
		if phase_id==B.ANSWERED:_check(GameState.day2_bath==B.ANSWERED and GameState.bath_answer==GameState.BathAnswer.REFUSE and not GameState.washed_night_two,"answer retained, bed still locked before dressing")
		if phase_id==B.LEFT:_check(GameState.washed_night_two and world.get_node("Жилое крыло/Спальня/Кровать").can_sleep(),"bed remains usable after rebuilding completed night")
	await _finish()


func run_from_pilgrimage(current:Node, hero:CharacterBody3D, bargain:bool)->bool:
	# Campaign/smoke harness only. Morning and moleben already ran in this world.
	# One explicit fixture at the rear court; thereafter genuine movement up to bed.
	world=current
	player=hero
	cemetery=world.get_node("Старое кладбище")
	story=cemetery.get_node("Day2CemeteryStory")
	accepted=bargain
	if GameState.day2_stage!=S.PILGRIMAGE:return false
	_place(Vector3(-14.,0.,-26.),Vector3(-14.,1.6,-40.))
	await _night_route()
	return failures==0 and GameState.washed_night_two and GameState.churchyard_latched


func _night_route() -> void:
	if is_instance_valid(story._evening):
		story._evening.staging_beat.connect(_visual_beat)
	await _tick(11)
	for d in range(cemetery.GATE-3,39):
		if not await _walk(d,0.):
			_check(false, "outbound path blocked at %s" % d)
			if standalone:get_tree().quit(1)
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
	await _tap_world()
	await _flow_until(S.LITIA)
	_check(GameState.day2_ring_placed and story._memorial_ring.visible and "лити" in story._grave.get_prompt(),"separate visible ring placed before prayer")
	_look(story._memorial_ring.global_position)
	await _tick(16)
	await _shot("04b-ring-at-candle")
	_look(story._grave.global_position+Vector3.UP*.77)
	await _tick(12)
	await _tap_world()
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
	var arrivals:Array[int] = []
	for attempt in retries+1:
		var gate_info:Dictionary = cemetery.day2_breach_info()
		arrivals.append(int(gate_info.id))
		_check(_physical_gap(gate_info) and not _physical_gap(cemetery.day2_breach_info(1-int(gate_info.id))),"one real traversable breach and one closed panel: "+str(gate_info.label))
		if not await _exit_graves(gate_info): return _fail_end("move to actual breach "+str(gate_info))
		var first_turn := retries == 0 and is_zero_approx(avoid_scare_view)
		var station := int(gate_info.station)
		var path_x:Callable = cemetery.west_track if int(gate_info.side)<0 else cemetery._woodline
		while station > cemetery.JUNCTION:
			station -= 1
			if not await _walk(station,float(path_x.call(station))): return _fail_end("escape lane "+str(station))
			if story._behind_sound:
				if first_turn:
					_look(story._reveal_point+Vector3.UP)
					await _tick(14)
					_check(story._angels.size()==3,"real first backwards look reveals three statues")
					await _shot("06-angels")
					if story._angels.size()==3:
						var pos:Vector3=story._angels[1].node.global_position
						await _tick(36)
						_check(pos.distance_to(story._angels[1].node.global_position)<.01,"observed stone does not slide")
					break
				if GameState.day2_stage==S.CHASE:
					if not is_zero_approx(avoid_scare_view):
						_check(not story._scare_shown and story._angels.size()==3,"pursuit starts without a forward flash or backwards look")
					break
		if attempt < retries:
			await _flow_until(S.SEARCH,2400)
			if GameState.day2_stage != S.SEARCH: return _fail_end("unseen statues did not catch capsule")
			_check(GameState.day2_retry==attempt+1 and GameState.day2_ring_placed and story._memorial_ring.visible,"caught: appeared by grave; ring and prayer retained")
			var retry_gap: Dictionary = cemetery.day2_breach_info()
			_check(retry_gap.id == gate_info.id and _physical_gap(retry_gap) and not _physical_gap(cemetery.day2_breach_info(1-int(retry_gap.id))),"same physical opening remains on retry")
			continue
		for d in range(station,cement_junction()-1,-1):
			if not await _walk(d,float(path_x.call(d))): return _fail_end("return lane blocked "+str(d))
		for d in range(cement_junction()-1,cemetery.GATE-4,-1):
			var sidefloat:=float(gate_info.side)
			if not await _walk(d,sidefloat*maxf(0.,(d-cemetery.JUNCTION+3)*.78)): return _fail_end("join main trail "+str(d))
	if retries > 0:
		_check(arrivals.size() == retries + 1 and arrivals.count(arrivals[0]) == arrivals.size(),"consecutive catches preserve the real escape route")
	if GameState.day2_stage!=S.YARD_SAFE: return _fail_end("actual crossing of yard gate")
	_check(not story._mic.active and not GameState.churchyard_latched and story._angels.size()==3,"threshold immediately stops chase but keeps three observers")
	await _evening_route()


func _physical_gap(desc:Dictionary) -> bool:
	var inpos:Vector3=cemetery.to_global(cemetery._point(desc.station,desc.side*16.8))+Vector3.UP*.99
	var outpos:Vector3=cemetery.to_global(cemetery._point(desc.station,desc.side*19.15))+Vector3.UP*.99
	var obstacle:=player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(inpos,outpos,1,[player.get_rid()]))
	return obstacle.is_empty()


func _exit_graves(desc:Dictionary) -> bool:
	if not await _walk(49,0.): return false
	if not await _walk(float(desc.station),0.): return false
	for x in range(1,21):
		if not await _walk(float(desc.station),float(x)*float(desc.side)): return false
	return GameState.day2_stage==S.ESCAPED


func cement_junction()->int: return int(cemetery.JUNCTION)


func _evening_route() -> void:
	var rail:=get_tree().get_first_node_in_group("church_railings")
	_check(not rail.is_gate_settled(&"Churchyard",true),"rear gate not already shut")
	# Two discreet waypoints put the bolt and the retained angels in the same frame.
	if retries>0:
		await _early_rejection()
	await _walk_world(Vector3(-14.,-.19,-28.15))
	_look(story._gate_target.global_position+Vector3.UP*.22)
	await _tick(18)
	await _shot("07-watchers-gate")
	await _tap_world()
	await _flow_until(S.LATCHED,260)
	if not GameState.churchyard_latched or not rail.is_gate_settled(&"Churchyard",true): return _fail_end("rear gate not latched by real E")
	var courtyard: Array[Vector3] = [Vector3(-14.,-.19,-24.),Vector3(-14.,-.19,-21.),Vector3(-13.2,-.19,-16.),Vector3(-12.4,-.19,-12.),Vector3(-12.4,-.19,-8.),Vector3(-12.4,-.19,-4.),Vector3(-12.4,-.19,0.),Vector3(-12.4,-.19,4.),Vector3(-12.4,-.19,8.),Vector3(-12.4,-.19,12.),Vector3(-8.,-.19,14.),Vector3(-4.,-.18,14.),Vector3(0.,-.05,13.5)]
	for wp in courtyard:
		if not await _walk_world(wp): return _fail_end("walk to the church "+str(wp))
	var entry:Node3D=world.get_node("%Здание/Structure/Doors/MainDoor")
	if not entry.is_open:
		_look(entry.global_position+Vector3.UP*1.2)
		await _tick(7)
		await _tap_world()
		await _tick(55)
	if not await _walk_world(Vector3(0.,.11,8.5)):return _fail_end("open and physically enter church")
	await _bath_until(B.DIRTY_HANDS,600)
	var e:Node=story._evening
	_check(GameState.day2_stage==S.COMPLETE and GameState.day2_bath==B.DIRTY_HANDS and not GameState.needs_wash(),"church shows sooty hands; cannot skip kitchen")
	_check(is_instance_valid(e.tap) and is_instance_valid(e.wrong_basin) and not e.portal_allows(false),"sauna cannot skip actual kitchen tap")
	await _rooms(e)


func _early_rejection()->void:
	var e:Node=story._evening
	# Really walk beyond the gate, into the church and back before latching.
	# Neither the Area3D nor an early bath/bed action may advance the stage.
	var lane:Array[Vector3]=[Vector3(-14.,-.18,-23.),Vector3(-12.4,-.18,-13.),Vector3(-12.4,-.18,-1.),Vector3(-12.4,-.18,12.),Vector3(-7.,-.18,14.),Vector3(-1.,-.18,14.),Vector3(0.,-.05,13.4)]
	for pt in lane:
		if not await _walk_world(pt):return _fail_end("early church alternate")
	var door:Node3D=world.get_node("%Здание/Structure/Doors/MainDoor")
	if not door.is_open:
		if not await _target_e(door,Vector3.UP*1.10): return _fail_end("early temple door")
		await _tick(45)
	if not await _walk_world(Vector3(0.,.10,8.5)): return _fail_end("early church Area3D")
	await _tick(15)
	_check(GameState.day2_stage==S.YARD_SAFE and not GameState.churchyard_latched and not GameState.needs_wash(),"early entry does not secure gate or start soot")
	var bed:=world.get_node("Жилое крыло/Спальня/Кровать")
	var porch:=world.get_node("Двор/Сруб/Крыльцо/Вход в баню")
	_check(not bed.can_sleep() and not porch.get_prompt().contains("Войти в баню") and not e.portal_allows(false),"bed and sauna show reason, not a false actionable prompt")
	lane.reverse()
	for pt in lane:
		if not await _walk_world(pt):return _fail_end("return to close gate")


func _bath_until(step:int,limit:=1100)->void:
	for i in limit:
		if GameState.day2_bath==step and not player.is_fading and (not story._locked or step==B.CHOICE): return
		if player._hint_manual:
			var text:String=player.hint_label.text
			var capture := ""
			if text.contains("такие грязные"): capture="08-dirty-hands"
			elif text.contains("Тише, тише"): capture="11-grin"
			elif text.contains("Папа! Ты наконец-то вернулся!"): capture="12-daughter"
			if capture!="" and not _illustrated.has(capture):
				_illustrated[capture]=true
				await _tick(16)
				await _shot(capture)
			await _press(KEY_ENTER)
		else: await _tick()
	print("DAY2 stalled bath target=",step," actual=",GameState.day2_bath," locked=",story._locked)


var _illustrated:Dictionary={}

func _tap_world(hold:=0)->void:
	await _key_input(KEY_E,true)
	await _tick(maxi(3,hold))
	await _key_input(KEY_E,false)
	await _tick(3)


func _key_input(key:int,down:bool)->void:
	if _mcp:
		var response:Dictionary=await _mcp._send("input.simulate",{"events":[{"event_type":"key","event_data":{"keycode":key,"physical_keycode":key,"pressed":down}}],"summary":true})
		if not response.get("success",false): _check(false,"MCP input "+str(response))
		inputs+=1
	else:
		var ev:=InputEventKey.new();ev.keycode=key;ev.physical_keycode=key;ev.pressed=down;Input.parse_input_event(ev)
		await _tick(1)


func _rooms(e:Node)->void:
	_check(e.sink.has_node("Cross") and e.sink.get_node("Cross").global_position.distance_to(e.tap.global_position)<.4,"dry tap fitted to real wheel")
	var doors:=world.get_node("%Здание/Structure/Doors")
	if not await _open_at(doors.get_node("WingDoor"),Vector3(4.55,.08,1.50)):return _fail_end("door to living wing")
	if not await _open_at(doors.get_node("KitchenDoor"),Vector3(7.72,.08,0.)):return _fail_end("door to kitchen")
	if not await _nav(Vector3(10.68,.07,-1.46)):return _fail_end("walking to kitchen sink")
	if not await _target_e(e.tap,Vector3.UP*.17):return _fail_end("dry kitchen valve real target")
	await _bath_until(B.DRY_TAP,500)
	_check(GameState.needs_wash() and GameState.day2_bath==B.DRY_TAP,"only dry tap enables bath")
	if not await _open_at(doors.get_node("EastExitDoor"),Vector3(7.48,.06,1.66)):return _fail_end("east exterior door")
	if not await _nav(Vector3(7.5,-.14,4.41)):return _fail_end("out the east side")
	var outer:Node3D=world.get_node("Двор/Сруб/Крыльцо/Вход в баню")
	if not await _nav(Vector3(14.96,-.14,4.35)):return _fail_end("clear east wall")
	if not await _nav(Vector3(16.65,-.14,-9.4)):return _fail_end("east courtyard corridor")
	if not await _nav(Vector3(12.00,-.12,-18.05)):return _fail_end("sauna's porch")
	_look(e.FENCE_LOOK)
	await _tick(35)
	var cam:=get_viewport().get_camera_3d()
	var visible_outside:=0
	for item in story._angels:
		var aim:Vector3=item.node.global_position+Vector3.UP*1.28
		if not cam.is_position_in_frustum(aim) or aim.x<=24.:continue
		var hit:=player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position,aim,1,[player.get_rid()]))
		if hit.is_empty() or str(hit.collider.get_path()).contains("Ограда"):visible_outside+=1
	_check(visible_outside>=2,"side of bath: visible through east rails, not hidden by cabin wall")
	await _shot("08b-watchers-bath")
	if not await _target_e(outer,Vector3(.18,.16,.0)):return _fail_end("sauna outer handle")
	await _bath_until(B.INSIDE,420)
	var sauna:Node3D=e.sauna
	if not await _target_e(sauna.get_node("SaunaExitPortal"),Vector3.ZERO):return _fail_end("latch inside bath")
	await _bath_until(B.LOCKED,460)
	var wash:=sauna.get_node("WashInteract") as Node3D
	var coat:=sauna.get_node("UndressInteract") as Node3D
	var seat:=sauna.get_node("RelaxInteract") as Node3D
	if not await _nav(sauna.to_global(Vector3(1.58,.18,-.20))):return _fail_end("walk to wash area")
	if not await _target_e(wash,Vector3.ZERO,110):return _fail_end("wash hold")
	await _bath_until(B.CLEAN_HANDS,440)
	if not await _nav(sauna.to_global(Vector3(-1.30,.17,.46))):return _fail_end("walk to clothes hook")
	if not await _target_e(coat,Vector3.ZERO):return _fail_end("hang garment")
	await _bath_until(B.UNDRESSED,300)
	if not await _target_e(seat,Vector3.ZERO):return _fail_end("sit on wooden bench")
	await _bath_until(B.SEATED,360)
	_check(e._seated and not player.can_move and player._look_enabled,"sitting locks legs, not free look")
	await _tap_world()
	await _bath_until(B.FIRST_LADLE,420)
	await _tick(90)
	_check(GameState.day2_bath==B.FIRST_LADLE and e._seated,"one ladle cannot start second without another press")
	await _press(KEY_ESCAPE)
	await _tick(7)
	var pause:=world.get_node("Системы/Пауза")
	_check(get_tree().paused and pause.visible and GameState.day2_bath==B.FIRST_LADLE,"real pause menu between ladles preserves seat and story")
	if get_tree().paused:
		await _press(KEY_ESCAPE)
		await _tick(7)
	_check(not get_tree().paused and e._seated and player._look_enabled and not player.can_move,"resume returns to seated look, not a second pour")
	await _tap_world()
	await _bath_until(B.SECOND_LADLE,460)
	await _tick(58)
	if not await _nav(sauna.to_global(Vector3(1.52,.16,-.23))):return _fail_end("stand and walk to shower")
	if not await _target_e(wash,Vector3.ZERO,110):return _fail_end("start shower")
	var faith:int=GameState.faith
	var temptation:int=GameState.temptation
	await _bath_until(B.CHOICE,2500)
	for f in 90:
		if is_instance_valid(e.choice):break
		await _tick()
	if not is_instance_valid(e.choice):return _fail_end("shower, Demoness, daughter and agreement prompt")
	await _press(KEY_ESCAPE)
	await _tick(5)
	_check(is_instance_valid(e.choice) and GameState.day2_bath==B.CHOICE and GameState.bath_answer==GameState.BathAnswer.UNSET and GameState.faith==faith and GameState.temptation==temptation,"Escape keeps the mandatory pact open without choosing or scoring")
	var btn:=_button(e.choice, "Думаю, я согласен. Что мне нужно делать?" if accepted else "Оставь меня в покое, чёрт!")
	if not btn:return _fail_end("expected choice button")
	await _click(btn)
	await _bath_until(B.ANSWERED,420)
	_check(GameState.bath_answer==(GameState.BathAnswer.ACCEPT if accepted else GameState.BathAnswer.REFUSE) and not GameState.washed_night_two and not world.get_node("Жилое крыло/Спальня/Кровать").can_sleep(),"decision stored separately; sleep remains locked")
	_check(GameState.faith==faith+int(not accepted) and GameState.temptation==temptation+int(accepted),"decision awarded exactly one point")
	_check(story._angels.is_empty(),"watchers gone after promise, not before")
	e._choose(accepted)
	_check(GameState.faith==faith+int(not accepted) and GameState.temptation==temptation+int(accepted),"repeated input cannot double-score")
	if not await _nav(sauna.to_global(Vector3(-1.28,.17,.47))):return _fail_end("walk back to coat")
	if not await _target_e(coat,Vector3.ZERO):return _fail_end("dress again")
	await _bath_until(B.DRESSED,350)
	if not await _nav(sauna.to_global(Vector3(-.15,.17,1.13))):return _fail_end("door inside")
	if not await _target_e(sauna.get_node("SaunaExitPortal"),Vector3.ZERO):return _fail_end("unlock door and leave")
	await _bath_until(B.LEFT,420)
	_check(GameState.washed_night_two and GameState.churchyard_latched,"bath complete only after dressed exit, rear gate remains shut")
	await _tick(72)
	var porch_cam:=get_viewport().get_camera_3d()
	_check(story._angels.is_empty() and porch_cam.is_position_in_frustum(e.FENCE_LOOK),"empty east railing framed again after bath")
	for wp in [Vector3(16.65,-.14,-9.4),Vector3(14.96,-.14,4.35),Vector3(7.5,-.14,4.41),Vector3(7.52,.08,1.60)]:
		if not await _nav(wp):return _fail_end("return toward bedroom "+str(wp))
	if not await _open_at(world.get_node("Жилое крыло/Вход в спальню/Дверь"),Vector3(7.62,.05,-5.55)):return _fail_end("bedroom door")
	var bed:Node3D=world.get_node("Жилое крыло/Спальня/Кровать")
	if not await _nav(Vector3(12.14,.05,-4.43)):return _fail_end("bedroom approach")
	if not standalone:
		_check(bed.can_sleep(),"campaign reached physical bed after drying, dressing and leaving")
		return
	if not await _target_e(bed,Vector3.UP*.14):return _fail_end("use actual bed")
	var reached_festive: bool = await FestiveCampaign.wait_scene(get_tree(), FestiveCampaign.FESTIVE)
	_check(reached_festive, "actual bed opens the festive dream")
	if OS.get_cmdline_user_args().has("joint") and reached_festive:
		if not await FestiveCampaign.finish(get_tree()):
			return _fail_end("festival audience and score-neutral Day 3 wake")
		var jobs:=preload("res://tools/day3_walk.gd").new()
		jobs.standalone=false
		add_child(jobs)
		jobs.m=_mcp
		jobs.shots=frames_dir
		jobs.cinematic_recording=is_instance_valid(recorder)
		var church := get_tree().current_scene
		await jobs.run_from_world(church, church.get_node("Игрок"), OS.get_cmdline_user_args().has("old"), not OS.get_cmdline_user_args().has("reject-roof"))
		var snow:=get_tree().current_scene
		_check(not jobs.bad and is_instance_valid(snow) and snow.scene_file_path=="res://scenes/dreams/dream_3.tscn",
			"continuous pilgrimage -> festive audience -> playable Dream 3")
		jobs.queue_free()
	await _finish()


func _click(button:Button)->void:
	if _mcp:
		# The local Godot plugin resolves the real selected Control directly.
		# Avoid OS/window coordinates: the same proof runs in headless and Metal.
		await _mcp._send("input.simulate",{"events":[{"event_type":"click_node","event_data":{"node_path":str(button.get_path())}}]})
	else:button.pressed.emit()


func _target_e(node:Node3D,offset:Vector3,hold:=0)->bool:
	if not node:return false
	_look(node.global_position+offset)
	await _tick(8)
	player.raycast.force_raycast_update()
	var col=player.raycast.get_collider()
	if col!=node and (not is_instance_valid(col) or not node.is_ancestor_of(col)):
		print("DAY2 RAY expected=",node.get_path()," actual=",col.get_path() if col is Node else "null"," from=",player.global_position," to=",node.global_position+offset)
		return false
	await _tap_world(hold)
	return true


func _open_at(door:Node3D,here:Vector3)->bool:
	if not await _nav(here):return false
	if not door.is_open:
		if not await _target_e(door,Vector3.UP*1.12):return false
		await _tick(57)
	return door.is_open


func _nav(goal:Vector3)->bool:
	# Plan walking around real physical furniture using a capsule of the
	# player's radius. Only W and looking ever move the character.
	var from:=player.global_position
	var step:=.37
	var minx:=int(floor(minf(goal.x,from.x)/step))-13
	var maxx:=int(ceil(maxf(goal.x,from.x)/step))+13
	var minz:=int(floor(minf(goal.z,from.z)/step))-13
	var maxz:=int(ceil(maxf(goal.z,from.z)/step))+13
	var grid:=AStarGrid2D.new();grid.region=Rect2i(minx,minz,maxx-minx+1,maxz-minz+1)
	grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var shape:=CapsuleShape3D.new();shape.height=1.40;shape.radius=.35
	var filter:=PhysicsShapeQueryParameters3D.new();filter.shape=shape;filter.collision_mask=5;filter.exclude=[player.get_rid()]
	var space:=player.get_world_3d().direct_space_state
	for z in range(minz,maxz+1):
		for x in range(minx,maxx+1):
			filter.transform=Transform3D(Basis.IDENTITY,Vector3(x*step,goal.y+.96,z*step))
			if not space.intersect_shape(filter,1).is_empty():grid.set_point_solid(Vector2i(x,z),true)
	var start:=Vector2i(roundi(from.x/step),roundi(from.z/step))
	var end:=Vector2i(roundi(goal.x/step),roundi(goal.z/step))
	grid.set_point_solid(start,false)
	var best:PackedVector2Array
	for off in [Vector2i.ZERO,Vector2i(0,1),Vector2i(1,0),Vector2i(-1,0),Vector2i(0,-1),Vector2i(1,1),Vector2i(-1,-1)]:
		if grid.is_point_solid(end+off):continue
		best=grid.get_point_path(start,end+off)
		if best.size()>0:break
	if best.is_empty():
		print("DAY2 NAV no route ",from," -> ",goal);return false
	var way:=PackedVector2Array()
	for i in range(1,best.size()-1):
		if (best[i]-best[i-1])!=(best[i+1]-best[i]):way.append(best[i])
	way.append(best[-1])
	for point in way:
		if not await _walk_world(Vector3(point.x*step,goal.y,point.y*step)):return false
	return true


func _start_at_f1()->void:
	var boot:=Node.new();boot.name="NightTwoAcceptanceBoot"
	get_tree().root.add_child(boot)
	get_tree().current_scene=boot
	# Debug locations are lazy; load the catalogue before looking up its fixture.
	DebugMenu._ensure_debug_ui()
	var record:Dictionary={}
	for entry in DebugMenu._locations:
		if entry.get("id")=="day2_pilgrimage":record=entry;break
	if record.is_empty():return _fail_end("F1 marker is missing")
	if require_mcp:
		_mcp=preload("res://tools/tape_mcp_probe.gd").new()
		if not await _mcp.open(self): return _fail_end("official Runtime MCP unreachable")
		if not frames_dir.is_empty() and not photo_only:
			recorder=preload("res://tools/day2_evidence_capture.gd").new()
			add_child(recorder)
			recorder.start(frames_dir,Callable())
		_check(not (await _mcp.read_node(self)).is_empty(),"Runtime MCP authenticated and can inspect this scene")
		if not DebugMenu._menu_open:
			await _key_input(KEY_F1,true);await _key_input(KEY_F1,false)
		await _tick(5)
		await _mcp._send("input.simulate",{"events":[{"event_type":"send_text","event_data":{"text":record.title,"node_path":str(DebugMenu._search.get_path())}}]})
		await _tick(4)
		var located:=_button(DebugMenu._list_vbox,record.title)
		if not is_instance_valid(located):return _fail_end("F1 entry not visible")
		await _mcp._send("input.simulate",{"events":[{"event_type":"click_node","event_data":{"node_path":str(located.get_path())}}]})
	else:
		DebugMenu.toggle_menu(true)
		await DebugMenu._go_to(record)
	for i in 900:
		var cur:=get_tree().current_scene
		if cur and cur.scene_file_path=="res://main.tscn" and not DebugMenu._jump_in_progress: break
		await get_tree().process_frame
	world=get_tree().current_scene
	if not world or world.scene_file_path!="res://main.tscn":return _fail_end("F1 failed to open campaign world")
	cemetery=world.get_node("Старое кладбище");player=world.get_node("Игрок");story=cemetery.get_node("Day2CemeteryStory")
	await _tick(20)
	if _mcp and DisplayServer.get_name()!="headless":
		# First real mouse capture at the F1 destination also verifies camera input.
		var initial_angle:float=player.rotation.y
		await _mcp._send("input.simulate",{"events":[{"event_type":"mouse_motion","event_data":{"relative":{"x":8.0,"y":0.}}}]})
		await _tick(3)
		_check(not is_equal_approx(player.rotation.y,initial_angle),"MCP mouse motion reaches player camera")
	await _night_route()


func _fail_end(issue:String)->void:
	if is_instance_valid(recorder):recorder.close()
	_check(false,issue)
	print("DAY2 ABORT stage=",GameState.day2_stage," bath=",GameState.day2_bath," pos=",player.global_position if player else Vector3.ZERO)
	if standalone:get_tree().quit(1)


func _finish()->void:
	if is_instance_valid(recorder):recorder.close()
	print("DAY2 RESULT checks=",count," failures=",failures," bath_accept=",accepted," retries=",retries," mcp_inputs=",inputs)
	get_tree().quit(1 if failures else 0)
