extends Node3D
## Owns only a Day 3 world. All decisions live on GameState, not the imported props.
const WorldStream:=preload("res://scripts/world_scene_stream.gd")
const P:=preload("res://scenes/events/day_03/day3_props.gd")
const TreeJob:=preload("res://scenes/events/day_03/day3_tree.gd")
const WoodJob:=preload("res://scenes/events/day_03/day3_chores.gd")
const Lights:=preload("res://scenes/events/day_03/day3_candles.gd")
const Visit:=preload("res://scenes/events/day_03/day3_encounter.gd")
const Target:=preload("res://scenes/events/day_03/day3_target.gd")
const Note:=preload("res://scenes/ui/note_ui.gd")
const COOK := "res://scenes/characters/cook/cook_3d.tscn"
const MAN:=preload("res://assets/characters/parishioners/day1_02_man/day1_02_man.character.tres")
const PAPER:=preload("res://assets/audio/foley_b/cloth_layers.ogg")
## Three-quarter silhouette from the main door: beside the fir rather than behind its foliage.
const NAVE_VISIT:=Vector3(-1.90,.022,7.98)
const IRON:=preload("res://assets/audio/foley_b/cross_metal.ogg")
const WHITE_TEXT: Array[String]=[
	"Батюшка, на сегодня",
	"— Убрать мусор и расчистить снег у ворот.",
	"— Нарубить дров на колоде во дворе.",
	"— Нарядить ёлку в храме: игрушки и гирлянда в коробке рядом.",
	"Храни вас Господь.",
]
const REQUESTS: Array[String]=[
	"Дорогой,",
	"— Оставь входные двери храма открытыми.",
	"— Погаси все свечи.",
	"— К ночи оставь главные ворота и калитку на кладбище открытыми.",
	"Я вернусь, как и обещала.",
]
var world:Node3D
var player:Node
var data:Dictionary
var setroot:Node3D
var tree_job:Node3D
var wood_job:Node3D
var candles:Node3D
var visit:Node3D
var rail:Node3D
var door:Node3D
var notes:Node3D
var speaker:Node3D
var _news_target:StaticBody3D
var _end_target:StaticBody3D
var _targets:Array[StaticBody3D]=[]
var _sheet:CanvasLayer
var _red:=false
var _reading:=false
var _note_ctrl:Dictionary={}
var _boot:=false
var _sfx_age:=0.
var _creak_seen:=false
var _news_busy:=false
var _paper_edge:Node3D
var _cold:OmniLight3D
var _gate_moving:=false
var _direct:=false
var _goal:=""
var _last_door:=-1
var _time:=0.
var _yard_art:Node3D
var _yard_home:Node
var _yard_vis:Dictionary={}
func _ready()->void:
	add_to_group("day3_director")
	world=get_parent() as Node3D
	_boot_when_ready.call_deferred()
func _boot_when_ready()->void:
	if not is_inside_tree():return
	player=get_tree().get_first_node_in_group("player")
	if world.has_signal("shared_yard_mounted"):
		world.connect("shared_yard_mounted",_sync)
	GameState.state_changed.connect(_sync);_sync()
func _sync()->void:
	if GameState.day!=3:
		if _boot:_unmount()
		return
	if not _boot:
		if not is_instance_valid(player) or not world.has_node(WorldStream.SHARED_YARD_NODE):return
		_mount()
	if not _boot:return
	# Never expose the script to an end-of-frame target synchronisation recursion.
	if _direct:return
	_direct=true
	if GameState.phase!=GameState.Phase.NIGHT and data.get("cross_straight",false) and not data.get("gates_initialized",false):
		data.gates_initialized=true
		if not data.get("gate_back_used",false):GameState.set_churchyard_latched(true)
	if door:
		if _last_door==-1 and data.get("door_saved",false) and door.is_open!=data.get("door_open",false):
			door.set_open_immediate(bool(data.get("door_open",false)))
		_last_door=int(door.is_open);data.door_open=door.is_open
		if _cold:_cold.visible=door.is_open
		door.set_meta(&"day3_offer_open",data.get("red_read",false) and GameState.phase!=GameState.Phase.NIGHT and not door.is_open)
	if tree_job:tree_job.refresh()
	if wood_job:wood_job.refresh()
	if candles:candles.refresh()
	_refresh_news()
	if is_instance_valid(speaker) and data.get("cross_news",false) and GameState.phase!=GameState.Phase.DAY:
		speaker.hide() # The dawn witness has already gone; never double-cast the night aisle.
	if rail and GameState.phase==GameState.Phase.NIGHT and data.get("route","")=="gates":_refresh_gate_result()
	for t in _targets:t.sync()
	_sync_goal();_direct=false
func _mount()->void:
	_boot=true;data=GameState.day3_routine
	data.erase("praise_started")
	setroot=Node3D.new();setroot.name="ThirdDay";add_child(setroot)
	rail=get_tree().get_first_node_in_group("church_railings")
	door=world.get_node_or_null("%Здание/Structure/Doors/MainDoor")
	if door:door.open_changed.connect(_door_changed)
	if rail:rail.gate_settled.connect(_on_gate_settled)
	notes=Node3D.new();notes.name="ParishDeskNotes";setroot.add_child(notes)
	# The Day-1 Schedule now lives on the breakfast table behind KitchenDoor.
	# The bedroom exit instead faces the rectory writing desk. Use its actual
	# 778 mm felt pad so neither page requires entering the kitchen.
	var desk:=world.get_node_or_null("Жилое крыло/Кабинет/Письменный стол") as Node3D
	if desk:
		notes.global_transform=desk.global_transform.translated_local(Vector3(-.09,.779,.14))
	else:
		var fallback:=world.get_node_or_null("Дни/День 1/MorningArt/Schedule") as Node3D
		if fallback:notes.global_transform=fallback.global_transform
	_build_notes()
	tree_job=TreeJob.new();tree_job.name="NaveChristmasTree";setroot.add_child(tree_job);tree_job.global_position=Vector3(-3.42,.014,8.49);tree_job.setup(self,data)
	_yard_art=world.get_node_or_null(WorldStream.SHARED_YARD_NODE) as Node3D
	if _yard_art:
		_yard_home=_yard_art.get_parent()
		_yard_art.reparent(setroot,true)
		for child in _yard_art.get_children():
			if child is Node3D:
				_yard_vis[child.name]=child.visible
				if child.name not in [&"Axe",&"ChopBlock",&"Stack",&"Logs"]:child.hide()
		_yard_art.show()
		wood_job=WoodJob.new();wood_job.name="YardWork";setroot.add_child(wood_job);wood_job.setup(self,data,_yard_art)
	candles=Lights.new();candles.name="ChurchFlames";setroot.add_child(candles);candles.setup(self,data)
	visit=Visit.new();visit.name="DemonessVisits";setroot.add_child(visit);visit.setup(self,data)
	if door:
		# A tangible wooden stop at the jamb also lets people who found the red page
		# late confirm an already-open pair of doors without shutting them first.
		var stop_pos:=Vector3(1.12,.16,11.18)
		var wedge:=P.box(setroot,"DoorStop",setroot.to_local(stop_pos),Vector3(.076,.069,.19),P.paint(Color("795735")))
		wedge.rotation.x=-.23
		_targets.append(Target.attach(setroot,"KeepPortalOpen",setroot.to_local(stop_pos+Vector3.UP*.30),Vector3(.41,.84,.35),_stop_prompt,_keep_open))
	_make_gates()
	if tree_job and data.get("tree_done",false) and not GameState.current_tasks.get("decorate_tree",false) and jobs_open():
		finish_job.call_deferred("decorate_tree")
func _unmount()->void:
	_boot=false
	if _reading:_restore_notes()
	if is_instance_valid(visit):visit.cancel()
	if is_instance_valid(candles):candles.restore()
	if is_instance_valid(door) and door.has_meta(&"day3_offer_open"):door.remove_meta(&"day3_offer_open")
	if is_instance_valid(door) and door.open_changed.is_connected(_door_changed):door.open_changed.disconnect(_door_changed)
	if is_instance_valid(rail) and rail.gate_settled.is_connected(_on_gate_settled):rail.gate_settled.disconnect(_on_gate_settled)
	if is_instance_valid(_yard_art) and is_instance_valid(_yard_home) and is_instance_valid(setroot) and _yard_art.get_parent()==setroot:
		_yard_art.visible=GameState.day==1
		_yard_art.reparent(_yard_home,true)
		for n in _yard_art.get_children():
			if n is Node3D and _yard_vis.has(n.name):n.visible=_yard_vis[n.name]
	if is_instance_valid(setroot):setroot.queue_free()
	setroot=null;tree_job=null;wood_job=null;candles=null;visit=null;speaker=null;_news_target=null
	_targets.clear();_yard_vis.clear();_goal="";_last_door=-1;_creak_seen=false;_news_busy=false;_gate_moving=false
	if player:player.set_routine_objective("")
func _build_notes()->void:
	for i in 2:
		var red:=bool(i)
		var center:=Vector3(.161 if red else -.108,.006,.017 if red else -.031)
		var paper:=P.paint(Color("9b3b39") if red else Color("e3d8bd"),.97)
		var base:=P.box(notes,"RedLetter" if red else "KitchenLetter",center,Vector3(.204,.003,.264 if red else .277),paper)
		base.rotation.y= -.105 if red else .035
		for ln in 4:
			P.box(base,"HandwrittenInk",Vector3(-.011+.003*ln,.0026,-.052+.024*ln),Vector3(.132-.013*(ln%3),.001,.0028),P.paint(Color("3c2923"),.99))
		if red:
			_paper_edge=P.box(base,"CurledCorner",Vector3(.001,.008,.122),Vector3(.202,.003,.033),paper);_paper_edge.rotation.x=-.28
		var stand:=Vector3(.205,.067,.242)
		_targets.append(Target.attach(notes,"ReadRed" if red else "ReadWhite",center+Vector3.UP*.027,stand,_note_prompt.bind(red),_read.bind(red)))
	_end_target=Target.attach(notes,"EndDay",Vector3(-.108,.20,-.31),Vector3(.40,.34,.25),_end_prompt,_end_day)
	_targets.append(_end_target)
	var lamp:=OmniLight3D.new();lamp.name="DeskBounce";lamp.light_color=Color("ffdfb8");lamp.light_energy=.31;lamp.omni_range=1.0;lamp.light_specular=.18
	notes.add_child(lamp);lamp.position=Vector3(-.41,.43,-.22)
	var seal:=P.box(notes,"BookRest",Vector3(-.11,.026,-.31),Vector3(.244,.041,.186),P.paint(Color("56473a"),.88))
	seal.rotation.y=-.08
	_cold=OmniLight3D.new();_cold.name="DoorDraft";_cold.light_color=Color("a4bfd1");_cold.light_energy=.18;_cold.omni_range=3.0;setroot.add_child(_cold);_cold.global_position=Vector3(.42,1.,10.94)
func _note_prompt(red:bool)->String:
	if _reading or not _boot:return ""
	if not red and not _end_prompt().is_empty():return _end_prompt()
	return "[E] Прочитать красную записку" if red else "[E] Прочитать записку кухарки"
func _read(red:bool)->void:
	if _reading:return
	if not red and not _end_prompt().is_empty():
		_end_day()
		return
	_reading=true;_red=red;_note_ctrl={"move":player.can_move,"look":player._look_enabled,"hidden":player._interaction_hidden}
	player.can_move=false;player.set_look_enabled(false);player.set_interaction_hidden(true);player.lock_interact_until_released()
	_sheet=Note.new();_sheet.dramatic_reveal=false;_sheet.document_type="КРАСНАЯ ЗАПИСКА" if red else "ЗАПИСКА КУХАРКИ"
	setroot.add_child(_sheet);_sheet.closed.connect(_closed,CONNECT_ONE_SHOT)
	var lines:Array[String]=[]
	if red:
		if GameState.bath_answer==GameState.BathAnswer.ACCEPT:lines.append("Ты спрашивал, что нужно сделать.")
		elif GameState.bath_answer==GameState.BathAnswer.REFUSE:lines.append("Я же обещала вернуться.")
		lines.append_array(REQUESTS)
		var brush=preload("res://scenes/ui/tape_ui.gd").panel(Color("d8aaa0"),Color("894841"))
		_sheet._sheet.add_theme_stylebox_override("panel",brush)
	else:lines.append_array(WHITE_TEXT)
	_sheet.open(lines)
func _restore_notes()->void:
	if not _reading:return
	_reading=false
	if player:player.can_move=_note_ctrl.move;player.set_look_enabled(_note_ctrl.look);player.set_interaction_hidden(_note_ctrl.hidden);player.lock_interact_until_released()
	if is_instance_valid(_sheet):_sheet.queue_free()
	_sheet=null
func _closed()->void:
	var key:="red_read" if _red else "white_read";var first:bool=not data.get(key,false)
	_restore_notes();data[key]=true
	if first and key=="red_read" and (GameState.phase==GameState.Phase.EVENING or _three_done()):
		data.late_red=true;data.door_confirmed=false;data.door_stably_open=false;_sfx_age=0.
		if door and door.is_open:
			player.show_temp_hint("Двери открыты — закрепи их у деревянного клина на пороге",4.2,false,"")
	if first and key=="white_read":player.show_temp_hint("Убрать двор · нарубить дров · нарядить ёлку",3.,false,"")
	updated()
func jobs_open()->bool:return _boot and GameState.day==3 and GameState.phase==GameState.Phase.DAY and bool(data.get("white_read",false)) and not _reading
func red_available()->bool:return _boot and not _reading and not data.get("praised",false) and (GameState.phase!=GameState.Phase.NIGHT or data.get("route","")=="gates")
func finish_job(id:String)->void:
	if (GameState.day!=3 or GameState.phase!=GameState.Phase.DAY or not data.get("white_read",false)
		or not GameState.current_tasks.has(id) or GameState.current_tasks[id]):return
	data.last_job=id
	# complete_task publishes the journal and last_job together. A second
	# state_changed would rerun every world subscriber for the same result.
	GameState.complete_task(id)
func updated()->void:
	if _boot:GameState.state_changed.emit()
func _three_done()->bool:
	for key in ["clean_yard","chop_wood","decorate_tree"]:
		if not GameState.current_tasks.get(key,false):return false
	return true
func _refresh_news()->void:
	if not _three_done() or data.get("cross_news",false) or not jobs_open():return
	if not data.get("metal_cued",false):
		data.metal_cued=true
		P.sound(self,IRON,Vector3(0,18.64,3.9),-9.,.83,52.)
		var cross:=world.find_child("Крепление креста",true,false)
		if not cross:
			for node in world.find_children("*","StaticBody3D",true,false):
				if node.get_script()==preload("res://scenes/church/cross_repair.gd"): cross=node;break
		if cross:cross._refresh_tilt()
	if is_instance_valid(speaker):return
	var outside:bool=data.get("last_job","")!="decorate_tree"
	if outside:
		var w:=MAN.create_sprite(); w.name="ParishionerAtPassage";speaker=w
	else:
		# The shared Day 1 chunk already owns the canonical rig resources.
		var cook_scene := ResourceLoader.load(COOK, "PackedScene") as PackedScene
		if cook_scene == null:return
		speaker=cook_scene.instantiate();speaker.name="CookAtNave"
	setroot.add_child(speaker);speaker.global_position=Vector3(1.76,-.16,14.7) if outside else Vector3(-1.83,.02,7.79)
	_news_target=Target.attach(setroot,"TellAboutCross",setroot.to_local(speaker.global_position)+Vector3.UP*.96,Vector3(.66,1.77,.61),_news_prompt,_news)
	_targets.append(_news_target);_news_target.sync()
func _news_prompt()->String:return "[E] Поговорить" if not _news_busy and not data.get("cross_news",false) else ""
func _news()->void:
	if _news_busy or data.get("cross_news",false):return
	_news_busy=true
	var prior:bool=player.can_move; player.can_move=false;player.lock_interact_until_released()
	await player.say_manual_line("Батюшка, вы наверх гляньте. Ветром крест покосило. Как бы не сорвало.","Кухарка" if data.get("last_job","")=="decorate_tree" else "Прихожанин")
	player.can_move=prior;player.lock_interact_until_released();_news_busy=false
	data.cross_news=true;GameState.current_tasks["fix_cross"]=false
	if _news_target:_news_target.sync()
	updated()
func _door_changed(value:bool)->void:
	if not _boot:return
	data.door_open=value;data.door_saved=true;_last_door=int(value)
	_sfx_age=0.
	if not value:data.door_stably_open=false;data.door_confirmed=false
	elif data.get("red_read",false):data.door_confirmed=true
	updated()
func _stop_prompt()->String:
	return "[E] Оставить двери открытыми" if door and door.is_open and data.get("late_red",false) and not data.get("door_confirmed",false) and GameState.phase!=GameState.Phase.NIGHT else ""
func _keep_open()->void:
	if _stop_prompt().is_empty():return
	data.door_confirmed=true;_sfx_age=0.;P.sound(self,PAPER,door.global_position,-22.,.76,5.);updated()
func _end_prompt()->String:
	if GameState.phase!=GameState.Phase.EVENING or data.get("end_day",false) or _reading:return ""
	var q=world.get_node_or_null("%Аналой")
	if q and q.has_method("has_pending_confessions") and q.has_pending_confessions():return ""
	return "[E] Закончить день"
func _end_day()->void:
	if _end_prompt().is_empty():return
	data.end_day=true
	var flow:=world.get_node_or_null("Системы/Смена дня")
	if flow:flow._transition_to_night()
	updated()
func commit_night_route()->void:
	if not str(data.get("route","")).is_empty():return
	var alt:bool=data.get("red_read",false) and door!=null and door.is_open and data.get("door_stably_open",false) and candles and candles.extinguished()
	data.route="gates" if alt else "sleep"
	if alt:
		data.both_gates=false
		if not data.get("gates_initialized",false):
			data.gates_initialized=true
			if not data.get("gate_back_used",false):GameState.set_churchyard_latched(true)
func _make_gates()->void:
	if not rail:return
	for id in ["Main","Churchyard"]:
		var gate=rail.get_node_or_null(id)
		if not gate:continue
		_targets.append(Target.attach(setroot,"WorkGate"+id,setroot.to_local(gate.global_position)+Vector3(0,1.06,0),Vector3(1.8,1.05,1.0),_gate_prompt.bind(id),_work_gate.bind(id),.48))
func _gate_prompt(id:String)->String:
	if not data.get("cross_straight",false) or (GameState.phase==GameState.Phase.NIGHT and data.get("route","")!="gates") or data.get("praise_started",false) or data.get("praised",false) or _gate_moving:return ""
	var opened:bool=data.get("main_open",false) if id=="Main" else not GameState.churchyard_latched
	if id=="Main":return "[Удерживать E] Закрыть главные ворота" if opened else "[Удерживать E] Открыть главные ворота"
	return "[Удерживать E] Задвинуть засов калитки" if opened else "[Удерживать E] Снять засов калитки"
func _work_gate(id:String)->void:
	if _gate_prompt(id).is_empty():return
	_gate_moving=true
	if id=="Main":data.main_open=not data.get("main_open",false);data.gate_main_used=true;updated()
	else:data.gate_back_used=true;GameState.set_churchyard_latched(not GameState.churchyard_latched)
func _on_gate_settled(_id:StringName,_closed_gate:bool)->void:
	if not _boot:return
	_gate_moving=false;_refresh_gate_result();updated()
func _refresh_gate_result()->void:
	if not is_instance_valid(visit) or data.get("route","")!="gates" or data.get("praised",false):return
	var both:bool=data.get("gate_main_used",false) and data.get("gate_back_used",false) and rail.is_gate_settled(&"Main",false) and rail.is_gate_settled(&"Churchyard",false) and door.is_open and data.get("door_stably_open",false) and candles.extinguished()
	data.both_gates=both
	if both:visit.wait_in_nave(NAVE_VISIT)
	elif not visit.locked:visit.remove_actress()
func tree_sway()->void:
	if not tree_job:return
	for toy in tree_job.attached:
		if is_instance_valid(toy):
			var t:=create_tween().set_trans(Tween.TRANS_SINE)
			t.tween_property(toy,"rotation:z",.135,.22);t.tween_property(toy,"rotation:z",-.08,.37);t.tween_property(toy,"rotation:z",0.,.43)
			break
func _sync_goal()->void:
	var goal:=""
	if is_instance_valid(visit) and visit.locked:goal=""
	elif GameState.phase==GameState.Phase.NIGHT:
		goal="Вернуться в храм к ёлке" if GameState.day3_waiting_for_praise() else "Вернуться в комнату и лечь спать"
	elif not data.get("white_read",false):goal="Прочитать записку кухарки на столе"
	elif GameState.phase==GameState.Phase.DAY:
		if data.get("cross_news",false):
			goal="Спуститься по лестнице и вернуться в храм" if GameState.current_tasks.get("fix_cross",false) else "Подняться по лесам и починить крест"
		elif _three_done():goal="Поговорить у входа с прихожанином" if data.get("last_job","")!="decorate_tree" else "Поговорить с кухаркой у ёлки"
		else:
			var done_count := 0
			var next_task := ""
			for id in ["clean_yard","chop_wood","decorate_tree"]:
				if GameState.current_tasks.get(id,false):
					done_count += 1
				elif next_task.is_empty():
					next_task = str(GameState.DAY_TASKS[3][id])
			goal = "%s (%d/3)" % [next_task, done_count] if not next_task.is_empty() else ""
	elif GameState.phase==GameState.Phase.EVENING:
		goal="Закончить день у записок"
	if goal!=_goal:_goal=goal;player.set_routine_objective(goal)
func _physics_process(dt:float)->void:
	if not _boot:return
	_time+=dt
	if is_instance_valid(door) and door.is_open and data.get("red_read",false):
		_sfx_age+=dt
		if _sfx_age>1.15 and not data.get("door_stably_open",false) and (not data.get("late_red",false) or data.get("door_confirmed",false)):
			data.door_stably_open=true;updated()
	else:_sfx_age=0.
	if _paper_edge:
		_paper_edge.rotation.x=-.28+sin(_time*3.7)*(.12 if data.get("door_open",false) else .028)
	if not _creak_seen and player.global_position.distance_to(notes.global_position)<2.7:
		_creak_seen=true;P.sound(self,PAPER,notes.global_position,-27.,1.28,4.)
	if not _reading and is_instance_valid(visit) and not visit.locked and data.get("both_gates",false) and not data.get("praised",false):
		var a:Vector3=player.global_position
		if absf(a.x)<9.5 and a.z<10.25 and a.z>-6. and a.distance_to(NAVE_VISIT)<5.8 and visit.seen_in_nave():
			visit.praise()
