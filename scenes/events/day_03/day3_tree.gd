extends Node3D
## A continuous, walk-around decorating job. A toy slot is not a story flag.
const P := preload("res://scenes/events/day_03/day3_props.gd")
const Target := preload("res://scenes/events/day_03/day3_target.gd")
const FIR := preload("res://scenes/props/spruce_a.tscn")
const TINK := preload("res://assets/audio/foley_b/pendant_impact.ogg")
const WOOD := preload("res://assets/audio/foley_b/stool_move.ogg")
const CLICK := preload("res://assets/audio/story_a/candle_match.wav")
const COLORS := ["a33033","a7833d","315968","67425c","b75338","6b8154"]
const BOX := Vector3(1.03,.28,.88)
const SPANS := 3
var record: Dictionary
var story: Node
var points: Array[Vector3]=[]
var targets: Array[StaticBody3D]=[]
var pegs: Array[Node3D]=[]
var attached: Array[Node3D]=[]
var in_box: Array[Node3D]=[]
var holders: Array[Vector3]=[]
var wires: Array[Node3D]=[]
var lanterns: Array[StandardMaterial3D]=[]
var _held:Node3D
var _loose:MeshInstance3D
var _wire_mesh:=ImmediateMesh.new()
var _light:OmniLight3D
var _hot_hook:= -1
var _hooks:Array[MeshInstance3D]=[]
var _hook_targets:Array[Node3D]=[]
var _aimed_brass:StandardMaterial3D
var _hint:StandardMaterial3D
var _wood:StandardMaterial3D
var _green:StandardMaterial3D
var carried:=-1
var wiring:=false
var _presenting:=false

static func ornament(id:int) -> Node3D:
	var base:=Node3D.new()
	base.name="Keepsake%d"%id
	var glass:=P.paint(Color(COLORS[id % COLORS.size()]),.23,.37)
	var gild:=P.paint(Color("beab70"),.39,.46)
	var radius:=.057 if id%3!=1 else .047
	var height:=.116 if id%3!=1 else .151
	P.ball(base,"BlownGlass",Vector3.DOWN*.063,radius,height,glass)
	for side in [-1,1]:
		var arc:=TorusMesh.new()
		arc.inner_radius=radius*.926; arc.outer_radius=radius*.983
		arc.rings=18; arc.ring_segments=6
		P.mesh(base,"GiltBand",arc,Vector3(0,-.063+side*height*.122,0),gild)
	P.cyl(base,"Crimp",Vector3(0,.006,0),.018,.021,gild)
	P.rod(base,"Hanger",Vector3(0,.017,0),Vector3(.005,.060,0),.0025,gild)
	return base

func setup(owner_story:Node, state:Dictionary) -> void:
	story=owner_story; record=state
	if not record.has("toys"): record.toys={}
	if not record.has("wire"): record.wire=0
	_wood=P.paint(Color("765030"))
	_green=P.paint(Color("30382b"),.9)
	_hint=P.paint(Color("ad945a"),.48,.14)
	_aimed_brass=P.paint(Color("d9b474"),.40,.19)
	_aimed_brass.emission_enabled=true;_aimed_brass.emission=Color("ba8a44");_aimed_brass.emission_energy_multiplier=.28
	var fir:=FIR.instantiate() as Node3D
	fir.name="DeliveredSpruce"; fir.scale=Vector3(.244,.186,.244); fir.position.y=.075
	add_child(fir)
	var trunk:=StaticBody3D.new();trunk.name="SolidTrunk";trunk.collision_layer=1;trunk.collision_mask=0;add_child(trunk)
	var collider:=CollisionShape3D.new();var cylinder:=CylinderShape3D.new();cylinder.height=2.26;cylinder.radius=.21
	collider.shape=cylinder;trunk.add_child(collider);collider.position.y=1.13
	var stand:=P.box(self,"CrossFoot1",Vector3(0,.054,0),Vector3(.97,.095,.14),_wood)
	var stand2:=P.box(self,"CrossFoot2",Vector3(0,.075,0),Vector3(.96,.10,.13),_wood)
	stand2.rotation.y=PI*.5
	P.cyl(self,"WaterPot",Vector3(0,.146,0),.175,.23,P.paint(Color("47524b"),.64,.29))
	var wet:=P.paint(Color(.26,.29,.27,.48),.15)
	wet.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	var pool:=P.ball(self,"MeltWater",Vector3(-.24,.018,.19),.37,.012,wet)
	pool.scale.z=.56
	for k in 17:
		var a:=k*2.399
		var pp:=Vector3(cos(a)*(.25+.019*k),.023,sin(a)*(.28+.018*k))
		P.rod(self,"Needle",pp,pp+Vector3(.03*cos(a+.6),.002,.034*sin(a+.6)),.003,_green)
	# Actual opened cardboard tray. Individual ornaments disappear from the carton when worn.
	var kraft:=P.paint(Color("9d7951"),.96)
	P.box(self,"CardboardBottom",BOX-Vector3.UP*.20,Vector3(.60,.032,.43),kraft)
	for side in [-1,1]:
		P.box(self,"CartonWall",BOX+Vector3(side*.29,-.12,0),Vector3(.018,.19,.43),kraft)
		P.box(self,"CartonEnd",BOX+Vector3(0,-.12,side*.206),Vector3(.58,.19,.019),kraft)
		var flap:=P.box(self,"OpenFlap",BOX+Vector3(side*.364,-.024,0),Vector3(.16,.012,.40),kraft)
		flap.rotation.z=side*-.31
	for i in 6:
		var angle:=TAU*i/6.+.18
		var radius:float=[.64,.61,.70,.58,.68,.52][i]
		var pt:=Vector3(sin(angle)*radius,[.93,1.36,1.11,1.57,.99,1.64][i],cos(angle)*radius)
		points.append(pt)
		pegs.append(P.cyl(self,"BranchHook%d"%i,pt,.018,.062,_hint))
		attached.append(null)
		var b:=ornament(i); add_child(b)
		b.position=BOX+Vector3((i%3-1)*.15,-.111,(floori(i/3.)-.5)*.15)
		in_box.append(b)
		var branch:=Target.attach(self,"Branch%d"%i,pt,Vector3(.29,.35,.28),_branch_text.bind(i),_branch.bind(i))
		_register_hook(branch,pegs[i]);targets.append(branch)
	targets.append(Target.attach(self,"ToyCarton",BOX,Vector3(.61,.43,.44),_carton_text,_carton))
	for j in 4:
		var a:=.73+TAU*j/3.
		var r:=.78-.055*j
		var pt:=Vector3(cos(a)*r,.70+j*.29,sin(a)*r)
		holders.append(pt)
		var clip:=Target.attach(self,"WireClip%d"%j,pt,Vector3(.23,.25,.23),_wire_text.bind(j),_wire_clip.bind(j))
		var eye:=TorusMesh.new();eye.inner_radius=.011;eye.outer_radius=.017;eye.rings=12;eye.ring_segments=5
		var ring:=P.mesh(self,"WireGuide%d"%j,eye,pt,_hint);ring.rotation.x=PI*.5;ring.rotation.y=-a
		_register_hook(clip,ring);targets.append(clip)
	targets.append(Target.attach(self,"WireReel",BOX+Vector3(-.55,-.08,.02),Vector3(.35,.36,.35),_reel_text,_reel))
	P.cyl(self,"CardboardReel",BOX+Vector3(-.55,-.13,.02),.105,.13,_green)
	_light=OmniLight3D.new(); _light.name="GarlandWarmBounce"
	_light.light_color=Color("ffb878"); _light.omni_range=4.6; _light.light_energy=0.; add_child(_light); _light.position=Vector3.UP*1.35
	for j in 3: _build_span(j)
	_loose=MeshInstance3D.new(); _loose.name="LooseWire"; _loose.mesh=_wire_mesh; _loose.material_override=_green; add_child(_loose)
	refresh()
func _register_hook(target:Node3D,ring:MeshInstance3D)->void:
	target.set_meta(&"fir_hook",_hooks.size());_hooks.append(ring);_hook_targets.append(target)
	target.within_reach=func():return is_instance_valid(story) and is_instance_valid(story.player) and reachable_from(target,story.player.global_position)
func reachable_from(target:Node3D,feet:Vector3)->bool:
	if not target.has_meta(&"fir_hook"):return true
	var local_feet:=to_local(feet)
	var radial:=Vector2(local_feet.x,local_feet.z)
	var at:=Vector2(target.position.x,target.position.z)
	# The player must actually be on the side of the branch he can reach.
	# Six toy branches and the three cable sectors cannot be done from one spot.
	if radial.length()<.35 or at.normalized().dot(radial.normalized())<.48:return false
	return target.global_position.distance_to(feet+Vector3.UP*1.37)<=1.73
func _focus_hook()->void:
	var requested:=-1
	if is_open() and is_instance_valid(story.player) and (carried>=0 or wiring):
		var hit:Variant=story.player.raycast.get_collider()
		if is_instance_valid(hit) and hit is Node3D and hit.get_parent()==self and hit.has_meta(&"fir_hook") and not hit.get_prompt().is_empty():
			requested=hit.get_meta(&"fir_hook")
	if _hot_hook==requested:return
	if _hot_hook>=0:_hooks[_hot_hook].material_override=_hint;_hooks[_hot_hook].scale=Vector3.ONE
	_hot_hook=requested
	if _hot_hook>=0:_hooks[_hot_hook].material_override=_aimed_brass;_hooks[_hot_hook].scale=Vector3.ONE*1.18

func is_open() -> bool:
	return is_instance_valid(story) and story.jobs_open() and not bool(record.get("tree_done",false))
func _carton_text() -> String:
	if not is_open() or wiring or story.other_cargo(): return ""
	if carried>=0:return "[E] Вернуть игрушку в коробку"
	return "[E] Взять игрушку" if record.toys.size()<6 else ""
func _carton() -> void:
	if carried>=0: _set_hand(-1)
	else:
		for id in 6:
			if id not in record.toys.values():_set_hand(id);break
	P.sound(self,WOOD,to_global(BOX),-29.,1.3)
	refresh()
func _branch_text(i:int) -> String:
	if not is_open() or wiring or story.other_cargo():return ""
	if record.toys.has(i):
		return "[E] Снять игрушку" if carried<0 else ""
	return "[E] Повесить игрушку" if carried>=0 else ""
func _branch(i:int) -> void:
	if record.toys.has(i):
		if carried>=0:return
		var toy:=int(record.toys[i]); record.toys.erase(i); _set_hand(toy)
	elif carried>=0:
		record.toys[i]=carried; _set_hand(-1)
	P.sound(self,TINK,to_global(points[i]),-20.,1.10+.035*i)
	refresh()
	if is_instance_valid(attached[i]):
		attached[i].rotation.z=-.23
		var swing:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		for angle in [.15,-.095,.052,-.018,0.]:swing.tween_property(attached[i],"rotation:z",angle,.23)
	_progress()
func _set_hand(id:int) -> void:
	carried=id
	if is_instance_valid(_held): _held.queue_free()
	_held=null
	if id>=0 and is_instance_valid(story.player):
		_held=ornament(id); story.player.hand_slot.add_child(_held)
		_held.position=Vector3(-.035,.025,-.10)
func _reel_text() -> String:
	if not is_open() or record.toys.size()!=6 or carried>=0 or story.other_cargo():return ""
	return "[E] Оставить конец провода" if wiring else "[E] Взять конец гирлянды"
func _reel() -> void:
	wiring=not wiring; refresh()
func _wire_text(j:int) -> String:
	if not is_open() or not wiring or j != int(record.wire):return ""
	return "[E] Зацепить первый конец" if j==0 else "[E] Закрепить участок %d/3"%j
func _wire_clip(j:int) -> void:
	if j!=int(record.wire) or not wiring:return
	record.wire=j+1
	P.sound(self,CLICK,to_global(holders[j]),-25.,1.14)
	if j==SPANS:
		wiring=false; record.tree_done=true; _presenting=true
		_illuminate()
	refresh(); _progress()
func _progress() -> void:
	if bool(record.get("tree_done",false)):
		if not _presenting:return
		await get_tree().create_timer(1.45,false).timeout
		_presenting=false
		if is_instance_valid(story):story.finish_job("decorate_tree")
	else:
		GameState.report_task_progress("decorate_tree",(record.toys.size()+maxi(0,int(record.wire)-1))/9.)
func _curve(j:int,t:float) -> Vector3:
	var a:=.73+TAU*(j+t)/3.
	var radius:=.78-.055*(j+t)
	return Vector3(cos(a)*radius,.70+(j+t)*.29-sin(PI*t)*.075,sin(a)*radius)
func _build_span(j:int) -> void:
	var s:=Node3D.new(); s.name="WiredSpan%d"%j; add_child(s); wires.append(s)
	for k in 14:
		P.rod(s,"Flex",_curve(j,k/14.),_curve(j,(k+1)/14.),.008,_green)
	for k in 6:
		var pt:=_curve(j,(k+.5)/6.)
		var lightmat:=P.paint(Color(["e3ae69","bb514b","bcaa70","c78362"][(j*2+k)%4]),.26,.22)
		lanterns.append(lightmat)
		P.ball(s,"GlassBulb",pt-Vector3.UP*.03,.024,.069,lightmat)
func _illuminate() -> void:
	var tw:=create_tween()
	for mat in lanterns:
		tw.tween_callback(func(): mat.emission_enabled=true;mat.emission=mat.albedo_color;mat.emission_energy_multiplier=1.75)
		tw.tween_interval(.04)
	tw.parallel().tween_property(_light,"light_energy",.85,.72)
func refresh() -> void:
	for i in 6:
		in_box[i].visible=i!=carried and i not in record.toys.values()
		if record.toys.has(i) and not is_instance_valid(attached[i]):
			var o:=ornament(int(record.toys[i]));add_child(o);o.position=points[i]-Vector3.UP*.055;attached[i]=o
		elif not record.toys.has(i) and is_instance_valid(attached[i]):
			attached[i].queue_free(); attached[i]=null
		pegs[i].visible=carried>=0 and not record.toys.has(i)
	for j in 3:wires[j].visible=int(record.wire)>j+1
	if bool(record.get("tree_done",false)) and not _presenting:
		_light.light_energy=.85
		for mat in lanterns:mat.emission_enabled=true;mat.emission=mat.albedo_color;mat.emission_energy_multiplier=1.75
	for target in targets: target.sync()
func _process(_dt:float) -> void:
	_focus_hook()
	if not wiring or not is_instance_valid(story) or not is_instance_valid(story.player):
		if is_instance_valid(_loose): _loose.hide()
		return
	var start:Vector3=holders[clampi(int(record.wire)-1,0,3)] if record.wire>0 else BOX
	var end:=to_local(story.player.hand_slot.global_position)
	if end.distance_to(start)>3.2:
		wiring=false; _loose.hide(); refresh();return
	# Draw a slack local cord to hand, separate from the three fixed arcs.
	var m:=_wire_mesh
	m.clear_surfaces();m.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var v0:=Vector2(start.x,start.z);var v1:=Vector2(end.x,end.z)
	var delta_angle:=angle_difference(v0.angle(),v1.angle())
	for i in 13:
		var t:=i/12.;var pt:=start.lerp(end,t)
		if absf(delta_angle)>PI*.34:
			# Follow the near arc, never draw a taut chord through the trunk.
			var arc:=Vector2.from_angle(v0.angle()+delta_angle*t)*lerpf(v0.length(),v1.length(),t)
			pt.x=arc.x;pt.z=arc.y
		m.surface_add_vertex(pt-Vector3.UP*sin(PI*t)*.13)
	m.surface_end();_loose.show()
