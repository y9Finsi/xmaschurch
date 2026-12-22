extends Node3D
## Only the authored Day 1 art is shared. None of its state, camera or story events run.
const P:=preload("res://scenes/events/day_03/day3_props.gd")
const Target:=preload("res://scenes/events/day_03/day3_target.gd")
const Cargo:=preload("res://scenes/events/day_01/day1_cargo.gd")
const WOOD:=preload("res://assets/audio/foley_b/stool_move.ogg")
const CHOP:=preload("res://assets/audio/story_a/tree_axe_1.wav")
const RUB:=preload("res://assets/audio/foley_b/cloth_layers.ogg")
const SNOW:=preload("res://assets/audio/foley_b/shovel_snow.ogg")
var record:Dictionary
var director:Node
var art:Node3D
var fixtures:Array[StaticBody3D]=[]
var litter:Array[Node3D]=[]
var cargo:Node3D
var _held_axe:Node3D
var _swinging:=false

func setup(d:Node, state:Dictionary, yard:Node3D) -> void:
	director=d; record=state; art=yard
	for key in ["split","litter"]:
		if not record.has(key):record[key]=[]
	for id in ["Axe","ChopBlock","Log1","Log2","Log3","Log4"]:
		var marker:=art.get_node(("Logs/" if id.begins_with("Log") else "")+id) as Node3D
		var shift:=Vector3(0,.28,0) if id=="Axe" else (Vector3.UP*.48 if id=="ChopBlock" else Vector3.UP*.13)
		fixtures.append(Target.attach(self,id,to_local(marker.global_position+shift),Vector3(.39,.45,.44),_wood_prompt.bind(id),_work.bind(id)))
	var paper:=P.paint(Color("aa947e"),.95);var carton:=P.paint(Color("8a684c"),.95);var string:=P.paint(Color("8f856d"),.94)
	var locations:=[Vector3(1.48,-.18,14.79),Vector3(-4.76,-.18,15.),Vector3(-1.18,-.18,21.4),Vector3(.1,-.16,26.74)]
	for i in locations.size():
		var v:=Node3D.new(); v.name="DeliveryDebris%d"%i;add_child(v);v.global_position=locations[i];litter.append(v)
		if i==1:
			for j in 8:
				var a:=TAU*j/8.;var b:=TAU*(j+1)/8.
				P.rod(v,"CoiledTwine",Vector3(cos(a)*.24,.04,sin(a)*.15),Vector3(cos(b)*.24,.04,sin(b)*.15),.016,string)
			P.rod(v,"CutEnd",Vector3(.24,.04,.0),Vector3(.48,.04,.12),.012,string)
		else:
			for j in (4 if i==0 else 7):
				var q:=P.box(v,"BentShippingPaper",Vector3(.08*j-.16,.05+.026*(j%2),.045*(j%3)),Vector3(.19,.012,.22),paper if i==0 else carton)
				q.rotation=Vector3(.08*j,.22*i+j*.53,.13 if j%2==0 else -.18)
		fixtures.append(Target.attach(v,"PickUp",Vector3.UP*.09,Vector3(.86,.48,.68),_litter_prompt.bind(i),_tidy.bind(i),1.05))
	refresh()
func busy() -> bool: return is_instance_valid(cargo) or _swinging
func _litter_prompt(i:int) -> String:
	if not director.jobs_open() or busy() or i in record.litter:return ""
	return ["[Удерживать E] Собрать обрывки упаковки","[Удерживать E] Свернуть шпагат","[Удерживать E] Поднять смятую коробку","[Удерживать E] Убрать сор и расчистить ворота"][i]
func _tidy(i:int) -> void:
	if i in record.litter:return
	record.litter.append(i)
	P.sound(self,SNOW if i==3 else RUB,litter[i].global_position,-17.)
	if i==3:
		var passage:Node=director.world.get_node_or_null("Двор/Главные ворота")
		if not passage or not passage.has_method("clear_for_day3"):
			var drift:Node=director.world.find_child("Snowdrift",true,false)
			passage=drift.get_parent() if drift else null
		if passage and passage.has_method("clear_for_day3"):passage.clear_for_day3()
		record.gate_cleared=true
	GameState.report_task_progress("clean_yard",record.litter.size()/4.)
	refresh()
	if record.litter.size()==4:director.finish_job("clean_yard")
	else:director.player.show_temp_hint("Уборка двора: %d из 4"%record.litter.size(),1.5,false,"")
func _wood_prompt(id:String) -> String:
	if not director.jobs_open() or GameState.current_tasks.get("chop_wood",false) or _swinging:return ""
	if director.tree_cargo():return ""
	if id=="Axe":return "[E] Взять топор" if not record.get("axe",false) and not busy() else ""
	if not record.get("axe",false):return ""
	if id=="ChopBlock":
		if is_instance_valid(cargo) and str(record.get("block",""))=="":return "[E] Поставить полено на колоду"
		if not is_instance_valid(cargo) and str(record.get("block",""))!="":return "[E] Разрубить полено"
		return ""
	return "[E] Взять полено" if not busy() and not id in record.split and str(record.get("block",""))!=id else ""
func _work(id:String) -> void:
	var player=director.player
	if id=="Axe":
		record.axe=true;P.sound(self,WOOD,art.get_node("Axe").global_position,-19.)
		_equip(); refresh();return
	if id.begins_with("Log"):
		if cargo or player.held_item:return
		_unequip();cargo=Cargo.new();cargo.routine=self;cargo.source=StringName(id);cargo.item_id="day3_log"
		player.hold_item(cargo)
		cargo.add_child(art.make_held_item(StringName(id)));P.sound(self,WOOD,player.global_position,-19.)
	elif cargo:
		var src:=str(cargo.source);cargo=null;player.consume_held_item();record.block=src
		P.sound(self,WOOD,art.get_node("ChopBlock").global_position,-14.);_equip()
	else:
		if _swinging or str(record.get("block",""))=="":return
		_swinging=true;_equip()
		var swing:=create_tween().set_trans(Tween.TRANS_CUBIC)
		swing.tween_property(_held_axe,"rotation:x",-.74,.28).set_ease(Tween.EASE_OUT)
		swing.tween_property(_held_axe,"rotation:x",.48,.12).set_ease(Tween.EASE_IN)
		await swing.finished
		if not is_instance_valid(director) or GameState.day!=3:return
		var src:=str(record.block)
		if src not in record.split:record.split.append(src)
		record.erase("block");P.sound(self,CHOP,art.get_node("ChopBlock").global_position,-12.,1.+.025*record.split.size())
		_swinging=false;_unequip();GameState.report_task_progress("chop_wood",record.split.size()/4.)
		if record.split.size()==4:director.finish_job("chop_wood")
	refresh()
func _equip() -> void:
	if is_instance_valid(_held_axe) or cargo:return
	_held_axe=art.make_held_item(&"Axe")
	director.player.hand_slot.add_child(_held_axe)
func _unequip() -> void:
	if is_instance_valid(_held_axe):_held_axe.queue_free()
	_held_axe=null
func restore_cargo(_id:StringName, item:Node3D) -> void:
	if item==cargo:cargo=null;refresh()
func refresh() -> void:
	if not is_instance_valid(art):return
	for i in 4:
		var id:="Log%d"%(i+1)
		art.set_source_visible(StringName(id), id not in record.split and str(record.get("block",""))!=id and (not is_instance_valid(cargo) or cargo.source!=StringName(id)))
	art.set_source_visible(&"Axe",not record.get("axe",false))
	art.set_split_count(record.split.size());art.set_block_log(str(record.get("block",""))!="")
	for i in litter.size():litter[i].visible=i not in record.litter
	for t in fixtures:t.sync()
func _physics_process(_dt:float) -> void:
	if is_instance_valid(_held_axe) and not _swinging and director.player.global_position.distance_to(art.get_node("ChopBlock").global_position)>2.7:_unequip()
func _exit_tree() -> void:_unequip()
