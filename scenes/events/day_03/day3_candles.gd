extends Node3D
## One registry entry controls a real flame/group plus its actual light contribution.
## The portable extinguishing poles for the two ceiling crowns stand at floor level.
const P:=preload("res://scenes/events/day_03/day3_props.gd")
const Target:=preload("res://scenes/events/day_03/day3_target.gd")
const MATCH:=preload("res://assets/audio/story_a/candle_match.wav")
const BREATH:=preload("res://assets/audio/story_a/intro_breath.ogg")
var d:Node
var r:Dictionary
var groups:Dictionary={}
var targets:Array[StaticBody3D]=[]
var _wick_mat:StandardMaterial3D
var _drifting:Array[Node3D]=[]
var _rests:Array[float]=[]
var _phase:=0.
var _former_parent:Node3D
var _legacy:Dictionary={}
var _owners:Dictionary={}
var _captured:Dictionary={}
var _layers:Dictionary={}
func _remember(node:Node3D)->void:
	if not _captured.has(node):_captured[node]=node.visible
func setup(story:Node, state:Dictionary) -> void:
	d=story;r=state
	if not r.has("out"):r.out=[]
	var furn:=d.world.get_node("Храм/Мебель") as Node3D
	_wick_mat=P.paint(Color("f6ab60"),.73,0.,1.35)
	for name_:String in ["Свеча на аналое","Свеча слева","Свеча справа"]:
		var candle=furn.find_child(name_,true,false)
		if not candle:continue
		var pos:Vector3=candle.get_node("Flame").global_position
		_layers[candle]=candle.collision_layer
		_register(name_,pos,candle.global_position+Vector3.UP*.32, [candle.get_node("Flame")], [candle.get_node("Light")], candle)
	for i in 4:
		var name_:String=["Свеча у входа слева","Свеча у входа справа","Канделябр слева","Канделябр справа"][i]
		var host:=furn.get_node_or_null(name_) as Node3D
		if not host:continue
		var intro:=d.world.get_node("Дни/День 0/Вступление/Flames") as Node3D
		var markers:=intro.get_node("Columns" if i<2 else "Side").get_children()
		var positions:Array[Vector3]=[]
		for marker:Node3D in markers:
			if signf(marker.global_position.x)==signf(host.global_position.x):positions.append(marker.global_position)
		if positions.is_empty():continue
		var pos:=Vector3.ZERO
		var flames:Array=[]
		for where:Vector3 in positions:
			pos+=where
			var flame:=P.ball(self,"Flame",to_local(where),.025,.090,_wick_mat)
			flames.append(flame);_drifting.append(flame);_rests.append(randf()*4.)
		pos/=positions.size()
		var light:=_light(pos, .38 if i<2 else .74)
		# Mesh colliders fill the side stands. Put their short hand-snuffers
		# on the near side of the brass rim, not inside the original asset.
		var handle:=Vector3(pos.x, minf(pos.y,1.48),pos.z)
		if i>=2:
			handle+=Vector3(-signf(pos.x)*.27,-.10,.56)
			P.rod(self,"StandSnuffer",to_local(handle-Vector3(.03,.17,.03)),to_local(handle+Vector3(.06,.19,-.09)),.014,P.paint(Color("7d684e"),.57,.46))
			P.cyl(self,"StandSnufferCap",to_local(handle+Vector3(.06,.18,-.09)),.048,.064,P.paint(Color("a58a67"),.49,.55))
		_register(name_,pos,handle,flames,[light])
	var crowns:Node=d.world.find_child("CrownFlames",true,false)
	if crowns:
		var children=crowns.get_children()
		for i in children.size():
			var flame=children[i] as MeshInstance3D
			if not flame or not flame.mesh:continue
			var pos:Vector3=flame.to_global(flame.mesh.get_aabb().get_center())
			var rest:=Vector3(.88,.03,pos.z+.18)
			var wood:=P.paint(Color("755f43"))
			P.rod(self,"CrownSnufferPole",to_local(rest),to_local(rest+Vector3(.09,1.29,.085)),.025,wood)
			P.cyl(self,"SnufferBell",to_local(rest+Vector3(.13,1.29,.085)),.066,.083,P.paint(Color("8d7757"),.53,.55))
			var crown_key:=d.world.get_node_or_null("%Здание/Lighting/CrownFront" if pos.z>0.0 else "%Здание/Lighting/CrownRear") as Light3D
			_register("Паникадило %d"%(i+1),pos,rest+Vector3(.07,1.02,.07),[flame],[crown_key] if crown_key else [_light(pos,.64)])
	_former_parent=d.world.get_node_or_null("Дни/День 3/Ночь/Финал/Candles")
	if _former_parent:
		for pillar:Node3D in _former_parent.get_children():
			var id:="Подсвечник %d"%(_legacy.size()+1)
			_legacy[id]=pillar
			var where:Vector3=pillar.get_node("Flame").global_position
			_register(id,where,pillar.global_position+Vector3.UP*.90,[pillar.get_node("Flame")],[pillar.get_node("Light")])
	var table:=d.world.get_node_or_null("Храм/Мебель/Стол со свечами/VotiveLight") as Light3D
	var lectern:=d.world.get_node_or_null("%Свет свечей") as Light3D
	if table:_remember(table)
	if lectern:_remember(lectern)
	refresh()
func _light(where:Vector3,level:float)->OmniLight3D:
	var l:=OmniLight3D.new();l.light_color=Color("ffaf68");l.omni_range=3.3;l.light_energy=level;l.light_specular=.24
	add_child(l);l.global_position=where;return l
func _register(id:String,position_g:Vector3,target_g:Vector3, flames:Array,lights:Array,native:Node=null) -> void:
	for o:Node3D in flames+lights:_remember(o)
	groups[id]={"flames":flames,"lights":lights,"native":native,"source":position_g}
	var dims:=Vector3(.4,.56,.4) if native else Vector3(.64,.75,.62)
	targets.append(Target.attach(self,"Snuff%d"%groups.size(),to_local(target_g),dims,_prompt.bind(id),_toggle.bind(id),.65))
func extinguished()->bool: return not groups.is_empty() and r.get("out",[]).size()==groups.size()
func _prompt(id:String)->String:
	if not d.red_available() or not r.get("red_read",false):return ""
	if GameState.phase==GameState.Phase.NIGHT:
		if r.get("route","")!="gates" or r.get("praise_started",false):return ""
		return "[Удерживать E] Зажечь свечу и отказаться от поручений" if _legacy.has(id) else ""
	return "[Удерживать E] Зажечь снова" if id in r.out else "[Удерживать E] Погасить свечи" if id.begins_with("Паникадило") or id.begins_with("Канделябр") else "[Удерживать E] Погасить свечу"
func _toggle(id:String)->void:
	if GameState.phase==GameState.Phase.NIGHT:
		if not _legacy.has(id):return
		# This is the very same prop, not a relight notification on a substitute model.
		var original:Node=_legacy[id]
		d.choose_old_route()
		if original and original._active:original.hold_interact()
		return
	var was_out:bool=id in r.out
	if was_out:r.out.erase(id)
	else:r.out.append(id)
	var pos:Vector3=groups[id].source
	P.sound(self,MATCH if was_out else BREATH,pos,-20. if was_out else -24.,1.17)
	if not was_out:
		var smoke:=Node3D.new();add_child(smoke);smoke.global_position=pos
		var fog:=P.paint(Color(.43,.44,.47,.33));fog.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA;fog.cull_mode=BaseMaterial3D.CULL_DISABLED
		for j in 3:
			var puff:=P.ball(smoke,"Wisp",Vector3(.008*j,.04+j*.035,0),.017+j*.004,.062,fog)
			puff.rotation.z=.14*j
		var rise:=create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
		rise.tween_property(smoke,"position",smoke.position+Vector3(.075,.24,.038),.85)
		rise.tween_property(fog,"albedo_color:a",0.,.85)
		rise.chain().tween_callback(smoke.queue_free)
	r.all_dark=extinguished()
	refresh();d.updated()
func refresh()->void:
	var old:bool=GameState.phase==GameState.Phase.NIGHT and r.get("route","old")=="old"
	for id:String in _legacy:
		var pillar:Node3D=_legacy[id]
		if old and pillar.get_parent()==self:pillar.reparent(_former_parent,true)
		elif not old and pillar.get_parent()!=self:
			pillar.reparent(self,true);pillar.visible=true
			pillar.collision_layer=0
			for body in pillar.get_node("Model").find_children("*","StaticBody3D",true,false):
				body.collision_layer=1;body.collision_mask=1
	visible=not old
	for id:String in groups:
		if old and _legacy.has(id):continue
		var g:Dictionary=groups[id]
		var lit:bool=not old and id not in r.out
		if is_instance_valid(g.native):
			# Make the existing lectern/table meshes the moment-to-moment source of truth.
			g.native.set_lit(lit)
			if d.red_available() and r.get("red_read",false) and not old:g.native.collision_layer=0
			else:g.native.collision_layer=2
		for v:Node3D in g.flames:v.visible=lit
		for l:Light3D in g.lights:l.visible=lit
	var ambient:=d.world.get_node_or_null("Храм/Мебель/Стол со свечами/VotiveLight") as Light3D
	var lectern:=d.world.get_node_or_null("%Свет свечей") as Light3D
	if lectern:lectern.visible=not old and "Свеча на аналое" not in r.out
	if ambient:ambient.visible=not old and ("Свеча слева" not in r.out or "Свеча справа" not in r.out)
	for t in targets:t.sync()
func restore()->void:
	for id:String in _legacy:
		var pillar:Node3D=_legacy[id]
		if is_instance_valid(pillar) and is_instance_valid(_former_parent) and pillar.get_parent()==self:
			pillar.reparent(_former_parent,true);pillar.set_active(false)
	for key in _captured:
		if is_instance_valid(key) and not is_ancestor_of(key):key.visible=_captured[key]
	for wrapper in _layers:
		if is_instance_valid(wrapper):wrapper.collision_layer=_layers[wrapper]
func _process(dt:float)->void:
	_phase+=dt
	var draft:float=1. if r.get("door_open",false) else .14
	for j in _drifting.size():
		var f:=_drifting[j]
		if f.visible:f.rotation.z=lerpf(f.rotation.z,(-.17+sin(_phase*4.+_rests[j])*.075)*draft,minf(dt*3.,1.))
