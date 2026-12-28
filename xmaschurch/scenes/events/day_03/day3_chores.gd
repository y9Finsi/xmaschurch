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
	director.player.hand_occupancy_changed.connect(_on_hand_occupancy_changed)
	for key in ["split","litter"]:
		if not record.has(key):record[key]=[]
	for id in ["Axe","ChopBlock","Log1","Log2","Log3","Log4"]:
		var marker:=art.get_node(("Logs/" if id.begins_with("Log") else "")+id) as Node3D
		var shift:=Vector3(0,.28,0) if id=="Axe" else (Vector3.UP*.48 if id=="ChopBlock" else Vector3.UP*.13)
		fixtures.append(Target.attach(self,id,to_local(marker.global_position+shift),Vector3(.39,.45,.44),_wood_prompt.bind(id),_work.bind(id)))
	if GameState.day == 4:
		refresh()
		return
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
func _hands_free() -> bool:
	return is_instance_valid(director) and is_instance_valid(director.player) and director.player.hands_available(self)
func _has_log() -> bool:
	return is_instance_valid(cargo) and director.player.held_item == cargo
func _litter_prompt(i:int) -> String:
	if not director.jobs_open() or _swinging or not _hands_free() or i in record.litter:return ""
	return ["[Удерживать E] Собрать обрывки упаковки","[Удерживать E] Свернуть шпагат","[Удерживать E] Поднять смятую коробку","[Удерживать E] Убрать сор и расчистить ворота"][i]
func _tidy(i:int) -> void:
	if _litter_prompt(i).is_empty():return
	_unequip()
	record.litter.append(i)
	P.sound(self,SNOW if i==3 else RUB,litter[i].global_position,-17.)
	if i==3:
		var passage:Node=director.world.get_node_or_null("Двор/Главные ворота")
		if not passage or not passage.has_method("clear_for_day3"):
			var drift:Node=director.world.find_child("Snowdrift",true,false)
			passage=drift.get_parent() if drift else null
		if passage and passage.has_method("clear_for_day3"):passage.clear_for_day3()
		record.gate_cleared=true
	var finished:bool=record.litter.size()==4
	if not finished:GameState.report_task_progress("clean_yard",record.litter.size()/4.)
	refresh()
	if finished:director.finish_job("clean_yard")
	else:director.player.show_temp_hint("Уборка двора: %d из 4"%record.litter.size(),1.5,false,"")
func _wood_prompt(id:String) -> String:
	if not director.jobs_open() or GameState.current_tasks.get("chop_wood",false) or _swinging:return ""
	var block_free := str(record.get("block", "")).is_empty()
	var held_log := _has_log()
	if id == "Axe":
		return "[E] Взять топор" if not record.get("axe", false) and _hands_free() else ""
	if not record.get("axe", false):return ""
	if id == "ChopBlock":
		if held_log and block_free:return "[E] Поставить полено на колоду"
		if _hands_free() and not block_free:return "[E] Разрубить полено"
		return ""
	# Taking another log with an occupied block creates a dead end: the
	# first log cannot be cut, and there is nowhere to place the one in hand.
	return "[E] Взять полено" if _hands_free() and block_free and id not in record.split else ""
func _work(id:String) -> void:
	if _wood_prompt(id).is_empty():return
	var player: Node = director.player
	if id == "Axe":
		if not _equip():return
		record.axe = true
		P.sound(self, WOOD, art.get_node("Axe").global_position, -19.)
		_stow_presented_axe(_held_axe)
		refresh()
		return
	if id.begins_with("Log"):
		_unequip()
		var carrier := Cargo.new()
		carrier.routine = self
		carrier.source = StringName(id)
		carrier.item_id = "day3_log"
		if not player.hold_item(carrier):
			carrier.free()
			return
		cargo = carrier
		cargo.add_child(art.make_held_item(StringName(id)))
		P.sound(self, WOOD, player.global_position, -19.)
	elif _has_log():
		record.block = str(cargo.source)
		cargo = null
		player.consume_held_item()
		P.sound(self, WOOD, art.get_node("ChopBlock").global_position, -14.)
	else:
		if not _equip():return
		_swinging = true
		_sync_hand_targets()
		var swing := create_tween().set_trans(Tween.TRANS_CUBIC)
		var windup:Transform3D = art.axe_windup_pose()
		swing.tween_property(_held_axe, "transform", windup, .28).set_ease(Tween.EASE_OUT)
		swing.tween_method(Callable(art, "axe_swing_step").bind(_held_axe, windup), 0.0, 1.0, .12).set_ease(Tween.EASE_IN)
		await swing.finished
		_swinging = false
		_unequip()
		if not is_instance_valid(director) or GameState.day not in [3, 4]:return
		var src := str(record.block)
		if src not in record.split:record.split.append(src)
		record.erase("block")
		P.sound(self, CHOP, art.get_node("ChopBlock").global_position, -12., 1. + .025 * record.split.size())
		if record.split.size() == 4:director.finish_job("chop_wood")
		else:GameState.report_task_progress("chop_wood", record.split.size() / 4.)
	refresh()
func _stow_presented_axe(sample: Node3D) -> void:
	await get_tree().create_timer(.75, false).timeout
	if is_instance_valid(sample) and sample == _held_axe and not _swinging:
		_unequip()
func _equip() -> bool:
	if is_instance_valid(_held_axe):return true
	if not director.player.claim_scripted_hands(self):return false
	_held_axe = art.make_held_item(&"Axe")
	director.player.hand_slot.add_child(_held_axe)
	return true
func _unequip() -> void:
	if is_instance_valid(_held_axe):
		_held_axe.hide()
		_held_axe.queue_free()
	_held_axe = null
	if is_instance_valid(director) and is_instance_valid(director.player):
		director.player.release_scripted_hands(self)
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
	_sync_hand_targets()
func _on_hand_occupancy_changed() -> void:
	_sync_hand_targets.call_deferred()
func _sync_hand_targets() -> void:
	for t in fixtures:
		if is_instance_valid(t):t.sync()
func _physics_process(_dt:float) -> void:
	if is_instance_valid(_held_axe) and not _swinging and GameState.current_tasks.get("chop_wood",false):_unequip()
func _exit_tree() -> void:_unequip()
