extends Node
## Focused jobs/choices regression. It labels fixture positioning separately from real on-foot coverage.
const CHURCH:PackedScene=preload("res://main.tscn")
var standalone:=true
var w:Node
var p:Node
var d:Node
var m:RefCounted
var bad:=0
var held:=false
var full:=false
var ctx:=""
var shots:=""
var index:=0
var frame_path:="/tmp/xchurch-d3-jobs"
var proofs:Dictionary={}
var observer:Node
var cinematic_recording:=false
var recorded_lines:Dictionary={}
func _ready()->void:
	process_mode=Node.PROCESS_MODE_ALWAYS
	if standalone:run.call_deferred()

func must(condition:bool,why:String)->bool:
	if not condition:
		bad+=1;print("D3_JOB_FAIL ",ctx," ",why)
	return condition
func wait_(x:float)->void:await get_tree().create_timer(x,false).timeout
func key(code:int,down:bool)->void:
	if m:
		var result:Dictionary=await m._send("input.simulate",{"events":[{"event_type":"key","event_data":{"keycode":code,"physical_keycode":code,"pressed":down}}],"summary":true})
		must(bool(result.get("success",false)),"runtime MCP key dispatch")
	else:
		var e:=InputEventKey.new();e.keycode=code;e.physical_keycode=code;e.pressed=down;Input.parse_input_event(e)
	await get_tree().physics_frame
func tap(code:=KEY_E)->void:
	await key(code,true);await get_tree().physics_frame;await key(code,false);await get_tree().physics_frame
func photo(n:String)->void:
	if not m or shots.is_empty() or DisplayServer.get_name()=="headless":return
	await get_tree().process_frame
	var image:Image=await m.screenshot()
	if image: image.save_jpg(shots+"/"+n+".jpg",.91)
	else:must(false,"missing frame "+n)

func run()->void:
	var args:=OS.get_cmdline_user_args()
	get_tree().current_scene=null
	if args.has("mcp"):
		await wait_(.25)
		m=preload("res://tools/tape_mcp_probe.gd").new()
		if not await m.open(self) or (await m.read_node(self)).is_empty():
			print("D3_JOBS_MCP_BLOCKED");get_tree().quit(2);return
		print("D3_JOBS_REAL_MCP")
		shots=frame_path;DirAccess.make_dir_recursive_absolute(shots)
	cinematic_recording=args.has("gallery") and not OS.get_environment("GODOT_QA_OUTPUT").is_empty()
	if cinematic_recording:
		shots=OS.get_environment("GODOT_QA_OUTPUT").path_join("media")
		DirAccess.make_dir_recursive_absolute(shots)
		observer=preload("res://tools/day2_evidence_capture.gd").new();add_child(observer)
		observer.start(shots,func():return ctx)
	full=args.has("full")
	if args.has("rebuild"):
		await rebuild_probe()
		print("D3_REBUILD_RESULT errors=",bad)
		get_tree().quit(1 if bad else 0);return
	var order_set=["cwd","cdw","wcd","wdc","dcw","dwc"]
	for arg in args:
		if arg.begins_with("order="):order_set=[arg.get_slice("=",1)]
		if arg.begins_with("variant="):index=clampi(int(arg.get_slice("=",1)),0,5)
	for order:String in order_set:
		ctx=order
		await prepare(index)
		if not must(d and d._boot and is_instance_valid(d.wood_job) and is_instance_valid(d.tree_job) and is_instance_valid(d.visit),"missing live instances"):
			break
		print("D3_JOB_WORLD ",ctx," notes=",d.notes.global_position," tree=",d.tree_job.global_position," registry=", d.candles.groups.keys()," gate=",d.rail.name if d.rail else "<missing>"," way=",d.door.name if d.door else "<missing>")
		if args.has("boot"):await photo("00_world");break
		if index==1:
			await note(false);await note(false)
			must(d.data.get("white_read",false) and not d.data.get("red_read",false),"red letter still on desk, entirely ignored")
		else:
			await note(index%2==0);await note(index%2!=0);await note(index%2==0)
			must(d.data.get("white_read",false) and d.data.get("red_read",false) and not d.data.get("door_stably_open",false),"notes independent and reversible")
		for char_ in order:
			match char_:
				"c":await clean()
				"w":await wood()
				"d":await decorate()
		if not must(d._three_done() and not GameState.roof_work_open() and GameState.daylight_progress()==.75 and is_instance_valid(d.speaker),"three complete, quarter reserved, one witness"):break
		d._news_target.interact(p);await wait_(.13)
		for i in 7:
			if not d._news_busy:break
			await tap();await wait_(.15)
		must(GameState.roof_work_open() and GameState.current_tasks.size()==4 and GameState.daylight_progress()==.75,"news opens fourth task without loss of light")
		print("D3_JOB_ORDER ",ctx," ok=",(bad==0)," deliverer=",d.speaker.name," daylight=",GameState.daylight_progress())
		if full:await late()
		if is_instance_valid(w):w.queue_free()
		if get_tree().current_scene and get_tree().current_scene.scene_file_path!="res://main.tscn":get_tree().current_scene.queue_free()
		await get_tree().process_frame;await get_tree().process_frame;index+=1
		if bad>0:break
	if observer:observer.close()
	print("D3_JOBS_RESULT n=",index," failures=",bad);get_tree().quit(0 if bad==0 else 1)

func frame_toward(target:Vector3)->void:
	var rel:Vector3=p.head.global_position.direction_to(target)
	p.rotation.y=atan2(-rel.x,-rel.z)
	p.head.rotation=Vector3(asin(clampf(rel.y,-1.,1.)),0,0)
func prepare(i:int)->void:
	GameState.reset_game()
	GameState.bath_answer=GameState.BathAnswer.REFUSE if i%2 and not OS.get_cmdline_user_args().has("bath-agrees") else GameState.BathAnswer.ACCEPT
	GameState.red_room_answer=GameState.RedRoomAnswer.TRUST_ANGEL if i%2 else GameState.RedRoomAnswer.TRUST_DEMON
	GameState.has_entered_church=true;GameState.day=3;GameState.phase=GameState.Phase.DAY;GameState._load_tasks_for_day(3);GameState.skip_day_spawn=true
	w=CHURCH.instantiate();get_tree().root.add_child(w);get_tree().current_scene=w
	p=w.get_node("Игрок");d=w.get_node("Третьи сутки")
	await wait_(.35)

func note(red:bool)->void:
	var target:Node=d.notes.get_node("ReadRed" if red else "ReadWhite")
	target.interact(p)
	if not must(d._reading and d._sheet and d._sheet.is_open,"independent sheet opens"):return
	await wait_(.3)
	await photo("note_red" if red else "note_white")
	d._sheet.close();await wait_(.23)
	must(not d._reading and p.can_move,"note releases input")
func clean()->void:
	for node:Node in d.wood_job.litter:
		var t:Node=node.get_node("PickUp")
		must(t.requires_hold() and not t.get_prompt().is_empty(),"delivery hold interaction")
		t.hold_interact();t.hold_interact()
	must(d.data.litter.size()==4 and GameState.current_tasks.clean_yard and d.data.gate_cleared,"clean count + snow")
func wood()->void:
	var yard:Node=d.wood_job
	yard.get_node("Axe").interact(p)
	for i in 4:
		var log_:Node=yard.get_node("Log%d"%(i+1));var t:Node=yard.get_node("ChopBlock")
		log_.interact(p)
		must(is_instance_valid(p.held_item),"picked log "+str(i))
		t.interact(p)
		if i < 3:
			var next_log: Node = yard.get_node("Log%d" % (i + 2))
			must(next_log.get_prompt().is_empty(), "occupied block rejects another log")
			next_log.interact(p)
			must(p.held_item == null, "rejected log cannot fill hands")
		t.interact(p)
		await wait_(.51)
		must(not is_instance_valid(p.held_item) and d.data.split.size()==i+1,"one split one increment")
	must(GameState.current_tasks.chop_wood,"chop done")
func place_fixture_at_hook(fir:Node3D,hook:Node3D)->void:
	var at:Vector3=hook.position;at.y=0.;var seat:=fir.global_position+at.normalized()*1.52;seat.y=.045
	p.global_position=seat;p.velocity=Vector3.ZERO
func decorate()->void:
	var fir:Node=d.tree_job
	p.global_position=fir.global_position+Vector3(.9,0,.6);p.velocity=Vector3.ZERO
	var t:Node=fir.get_node("ToyCarton")
	t.interact(p)
	must(p.has_scripted_hands() and not p.hands_available(), "a tree ornament claims the shared hands")
	var extra := Node3D.new()
	must(not p.hold_item(extra), "a normal pickup cannot displace the ornament")
	extra.free()
	t.interact(p);must(fir.carried==-1 and d.data.toys.is_empty() and p.hands_available(),"return to box and release hands")
	for i in [5,1,4,0,3,2]:
		t.interact(p)
		if i==1:
			var loaded:int=fir.carried;var previous_ring:Dictionary=d.data.toys.duplicate()
			var occupied:=fir.get_node("Branch5");place_fixture_at_hook(fir,occupied);occupied.interact(p)
			must(fir.carried==loaded and d.data.toys==previous_ring,"occupied branch rejects second toy")
		var branch:=fir.get_node("Branch%d"%i);place_fixture_at_hook(fir,branch);branch.interact(p)
		if i==5:
			fir.get_node("Branch5").interact(p);must(fir.carried==0,"remove same ornament");fir.get_node("Branch5").interact(p)
		must(fir.carried==-1,"hung ornament")
	must(d.data.toys.size()==6,"six distinct toys")
	fir.get_node("WireReel").interact(p)
	place_fixture_at_hook(fir,fir.get_node("GarlandTier0"));fir.get_node("GarlandTier0").interact(p)
	if index==0 and full:
		await pause_probe("wire")
		must(fir.wiring and int(d.data.wire)==1,"E/ESC cannot restart wired span")
	place_fixture_at_hook(fir,fir.get_node("GarlandTier1"));fir.get_node("GarlandTier1").interact(p)
	p.global_position+=Vector3(5,0,2);await wait_(.1)
	must(fir.wiring and d.data.wire == 2 and p.has_scripted_hands(), "walking away preserves the clipped tiers and keeps the reel in hand")
	var anchor: Vector3 = fir.holders[1]
	# Force the old radius clamp to activate: second snap point is only 0.69m out.
	_check_cord(fir, anchor, Vector3(-anchor.x, 1.24, -anchor.z) * 2.0)
	p.global_position=fir.global_position+Vector3(.9,0,.6)
	await wait_(.1)
	for j in range(2, fir.SPANS):
		var tier := fir.get_node("GarlandTier%d" % j) as Node3D
		if not must(is_instance_valid(tier), "garland tier exists"): return
		place_fixture_at_hook(fir, tier)
		tier.interact(p)
	await wait_(1.56)
	must(GameState.current_tasks.decorate_tree and d.data.tree_done and fir._light.light_energy>.65 and p.hands_available(),"plug, warm lighting and hands released")
func _check_cord(fir: Node, anchor: Vector3, hand: Vector3) -> void:
	fir._update_loose_cord(anchor, hand)
	var tip := anchor
	var ok := true
	for span: MeshInstance3D in fir._loose_segments:
		var start := span.position - span.basis.y * 0.5
		ok = ok and span.visible and start.is_equal_approx(tip) and span.basis.y.length() < 1.0
		tip = span.position + span.basis.y * 0.5
	must(ok and tip.is_equal_approx(hand), "loose cord fits every segment including sub-0.84m anchor and hand")
func grab_world(world_:Node, player_:Node)->void:
	w=world_;p=player_;d=w.get_node("Третьи сутки")
func jobs(order:String,read_red:bool)->void:
	await note(false)
	if read_red:await note(true)
	for act:String in order:
		match act:
			"c":await clean()
			"w":await wood()
			"d":await decorate()
	must(d._three_done() and not GameState.roof_work_open(),"no early scaffold")
	d._news_target.interact(p);await lines_until(func():return not d._news_busy, 8.)
	must(GameState.roof_work_open(),"cross unlocked by a real speaker")
## The actual Esc binding and the menu are exercised. Physics frames advance
## the QA observer only; game timers and authored animation must stay frozen.
func pause_probe(point:String)->void:
	var before_mouse:=Input.mouse_mode
	await tap(KEY_ESCAPE)
	if not must(get_tree().paused,"ESC really paused at "+point):return
	var feet:Vector3=p.global_position
	var eye_angle:Vector3=p.head.rotation
	var visible_chars:int=p.hint_label.visible_characters
	var wire_before:int=d.data.get("wire",0)
	var cover_before:float=d.visit._eyes.amount if is_instance_valid(d.visit._eyes) else 0.
	var probe_e:=Input.is_action_pressed("interact")
	await key(KEY_E,true)
	for i in 19:await get_tree().physics_frame
	await key(KEY_E,false)
	must(p.global_position.is_equal_approx(feet) and p.head.rotation.is_equal_approx(eye_angle) and p.hint_label.visible_characters==visible_chars and wire_before==int(d.data.get("wire",0)),"pause freezes actor, camera, letters and garland at "+point)
	if is_instance_valid(d.visit._eyes):must(is_equal_approx(cover_before,d.visit._eyes.amount),"paused fingers stay put")
	await tap(KEY_ESCAPE)
	must(not get_tree().paused and not probe_e and Input.mouse_mode==before_mouse,"pause and held E release restore controls at "+point)
func lines_until(test:Callable,deadline_sec:float,wants:=false)->void:
	var elapsed:=0.
	while not test.call() and elapsed<deadline_sec:
		if is_instance_valid(d.visit._choice):
			var buttons=d.visit._choice.find_children("*","Button",true,false)
			if buttons.size()>=2:
				if m:
					await m._send("input.simulate",{"events":[{"event_type":"click_node","event_data":{"node_path":str(buttons[int(wants)].get_path())}}]})
				else:buttons[int(wants)].pressed.emit()
		elif p._hint_manual:
			if cinematic_recording and not recorded_lines.has(p._hint_full_text):
				recorded_lines[p._hint_full_text]=true
				await wait_(clampf(float(p._hint_full_text.length())*.026,.8,2.4))
			if is_instance_valid(d.visit.actress):
				var shot:=""
				var text:String=p._hint_full_text
				if text.begins_with("Я же сказал") or text.begins_with("Ты?!"):
					shot="roof_face"
					if not proofs.has(shot):
						var eyes:Vector3=d.visit.actress.finale_world_eyes()
						var cam:Camera3D=p.get_node("Camera3D");var screen:=get_viewport().get_visible_rect()
						var visible_eyes:=cam.unproject_position(eyes)
						var visible_top:=cam.unproject_position(d.visit.actress.global_position+Vector3.UP*1.89)
						var foot:Vector3=d.visit.actress.global_position
						var ray:Dictionary=p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(foot+Vector3.UP*.16,foot+Vector3.DOWN*.35,1,[p.get_rid()]))
						must(not cam.is_position_behind(eyes) and screen.has_point(visible_eyes) and visible_top.y>screen.size.y*.025,"face and headroom actually in camera")
						must(not ray.is_empty() and ray.normal.y>.65 and absf(ray.position.y-foot.y)<.19,"feet touch real beam")
						print("D3_CAMERA_FRAME viewport=",screen.size," eyes=",visible_eyes," horns=",visible_top," beam=",ray.get("position")," feet=",foot)
				elif text.begins_with("Я покажу тебе") or text.begins_with("Как знаешь"):shot="roof_answer_"+str(wants)
				elif text.begins_with("Ты всё-таки") or text.begins_with("А говорил"):shot="nave_praise"
				if not shot.is_empty() and not proofs.has(shot):proofs[shot]=true;await photo(shot)
			await tap()
		await wait_(.13);elapsed+=.13
	must(test.call(),"dialog/cinematic stalled at "+str(p._hint_full_text))
func repair(accept:bool)->void:
	var cross:Node=w.find_child("CrossRepairInteract",true,false)
	if not must(cross and not cross._staging_choice,"roof interactable"):return
	var oldscore:=Vector2i(GameState.temptation,GameState.faith)
	cross.interact(p)
	for i in 3:
		var age:=0.
		while (cross._progress<.43 or cross._progress>.57 or cross._attempt_sweep==cross._sweep) and age<4.:
			await get_tree().physics_frame;age+=get_physics_process_delta_time()
		if not must(age<4.,"reachable sweet spot"):return
		cross.interact(p);cross.interact(p)
	must(d.data.get("cross_straight",false) and not GameState.all_tasks_done(),"cross straight before reward/dialog")
	await wait_(1.08)
	must(not p.status_label.visible and not p.crosshair.visible,"gameplay HUD hidden while hands cover eyes")
	await photo("roof_palms_"+str(accept))
	if index==0 and full:await pause_probe("roof")
	await lines_until(func():return not d.visit.locked,55.,accept)
	must(d.data.get("roof_answer","")==("curious" if accept else "refuse") and GameState.all_tasks_done() and GameState.phase==GameState.Phase.DAY,"branch exact, evening cannot begin on roof")
	must(Vector2i(GameState.temptation,GameState.faith)==oldscore+Vector2i(int(accept),int(not accept)),"one score update")
	must(p.can_move and p._look_enabled and not p._interaction_hidden and p.get_node("Camera3D").current,"restored input + camera")
# The candle target enforces physical reach. Fixture tests position the
# actor for each hold; day3_walk.gd validates the real walking and ray controls.
func _hold_candle(target: Node3D) -> void:
	var previous: Vector3 = p.global_position
	var near: Vector3 = target.global_position
	p.global_position = Vector3(near.x, previous.y, near.z)
	p.velocity = Vector3.ZERO
	if must(not target.get_prompt().is_empty(), "reachable candle hold"):
		target.hold_interact()
	p.global_position = previous

func night_setup(full_alt:bool,leave_one:bool=false)->void:
	if full_alt and not d.data.get("red_read",false):await note(true)
	d.door.set_open_immediate(false);d.door.interact();await wait_(.25);d.door.interact();await wait_(.12)
	must(not d.data.get("door_stably_open",false),"brief opening does not count")
	if full_alt:
		d.door.interact();await wait_(1.24)
		must(d.data.get("door_stably_open",false),"stable opening")
		var cs:Node=d.candles;var n:int=cs.targets.size()
		for i in n-1:_hold_candle(cs.targets[i])
		must(cs.r.out.size()==n-1 and not cs.extinguished(),"one last lit wick")
		if not leave_one:
			_hold_candle(cs.targets[n-1]);must(cs.extinguished(),"all wicks out")
			_hold_candle(cs.targets[0]);must(not cs.extinguished(),"relight cancels request")
			_hold_candle(cs.targets[0]);must(cs.extinguished(),"snuff again")
func clock_out()->void:
	var altar_gate:Node=w.get_node("%Аналой")
	print("D3_CLOCKOUT pending=",altar_gate.has_pending_confessions()," phase=",GameState.phase," end prompt=",d._end_prompt()," p=",p.global_position)
	if not must(not d._end_target.get_prompt().is_empty(),"desk offers end day"):return
	var white:Node=d.notes.get_node("ReadWhite")
	if not must(white.get_prompt()=="[E] Закончить день","white note offers end day"):return
	white.interact(p);await wait_(2.15)
	must(GameState.phase==GameState.Phase.NIGHT,"explicit physical end day")
func open_gates(reverse_order:bool)->void:
	var first:Node=d.setroot.get_node("WorkGate"+("Churchyard" if reverse_order else "Main"))
	var second:Node=d.setroot.get_node("WorkGate"+("Main" if reverse_order else "Churchyard"))
	first.hold_interact();await wait_(1.81)
	must(not d.data.get("both_gates",false) and not d.data.get("praised",false),"one gate insufficient")
	second.hold_interact();await wait_(1.81)
	must(d.data.get("both_gates",false) and not d.data.get("praised",false),"both physical barriers clear; no praise in yard")
	first.hold_interact();await wait_(1.81)
	must(not d.data.get("both_gates",false) and not is_instance_valid(d.visit.actress),"closing one revokes invitation")
	first.hold_interact();await wait_(1.81)
	must(d.data.get("both_gates",false) and is_instance_valid(d.visit.actress),"both re-opened")
func arrival_alt()->void:
	if cinematic_recording:
		p.global_position=Vector3(.25,.14,12.34)
		await wait_(.22)
		if is_instance_valid(d.visit.actress):frame_toward(d.visit.actress.global_position+Vector3.UP*1.32)
		await photo("nave_threshold")
	p.global_position=Vector3(-1.1,.11,8.92);p.velocity=Vector3.ZERO
	if is_instance_valid(d.visit.actress):frame_toward(d.visit.actress.global_position+Vector3.UP*1.35)
	await wait_(.67)
	await lines_until(func():return d.data.get("praised",false),24.)
	must(not is_instance_valid(d.visit.actress) and not d.visit.locked and p.can_move,"praise once, returns controls")
	if cinematic_recording:await photo("nave_empty")
	await bed_to_dream()

func bed_to_dream()->void:
	var bed:Node=w.find_child("Кровать",true,false)
	if not bed or not bed.has_method("can_sleep"):
		for option in w.find_children("*","CSGBox3D",true,false):
			if option.get_script()==preload("res://scenes/living_wing/bed.gd"):bed=option;break
	if not must(bed and bed.can_sleep(),"real bed now permitted"):return
	print("D3_BED_REAL ",bed.get_path());bed.interact()
	var arrived := await preload("res://tools/festive_campaign_driver.gd").wait_scene(get_tree(), "res://scenes/dreams/dream_3.tscn")
	must(arrived and GameState.day==3,"bed leads to Snow Road, no day skip")
func late()->void:
	var verdict:bool=index in [0,3,4]
	p.global_position=Vector3(0,18.37,3.76);p.velocity=Vector3.ZERO;await wait_(.12)
	if cinematic_recording:
		var cross:Node3D=w.find_child("CrossRepairInteract",true,false)
		frame_toward(cross.global_position)
		await photo("roof_approach")
	await repair(verdict)
	if bad>0:return
	var old_answer:int=GameState.red_room_answer
	p.global_position=Vector3(7.5,.10,1.7);await wait_(2.4)
	if not must(GameState.phase==GameState.Phase.EVENING,"return triggers evening"):return
	var leave_one:bool=index==3
	var alternative:bool=index!=1 and not leave_one
	await night_setup(alternative or leave_one,leave_one)
	p.global_position=d.notes.global_position+Vector3(0,.0,.65)
	await clock_out()
	must(not w.has_node("Дни/День 3/Ночь/Финал"),"legacy night encounter is absent")
	must(d.data.get("route","")==("gates" if alternative else "sleep"),"selected correct night route")
	if alternative:
		var bed:Node=w.get_node("Жилое крыло/Спальня/Кровать")
		must(bed.can_sleep(),"unfinished gate requests do not block bedtime")
		p.global_position=Vector3(.2,-.1,19.);p.velocity=Vector3.ZERO
		await open_gates(index%3==0)
		must(not bed.can_sleep(),"a completed invitation cannot skip praise")
		if index==4:
			var target:Node=d.candles.targets[-1];_hold_candle(target);await wait_(.12)
			must(not d.data.both_gates and not is_instance_valid(d.visit.actress) and bed.can_sleep(),"relighting a wick cancels praise, not bedtime")
			await bed_to_dream()
		else:await arrival_alt()
	else:
		must(not d.data.get("praised",false),"ordinary night without false praise")
		if leave_one:
			must(not is_instance_valid(d.visit.actress) and d.data.get("roof_answer","")=="curious" and d.candles.r.out.size()==d.candles.groups.size()-1,"interest cannot compensate for one candle")
			print("D3_INCOMPLETE_CANDLES bath=",str(GameState.bath_answer)," roof=",d.data.roof_answer," remaining=",d.candles.groups.size()-d.candles.r.out.size()," praise=",d.data.get("praised",false))
		await bed_to_dream()
	must(GameState.day==3 and GameState.red_room_answer==old_answer and GameState.snow_road_choice==GameState.SnowRoadChoice.UNSET,"independent ending choices")
	print("D3_JOB_NIGHT order=",ctx," alt=",alternative," roof=",verdict," pass=",bad==0)


## Tests the existing in-memory world rebuild contract. No player save files.
func reopen_church()->void:
	if is_instance_valid(w):w.queue_free()
	for i in 7:await get_tree().physics_frame
	GameState.skip_day_spawn=true
	w=CHURCH.instantiate();get_tree().root.add_child(w);get_tree().current_scene=w
	p=w.get_node("Игрок");d=w.get_node("Третьи сутки");await wait_(.38)

func rebuild_probe()->void:
	ctx="church rebuild fixture"
	await prepare(0)
	await jobs("cwd",false)
	if bad:return
	p.global_position=Vector3(0,18.37,3.76);p.velocity=Vector3.ZERO;await wait_(.12)
	var first:Node=w.find_child("CrossRepairInteract",true,false)
	first.interact(p)
	for i in 3:
		var n:=0
		while n<250 and (first._progress<.43 or first._progress>.57 or first._attempt_sweep==first._sweep):
			await get_tree().physics_frame;n+=1
		if not must(n<250,"timed repair before reload"):return
		first.interact(p)
	await wait_(1.12)
	if not must(d.data.get("cross_straight",false) and d.visit.locked and not GameState.current_tasks.fix_cross,"third hit stored independently of speech"):return
	var score:=Vector2i(GameState.temptation,GameState.faith)
	var toys:Dictionary=d.data.toys.duplicate()
	await reopen_church()
	if not must(d.data.cross_straight and d.data.toys==toys and int(d.data.wire)==d.tree_job.SPANS and not d.data.get("red_read",false) and d.data.get("white_read",false) and d.tree_job._light.light_energy>.60,"new world keeps the tree, repairs and independent paper states"):return
	var cross:Node=w.find_child("CrossRepairInteract",true,false)
	p.global_position=Vector3(0,18.37,3.76);await wait_(.12)
	if not must(cross.get_prompt()=="[E] Оглянуться" and not d.visit.locked,"fixed cross has one recoverable roof visit"):return
	cross.interact(p);if not must(d.visit.locked and not cross._playing,"no repeated repair after world rebuild"):return
	await lines_until(func():return not d.visit.locked,55.,false)
	if not must(d.data.roof_answer=="refuse" and Vector2i(GameState.temptation,GameState.faith)==score+Vector2i(0,1),"first and only roof verdict increments once"):return
	p.global_position=Vector3(7.5,.10,1.7);await wait_(2.45)
	if not must(GameState.phase==GameState.Phase.EVENING,"normal evening after returning from roof"):return
	d.door.set_open_immediate(true);await wait_(1.26);await note(true)
	if not must(d.data.late_red and not d.data.door_stably_open and d.door.is_open,"late red does not retroactively approve an open door"):return
	var stop:Node=d.setroot.get_node("KeepPortalOpen")
	if not must(not stop.get_prompt().is_empty(),"wedge offers an actual action after late paper"):return
	stop.interact(p);await wait_(1.36)
	if not must(d.data.door_stably_open and d.door.is_open,"wedge confirms already-open door"):return
	for candle:Node in d.candles.targets:_hold_candle(candle)
	await clock_out();if bad:return
	d.setroot.get_node("WorkGateChurchyard").hold_interact();await wait_(1.86)
	if not must(d.data.get("gate_back_used",false) and not GameState.churchyard_latched and not d.data.get("both_gates",false),"one actual gate before world rebuild"):return
	await reopen_church()
	if not must(not GameState.churchyard_latched and d.data.gate_back_used and not d.data.both_gates and d.door.is_open and d.candles.extinguished(),"registry, hinged door and bolt survive new world instance"):return
	p.global_position=Vector3(.25,-.12,20.0);p.velocity=Vector3.ZERO;frame_toward(Vector3(.25,1.5,26.));await wait_(.2)
	d.setroot.get_node("WorkGateMain").hold_interact();await wait_(1.86)
	if not must(d.data.both_gates and not d.data.get("praised",false),"only the second physical gate opens the threshold"):return
	# Facing outwards inside the door must not start a speech behind the camera.
	p.global_position=Vector3(-1.10,.11,8.92);p.velocity=Vector3.ZERO;frame_toward(Vector3(0,1.55,15.));await wait_(.70)
	if not must(not d.visit.locked,"no praise behind the player's back"):return
	await arrival_alt()
