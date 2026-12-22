extends "res://tools/day3_jobs_probe.gd"
## Player-perspective acceptance. F1 is used only at startup: afterwards every
## metre is walked and every object comes through the character's real ray and E.
var travelled:=0.
var actions:=0
var waypoints:=0
var frame_dump:=""
var return_early:=false
var previous:=Vector3.ZERO
var segment:=""
var no_f1:=false
var record_game:=false
var recorder:Node

func run()->void:
	var args:=OS.get_cmdline_user_args()
	get_tree().current_scene=null
	for a in args:
		if a.begins_with("dir="):frame_dump=a.get_slice("=",1);DirAccess.make_dir_recursive_absolute(frame_dump);shots=frame_dump
		if a=="video":record_game=true
		if a=="standalone":no_f1=true
	m=preload("res://tools/tape_mcp_probe.gd").new()
	if not await m.open(self) or (await m.read_node(self)).is_empty():print("D3_WALK_MCP_BLOCKED");get_tree().quit(2);return
	print("D3_WALK_REAL_MCP")
	if record_game and not frame_dump.is_empty() and DisplayServer.get_name()!="headless":
		cinematic_recording=true
		recorder=preload("res://tools/day2_evidence_capture.gd").new();add_child(recorder)
		recorder.start(frame_dump,func():return segment)
	if not await boot():
		if recorder:recorder.close()
		get_tree().quit(1);return
	if args.has("survey"):
		for z in [5.0,5.5,6.,6.5,7.,7.5,8.,8.5,9.,9.5,10.,10.5,11.]:
			var line:=""
			for x in range(-26,25):
				var at:=Vector3(x*.25,.04,z)
				line+= "." if room(at) else "#"
			print("D3_FLOOR ",z," ",line)
		get_tree().quit(0);return
	await run_from_world(w,p,args.has("old"),args.has("interest"))
	if recorder:recorder.close()
	print("D3_WALK_RESULT failures=",bad," metres=",travelled," actions=",actions," turning_points=",waypoints," where=",segment)
	get_tree().quit(1 if bad else 0)

## Joint evidence entry: call on the REAL Red Room arrived at from the Day 2
## bed; leave the same recorder running in the parent. No state seeding here.
func resume_red_room(trust_demon:bool,old:=false,interest:=true)->bool:
	var room_scene:=get_tree().current_scene
	if not must(room_scene and room_scene.scene_file_path=="res://scenes/dreams/dream_3.tscn","joint entry must be the Red Room"):return false
	var bath_before:int=GameState.bath_answer
	var back_before:=GameState.churchyard_latched
	p=get_tree().get_first_node_in_group("player")
	var clicked:=false
	for i in 900:
		if not is_instance_valid(room_scene):break
		if p._hint_manual:await tap()
		var choices:=room_scene.find_child("NarrativeChoices",true,false)
		if is_instance_valid(choices) and not clicked:
			var b:=button(choices,"Поддаться" if trust_demon else "Отвергнуть")
			if is_instance_valid(b):
				if m:await m._send("input.simulate",{"events":[{"event_type":"click_node","event_data":{"node_path":str(b.get_path())}}]})
				else:b.pressed.emit()
				clicked=true
		await ticks(6)
	if not must(clicked and GameState.red_room_answer==(GameState.RedRoomAnswer.TRUST_DEMON if trust_demon else GameState.RedRoomAnswer.TRUST_ANGEL),"Red Room recorded actual choice"):return false
	var church:Node
	for i in 1800:
		church=get_tree().current_scene
		if church and church.scene_file_path=="res://main.tscn":
			p=church.get_node("Игрок")
			if not SceneHandoff.busy and p.can_move and not p.is_fading and p.is_on_floor():break
		await ticks(1)
	if not must(is_instance_valid(church) and church.scene_file_path=="res://main.tscn" and GameState.day==3 and p.can_move and GameState.bath_answer==bath_before and GameState.churchyard_latched==back_before,"bath + latch preserved on waking"):return false
	await run_from_world(church,p,old,interest)
	print("D3_JOINT handoff: bath=",bath_before," red=",GameState.red_room_answer," m=",travelled," e=",actions," fails=",bad)
	return bad==0

func first_snow_step()->void:
	var dream:=get_tree().current_scene
	if not must(dream and dream.scene_file_path=="res://scenes/dreams/dream_4.tscn","Snow Road arrived"):return
	var walker:Node=dream.get_node("Player")
	for i in 600:
		if walker.can_move and not walker.is_fading and not SceneHandoff.busy:break
		if walker._hint_manual:await tap()
		await ticks(3)
	var start:Vector3=walker.global_position
	await key(KEY_W,true);await wait_(.42);await key(KEY_W,false);await ticks(3)
	var shift:Vector3=walker.global_position-start
	must(Vector2(shift.x,shift.z).length()>.23 and GameState.day==3 and GameState.snow_road_choice==GameState.SnowRoadChoice.UNSET,"first controlled step before ending choice")
	print("D3_FIRST_SNOW_STEP ",start," -> ",walker.global_position, " input W")

func boot()->bool:
	var boot_:Node=Node.new();get_tree().root.add_child(boot_);get_tree().current_scene=boot_
	if not DebugMenu._menu_open:await tap(KEY_F1)
	await ticks(7)
	var desc:="День 3 · Утро у двух записок"
	await m._send("input.simulate",{"events":[{"event_type":"send_text","event_data":{"text":desc,"node_path":str(DebugMenu._search.get_path())}}]})
	await ticks(5)
	var b:Button
	for opt:Button in DebugMenu._list_vbox.find_children("*","Button",true,false):
		if opt.text.contains("Утро у двух записок"):b=opt;break
	if not must(b!=null,"actual F1 menu has Day3 morning"):return false
	await m._send("input.simulate",{"events":[{"event_type":"click_node","event_data":{"node_path":str(b.get_path())}}]})
	for i in 1000:
		if get_tree().current_scene and get_tree().current_scene.scene_file_path=="res://main.tscn" and not DebugMenu._jump_in_progress:break
		await get_tree().physics_frame
	w=get_tree().current_scene
	if not must(w and w.scene_file_path=="res://main.tscn","F1 loaded original main"):return false
	p=w.get_node("Игрок");d=w.get_node("Третьи сутки")
	for i in 500:
		if p.can_move and p.is_on_floor() and not p.is_fading and d._boot:break
		await get_tree().physics_frame
	print("D3_WALK_START ",p.global_position," F1 menu=",DebugMenu._menu_open)
	return must(d._boot and not DebugMenu._menu_open,"F1 released input")

func run_from_world(world_:Node,player_:Node,old:=false,interest:=true)->void:
	grab_world(world_,player_);previous=p.global_position
	segment="bedroom";var doors:Node=w.get_node("%Здание/Structure/Doors")
	if not await open_(w.get_node("Жилое крыло/Вход в спальню/Дверь"),Vector3.UP*1.0):return
	segment="two letters"
	if not await read_at(false):return
	if not old and not await read_at(true):return
	segment="wing door"
	if not await open_(doors.get_node("WingDoor"),Vector3.UP*1.1):return
	segment="tree"
	if not await decorate_live():return
	segment="portal"
	if not await open_(d.door,Vector3.UP*1.1):return
	segment="delivery";var yard:Node=d.wood_job
	for debris:Node3D in yard.litter:
		if not await act(debris.get_node("PickUp"),1.17):return
	if not must(GameState.current_tasks.clean_yard,"four real pickups in courtyard"):return
	segment="yard wood"
	if not await act(yard.get_node("Axe")):return
	for i in 4:
		if not await act(yard.get_node("Log%d"%(i+1))):return
		if not await act(yard.get_node("ChopBlock")):return
		if not await act(yard.get_node("ChopBlock")):return
		await wait_(.66)
	if not must(GameState.current_tasks.chop_wood and GameState.current_tasks.decorate_tree and d.data.get("metal_cued",false),"final woodpile triggers cross noise"):return
	segment="news"
	if not await act(d._news_target):return
	await lines_until(func():return not d._news_busy,10.);if bad:return
	if not old:
		segment="extinguish"
		for flame:Node3D in d.candles.targets:
			if not await act(flame,.77):return
		if not must(d.candles.extinguished(),"all actual sources out before roof"):return
	segment="outside scaffold";var roof:Node=w.get_node("Двор/Леса")
	if not await nav(Vector3(0,-.14,15.0)):return
	if not await nav(Vector3(-11.,-.14,16.5)):return
	if not await nav(Vector3(-11.,-.14,-14.75)):return
	if not await nav(roof.get_node("ScaffoldFoot").global_position):return
	var climber:=preload("res://tools/smoke_roof.gd").new();climber.standalone=false;add_child(climber);climber.player=p
	if not must(await climber.use_ladder(roof),"ascent by real E at foot"):return
	for wp in climber.PATH:
		if not await straight(Vector3(wp.x,18.36,wp.y)):return
	segment="cross"
	var cross:Node3D=w.find_child("CrossRepairInteract",true,false)
	aim(cross.global_position);await ticks(5)
	p.raycast.force_raycast_update()
	if not must(p.raycast.get_collider()==cross,"real ray on cross at safe support"):return
	await tap()
	var hit_limit:=0
	while cross._hits<3 and hit_limit<1600:
		if cross._progress>.43 and cross._progress<.57 and cross._sweep!=cross._attempt_sweep:await tap()
		await ticks(1);hit_limit+=1
	if not must(d.visit.locked,"encounter after three accurate hits"):return
	await wait_(1.05);await photo("roof_palms")
	await lines_until(func():return not d.visit.locked,50.,interest)
	if not must(d.data.get("roof_answer","")==("curious" if interest else "refuse") and GameState.phase==GameState.Phase.DAY,"roof choice, still daylight"):return
	segment="descent";var down=climber.PATH.duplicate();down.reverse()
	for wp in down:
		if not await straight(Vector3(wp.x,18.36,wp.y)):return
	if not must(await climber.use_ladder(roof,true),"safe descent"):return
	climber.queue_free()
	if not await nav(Vector3(-11.,-.14,-14.75)):return
	if not await nav(Vector3(-11.,-.14,16.5)):return
	if not await nav(Vector3(0,-.14,15.0)):return
	if not d.door.is_open and not await open_(d.door,Vector3.UP*1.1):return
	if not await nav(Vector3(0,.04,9.6)):return
	await wait_(2.35)
	if not must(GameState.phase==GameState.Phase.EVENING,"returning inside starts evening"):return
	segment="clock out";if not await act(d._end_target):return
	await wait_(2.2)
	if old:
		if must(d.data.route=="old" and w.get_node("Дни/День 3/Ночь/Финал")._stage==1,"old candle route active"):await old_finale()
		return
	if not must(d.data.route=="gates","open portal + actually extinguished candles"):return
	segment="main gate"
	if not await nav(Vector3(0,-.14,14.8)):return
	var gates:Node=d.setroot
	if not await act(gates.get_node("WorkGateMain"),.66):return
	await wait_(1.78)
	segment="rear gate"
	if not await nav(Vector3(-11.4,-.14,16.5)):return
	if not await nav(Vector3(-11.4,-.14,-14.7)):return
	if not await act(gates.get_node("WorkGateChurchyard"),.66):return
	await wait_(1.88)
	if not must(d.data.get("both_gates",false) and not d.data.get("praised",false),"silent yard, hinges and bolt completed"):return
	segment="visit inside"
	if not await nav(Vector3(-11.4,-.14,-14.7)):return
	if not await nav(Vector3(-11.4,-.14,16.5)):return
	if not await nav(Vector3(0,-.14,15.)):return
	aim(d.visit.actress.global_position+Vector3.UP*1.2);await photo("at_the_threshold")
	if not await nav(Vector3(0,.06,10.65)):return
	if not await straight(Vector3(-1.2,.06,8.81),true):return
	await lines_until(func():return d.data.get("praised",false),34.)
	if bad:return
	segment="bed"
	var bed:Node3D=w.get_node("Жилое крыло/Спальня/Кровать")
	if not await act(bed,0.,Vector3.UP*.14):return
	await wait_(6.5)
	if must(get_tree().current_scene and get_tree().current_scene.scene_file_path=="res://scenes/dreams/dream_4.tscn" and GameState.day==3,"actual bed begins Snow Road"):await first_snow_step()

## Exercise the legacy route, not just the decision that starts it. All input
## goes through the same runtime-MCP key/capsule/ray paths as the new route.
func old_finale()->void:
	var f:Node=w.get_node("Дни/День 3/Ночь/Финал")
	segment="four altar stands"
	for altar_candle:Node3D in f.get_node("Candles").get_children():
		if not await act(altar_candle,altar_candle.get_hold_duration()+.12,Vector3.UP*.88):return
	if not must(f._lit_count==4 and f._stage==2,"four physical candle wicks raised from altar"):return
	segment="altar cross"
	var cross:Node3D=f.get_node("CrossPickup")
	if not await act(cross):return
	if not must(f._stage==3,"altar cross in hand"):return
	segment="front yard"
	if not await nav(Vector3(0,.02,9.6)):return
	if not d.door.is_open and not await open_(d.door,Vector3.UP*1.05):return
	if not await nav(Vector3(1.5,-.14,16.7)):return
	await ticks(8)
	if not must(f._in_arena and f._stage==4,"front yard engages actual shadows"):return
	segment="three waves"
	var last:Node3D
	var pulse:=0
	for i in 12600:
		if f._stage==5:break
		var best:Node3D;var distance:=1000.
		for candidate:Node3D in f._shadows:
			if not candidate.active or not candidate._engaged:continue
			var near:float=p.global_position.distance_squared_to(candidate.global_position)
			if near<distance:distance=near;best=candidate
		if best:
			aim(best.global_position+Vector3.UP*1.24);p.raycast.force_raycast_update()
			if not matches(best,p.raycast.get_collider()):best=null
		if best!=last:
			if last:await key(KEY_E,false)
			last=best
			if last:await key(KEY_E,true);actions+=1
		if i%300==0:
			print("D3_OLD_WAVE ",f._wave_index," wave_remaining=",f._wave_remaining," hp=",f._hp," distance²=",distance," target=",last," pos=",p.global_position)
		pulse+=1
		await ticks(1)
	if last:await key(KEY_E,false)
	if not must(f._stage==5 and f._wave_index==3 and f._hp>0,"three completed prayer waves, living player"):return
	segment="altar apparition"
	var actor:Node3D=f.get_node("DemonFinalInteract")
	if not await nav(Vector3(0,-.14,14.4)):return
	if not await open_(d.door,Vector3.UP*1.05):return
	if not await nav(Vector3(0,.02,9.6)):return
	if not await act(actor,0.,Vector3.UP*1.2):return
	var seen:Dictionary={}
	for i in 1400:
		var scene:=get_tree().current_scene
		if scene and scene.scene_file_path=="res://scenes/dreams/dream_4.tscn":break
		if is_instance_valid(p) and p._hint_manual:
			seen[str(p.hint_label.text)]=true
			await tap()
		await ticks(3)
	if not must(seen.size()>=3,"three separate original altar lines advanced by E"):return
	print("D3_OLD_FINAL altar_lines=",seen.size()," held_input_ticks=",pulse)
	await first_snow_step()

func ticks(n:int)->void:
	for i in n:await get_tree().physics_frame
func aim(pos:Vector3)->void:
	var v:Vector3=p.head.global_position.direction_to(pos)
	p.rotation.y=atan2(-v.x,-v.z)
	p.head.rotation=Vector3(asin(clampf(v.y,-.999,.999)),0,0)
func button(n:Node,text:String)->Button:
	for child:Button in n.find_children("*","Button",true,false):
		if child.text==text:return child
	return null
func read_at(is_red:bool)->bool:
	if not await act(d.notes.get_node("ReadRed" if is_red else "ReadWhite")):return false
	if not must(d._reading and d._sheet.is_open,"read note by ray"):return false
	await wait_(.65)
	await photo("red" if is_red else "white")
	await tap();await wait_(.2);if d._reading:await tap()
	await wait_(.40)
	return must(not d._reading and p.can_move,"close note, restore movement")
func decorate_live()->bool:
	var t:Node=d.tree_job;var carton:Node3D=t.get_node("ToyCarton")
	for i in [0,1,2,3,4,5]:
		if not await act(carton):return false
		if not await act(t.get_node("Branch%d"%i)):return false
		if not must(t.carried<0 and d.data.toys.size()==i+1,"toy #"+str(i)):return false
	if not await act(t.get_node("WireReel")):return false
	for i in t.SPANS:
		if not await act(t.get_node("GarlandTier%d"%i)):return false
	await wait_(1.58)
	await photo("decorated_tree")
	return must(GameState.current_tasks.decorate_tree,"tree decorated around the trunk")
func open_(door:Node3D,offs:Vector3)->bool:
	if door.is_open:return true
	if not await act(door,0.,offs):return false
	await wait_(.40)
	return must(door.is_open,"opened real "+str(door.get_path()))
func matches(node:Node3D,got:Variant)->bool:
	return got==node or (is_instance_valid(got) and got is Node and node.is_ancestor_of(got))
func ray(origin:Vector3,end:Vector3,mask:int)->Dictionary:
	var q:=PhysicsRayQueryParameters3D.create(origin,end,mask,[p.get_rid()]);q.hit_from_inside=true
	return p.get_world_3d().direct_space_state.intersect_ray(q)
func aim_offsets()->Array[Vector3]:
	return [Vector3.ZERO,Vector3.UP*.06,Vector3.DOWN*.06,Vector3.RIGHT*.07,Vector3.LEFT*.07,Vector3.FORWARD*.07,Vector3.BACK*.07]
func act(node:Node3D,hold:=0.,offset:=Vector3.ZERO)->bool:
	if not must(is_instance_valid(node),"missing target "+segment):return false
	for j in 3:
		await ticks(2)
		var point:Vector3=node.global_position+offset
		for v in aim_offsets():
			var look:=point+v
			if p.head.global_position.distance_to(look)>2.93 or (node.get_parent()==d.tree_job and not d.tree_job.reachable_from(node,p.global_position)):continue
			aim(look);p.raycast.force_raycast_update()
			if matches(node,p.raycast.get_collider()):
				if hold>0.:
					await key(KEY_E,true);await wait_(hold);await key(KEY_E,false)
				else:await tap()
				await ticks(2);actions+=1
				print("D3_PHYSICAL ",segment," ",node.name," pos=",p.global_position)
				return true
		var from:Vector3=p.global_position
		var spots:Array[Vector3]=[]
		var source:=Vector2(from.x-point.x,from.z-point.z).angle()
		for radius:float in [1.18,1.64,.83,1.97]:
			for phase_ in [0,1,-1,2,-2,3,-3,4,-4,5,-5,6]:
				var a:float=source+phase_*PI/6.;var feet:=Vector3(point.x+cos(a)*radius,from.y,point.z+sin(a)*radius)
				var floor_:Dictionary=ray(Vector3(feet.x,from.y+.36,feet.z),Vector3(feet.x,from.y-.72,feet.z),1)
				if floor_.is_empty() or floor_.normal.y<.72:continue
				feet.y=floor_.position.y+.015
				if not room(feet) or (node.get_parent()==d.tree_job and not d.tree_job.reachable_from(node,feet)):continue
				var possible:=false
				for v in aim_offsets():
					var eye:=feet+Vector3.UP*1.7
					var hit:Dictionary=ray(eye,point+v+(point+v-eye).normalized()*.19,3)
					if matches(node,hit.get("collider")):possible=true;break
				if possible:spots.append(feet)
		spots.sort_custom(func(a:Vector3,b:Vector3)->bool:return a.distance_squared_to(from)<b.distance_squared_to(from))
		var got:=false
		for dest:Vector3 in spots:
			if dest.distance_to(from)<.15:continue
			if await nav(dest,false):
				got=true;break
		if not got:
			return must(false,"cannot reach "+str(node.get_path())+" at "+str(point)+" from "+str(from)+" eligible="+str(spots.size())+" prompt="+str(node.get_prompt() if node.has_method("get_prompt") else "n/a"))
	return must(false,"ray can never reach "+str(node.get_path())+" from "+str(p.global_position))
var capsule:=CapsuleShape3D.new()
func room(feet:Vector3)->bool:
	capsule.height=1.62;capsule.radius=.326
	var f:=PhysicsShapeQueryParameters3D.new();f.shape=capsule;f.collision_mask=1;f.exclude=[p.get_rid()]
	f.transform=Transform3D(Basis.IDENTITY,feet+Vector3.UP*.91)
	return p.get_world_3d().direct_space_state.intersect_shape(f,1).is_empty()
func nav(goal:Vector3,loud:=true)->bool:
	var from:Vector3=p.global_position;var step:=.34
	var start:=Vector2i(roundi(from.x/step),roundi(from.z/step));var end:=Vector2i(roundi(goal.x/step),roundi(goal.z/step))
	var grid:=AStarGrid2D.new()
	var lo:=Vector2i(mini(start.x,end.x)-12,mini(start.y,end.y)-12);var hi:=Vector2i(maxi(start.x,end.x)+12,maxi(start.y,end.y)+12)
	grid.region=Rect2i(lo,hi-lo+Vector2i.ONE);grid.diagonal_mode=AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES;grid.update()
	for z in range(lo.y,hi.y+1):
		for x in range(lo.x,hi.x+1):
			var feet:=Vector3(x*step,goal.y,z*step)
			# The altar is 22 cm above the aisle, the courtyard 20 cm below it.
			# A single flat-height capsule grid traps an agent on the top step.
			var ground:=ray(Vector3(feet.x,maxf(from.y,goal.y)+.44,feet.z),Vector3(feet.x,minf(from.y,goal.y)-.83,feet.z),1)
			if ground.is_empty() or ground.normal.y<.68:
				grid.set_point_solid(Vector2i(x,z),true);continue
			feet.y=ground.position.y+.012
			if not room(feet):grid.set_point_solid(Vector2i(x,z),true)
	grid.set_point_solid(start,false)
	var route:=PackedVector2Array()
	for v in [Vector2i.ZERO,Vector2i(0,1),Vector2i(1,0),Vector2i(0,-1),Vector2i(-1,0)]:
		if grid.is_point_solid(end+v):continue
		route=grid.get_point_path(start,end+v);if not route.is_empty():break
	if route.is_empty():
		if loud:must(false,"no walkable route "+str(from)+" -> "+str(goal))
		return false
	for i in range(1,route.size()):
		if i==route.size()-1 or route[i]-route[i-1]!=route[i+1]-route[i]:
			if not await straight(Vector3(route[i].x*step,goal.y,route[i].y*step),false,loud):return false
	return true
func straight(to:Vector3,arrive_at_event:=false,loud:=true)->bool:
	var begin:Vector3=p.global_position
	var dt:=0.
	for i in 1100:
		var diff:=Vector2(to.x-p.global_position.x,to.z-p.global_position.z)
		if diff.length()<.095 or not p.can_move and arrive_at_event:
			await key(KEY_W,false);travelled+=begin.distance_to(p.global_position);waypoints+=1;return true
		if not p.can_move or p.is_fading:break
		p.rotation.y=atan2(-diff.x,-diff.y);p.head.rotation=Vector3.ZERO
		if i==0:await key(KEY_W,true)
		await ticks(1);dt+=get_physics_process_delta_time()
		if i%28==0 and i>0 and begin.distance_to(p.global_position)<.032:break
	await key(KEY_W,false)
	if loud:must(false,"walking blocked "+str(p.global_position)+" -> "+str(to)+" obstacles="+str(p.get_slide_collision(0).get_collider().name if p.get_slide_collision_count()>0 else "none"))
	return false
