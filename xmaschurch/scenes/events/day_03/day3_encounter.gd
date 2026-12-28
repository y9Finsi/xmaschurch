extends Node3D
## The same actress stages two distinct visits. All input/camera ownership is local and reversible.
const DEMON:=preload("res://scenes/characters/demon_girl_3d.tscn")
const P:=preload("res://scenes/events/day_03/day3_props.gd")
const Eyes:=preload("res://scenes/events/day_03/day3_eye_cover.gd")
const UI:=preload("res://scenes/ui/tape_ui.gd")
const CLOTH:=preload("res://assets/audio/foley_b/cloth_layers.ogg")
const METAL:=preload("res://assets/audio/foley_b/cross_metal.ogg")
signal answered(value:bool)
var d:Node
var r:Dictionary
var p:Node
var actress:Node3D
var key:OmniLight3D
var _layer:CanvasLayer
var _eyes:Control
var _choice:CanvasLayer
var locked:=false
var _prior:Dictionary={}
var _wind:AudioStreamPlayer3D
var _wind_level:=0.
var _wind_tw:Tween
var _key_energy:=0.
var _lens:Camera3D
func setup(director:Node, record:Dictionary)->void:
	d=director;r=record;p=d.player;_lens=p.get_node("Camera3D");_wind=d.world.get_node_or_null("%Ветер")
func _spawn(at:Vector3,intensity:float,look:int)->void:
	if is_instance_valid(actress):actress.queue_free()
	actress=DEMON.instantiate();actress.name="Demoness";actress.world_height=1.88;actress.emotion=look;actress.cinematic_blink=true
	add_child(actress);actress.global_position=at
	if not is_instance_valid(key):
		key=OmniLight3D.new();key.name="LocalBounce";key.light_color=Color("d6b4a1");key.omni_range=2.8;key.light_specular=.29;add_child(key)
	_key_energy=intensity;key.global_position=at+Vector3(-.48,1.75,.56);key.light_energy=_key_energy
func _alpha(amount:float)->void:
	if not is_instance_valid(actress):return
	if actress.get("_material") is BaseMaterial3D:
		var m:BaseMaterial3D=actress.get("_material");var c:=m.albedo_color;c.a=amount;m.albedo_color=c
	if is_instance_valid(key):key.light_energy=_key_energy*amount
func _lock()->void:
	if locked:return
	locked=true
	_prior={"move":p.can_move,"look":p._look_enabled,"hide":p._interaction_hidden,"mouse":Input.mouse_mode,"cross":p.crosshair.visible,"pause":p.allows_scripted_pause(),"fov":_lens.fov}
	d._sync_goal()
	p.set_scripted_pause_allowed(true)
	p.velocity=Vector3.ZERO;p.can_move=false;p.set_look_enabled(false);p.set_interaction_hidden(true)
	p.crosshair.hide();p.lock_interact_until_released()
	if _wind:_wind_level=_wind.volume_db
func _release()->void:
	if not locked:return
	locked=false
	if is_instance_valid(_lens) and _prior.has("fov"):_lens.fov=_prior.fov
	if is_instance_valid(d) and d._boot:d._sync_goal()
	if is_instance_valid(_wind):
		if _wind_tw:_wind_tw.kill()
		_wind.volume_db=_wind_level
	if is_instance_valid(_choice):_choice.queue_free();_choice=null
	if is_instance_valid(_layer):_layer.queue_free();_layer=null
	if is_instance_valid(p):
		p.set_scripted_pause_allowed(_prior.pause);p.set_look_enabled(_prior.look);p.set_interaction_hidden(_prior.hide);p.can_move=_prior.move
		p.crosshair.visible=_prior.cross and TapePreferences.aim and not p._hud_suppressed
		p.lock_interact_until_released();Input.mouse_mode=_prior.mouse
func _gust(to:float,span:float)->void:
	if not _wind:return
	if _wind_tw:_wind_tw.kill()
	_wind_tw=create_tween();_wind_tw.tween_property(_wind,"volume_db",to,span)
func _wait(s:float)->void:await get_tree().create_timer(s,false).timeout
func _line(text:String,who:String)->void:
	p.lock_interact_until_released()
	await p.say_manual_line(text,who)
func _answer(b:bool)->void:
	if not is_instance_valid(_choice) or get_tree().paused:return
	_choice.queue_free();_choice=null; Input.mouse_mode=Input.MOUSE_MODE_CAPTURED;p.lock_interact_until_released()
	answered.emit(b)
## Place the visitor on the same supported roof platform on any legal approach.
## Check feet and a clear face line before choosing; the player never moves.
func _roof_stance()->Vector3:
	var authored:=Vector3(.52,18.37,1.62)
	var base:Vector3=p.global_position
	if absf(base.y-authored.y)>.5:return authored
	var back:Vector3=p.global_basis.z;back.y=0.;back=back.normalized()
	var side:=Vector3(back.z,0.,-back.x)
	var space:PhysicsDirectSpaceState3D=p.get_world_3d().direct_space_state
	var options:Array[Vector3]=[]
	for dist:float in [1.88,2.23,1.62]:
		for lateral:float in [.36,-.36,.15,-.15,.0]:
			options.append(base+back*dist+side*lateral)
	options.append(authored)
	for point:Vector3 in options:
		var support:=space.intersect_ray(PhysicsRayQueryParameters3D.create(point+Vector3.UP*.60,point+Vector3.DOWN*.75,1,[p.get_rid()]))
		if support.is_empty() or support.normal.y<.74 or absf(support.position.y-base.y)>.34:continue
		var planted:Vector3=support.position+Vector3.UP*.012
		var eyeline:=PhysicsRayQueryParameters3D.create(p.head.global_position,planted+Vector3.UP*1.58,1,[p.get_rid()])
		if space.intersect_ray(eyeline).is_empty():return planted
	return authored
func roof()->void:
	if locked or r.get("roof_answer","")!="":return
	_lock();_spawn(_roof_stance(),.63,1)
	# Keep the visitor out of peripheral view until the hands lift.
	actress.hide()
	var beats=d.world.get_node_or_null("События двора")
	if beats and beats.has_method("end_ladder_reveal"):beats.end_ladder_reveal()
	P.sound(self,METAL,p.global_position+Vector3.UP*1.2,-17.,.86)
	await _wait(.62)
	_layer=CanvasLayer.new();_layer.name="ForeignHandsAtEyes";_layer.layer=0;add_child(_layer)
	_eyes=Eyes.new();_layer.add_child(_eyes)
	P.sound(self,CLOTH,p.to_global(Vector3(.18,1.56,.24)),-15.,1.03)
	_gust(_wind_level-11.,.48)
	var close:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	close.tween_property(_eyes,"amount",1.,.63)
	await _wait(.36)
	# Couple the reveal to the actual last printed word rather than a timer:
	# fast reveal, accessibility text speed and a long reading pause all work.
	p.lock_interact_until_released()
	p.show_manual_caption("Дорогой, угадай кто?","Демонесса")
	var last_word:int=maxi(0,p.hint_label.text.rfind("кто"))+1
	while p._hint_manual and (get_tree().paused or (p.hint_label.visible_characters>=0 and p.hint_label.visible_characters<last_word)):
		await get_tree().physics_frame
	close.kill()
	var reopen:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	reopen.tween_property(_eyes,"amount",.35,.43)
	_gust(_wind_level,.48)
	await p.wait_for_manual_caption()
	reopen.kill()
	var peel:=create_tween().set_trans(Tween.TRANS_SINE);peel.tween_property(_eyes,"amount",0.,.38)
	actress.show()
	var destination:Vector3=actress.global_position+Vector3.UP*1.35
	var v:Vector3=p.head.global_position.direction_to(destination)
	var yaw:=atan2(-v.x,-v.z)
	var yaw0:float=p.rotation.y
	var turn:=create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	turn.tween_property(p,"rotation:y",yaw0+angle_difference(yaw0,yaw),.96)
	turn.tween_property(p.head,"rotation",Vector3(asin(clampf(v.y,-1.,1.)),0,0),.96)
	turn.tween_property(_lens,"fov",float(_prior.fov)*.84,.96)
	await turn.finished
	_layer.queue_free();_layer=null;actress.motion_cue(.35,.75)
	var agree:bool=GameState.bath_answer==GameState.BathAnswer.ACCEPT
	await _line("Ты?! Я чуть не сорвался!" if agree else "Я же сказал, оставь меня!","ГГ")
	actress.emotion=2
	await _line("Опять ты вопишь! Я же говорила, что приду. Неужели не ждал?","Демонесса")
	await _line("Ты обещала вернуть меня домой. Чего ты от меня хочешь?" if agree else "Я не хочу иметь с тобой ничего общего. Что тебе надо?","ГГ")
	actress.emotion=1
	await _line("Я хочу предложить тебе то, о чём ты даже мечтать не мог!","Демонесса")
	Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	_choice=UI.choices(self,"", [["Убирайся ты уже!",_answer.bind(false)],["И что ты можешь предложить?",_answer.bind(true)]],true,"ГГ")
	var wants:bool=await answered
	actress.emotion=3 if wants else 1;actress.set_look(Vector2(.03,-.01) if wants else Vector2(-.64,-.08))
	await _line("Я покажу тебе сегодня" if wants else "Как знаешь","Демонесса")
	await _wait(.42);_gust(_wind_level+2.,.48)
	await _dissolve();_release()
	if str(r.get("roof_answer","")).is_empty():
		r.roof_answer="curious" if wants else "refuse"
		GameState.apply_deltas(int(wants),int(not wants))
		GameState.complete_task("fix_cross")
	d.updated();p.show_temp_hint("Крест закреплён. Спущусь по лестнице и вернусь в храм.",3.)
func wait_in_nave(at:Vector3)->void:
	if is_instance_valid(actress) or r.get("praised",false):return
	_spawn(at,.49,1)
func seen_in_nave()->bool:
	if not is_instance_valid(actress) or not is_instance_valid(_lens):return false
	var face:Vector3=actress.global_position+Vector3.UP*1.52
	if _lens.is_position_behind(face):return false
	var uv:=_lens.unproject_position(face)/_lens.get_viewport().get_visible_rect().size
	if uv.x<.08 or uv.x>.92 or uv.y<.04 or uv.y>.91:return false
	var trace:=PhysicsRayQueryParameters3D.create(_lens.global_position,face,1,[p.get_rid()])
	return p.get_world_3d().direct_space_state.intersect_ray(trace).is_empty()
func praise()->void:
	if locked or r.get("praised",false) or not is_instance_valid(actress):return
	_lock();r.praise_started=true
	var toward:Vector3=p.global_position-actress.global_position;toward.y=0.
	var target:Vector3=actress.global_position+toward.normalized()*clampf(toward.length()-1.3,0.,.20)
	var nearest:=INF;var wick:=Vector3.ZERO
	for entry:Dictionary in d.candles.groups.values():
		var at:Vector3=entry.source
		var distance:=actress.global_position.distance_squared_to(at)
		if at.y<2.4 and distance<nearest:nearest=distance;wick=at
	if nearest<INF:
		var left_or_right:=signf(_lens.unproject_position(wick).x-_lens.unproject_position(actress.global_position+Vector3.UP*1.5).x)
		actress.set_look(Vector2(.56*left_or_right,.22))
	var step:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT);step.tween_property(actress,"global_position",target,.52)
	await step.finished
	actress.set_look(Vector2(0.,-.045))
	await _line("А говорил — убирайся. И всё-таки открыл." if r.get("roof_answer","")=="refuse" else "Ты всё-таки меня послушал. Даже калитку открыл.","Демонесса")
	await _line("Ты обещала показать мне дом.","ГГ")
	actress.emotion=3
	await _line("Помню, дорогой. Сегодня ночью я покажу тебе то, что ты так хочешь увидеть.","Демонесса")
	await _wait(.40);await _dissolve();_release()
	r.praised=true;r.erase("praise_started");d.tree_sway();d.updated()
func _dissolve()->void:
	var tween:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(_alpha,1.,0.,.73)
	if is_instance_valid(_lens) and _prior.has("fov"):
		tween.parallel().tween_property(_lens,"fov",float(_prior.fov),.73)
	await tween.finished
	remove_actress()
func remove_actress()->void:
	if is_instance_valid(actress):actress.queue_free()
	actress=null
	if is_instance_valid(key):key.light_energy=0.
func cancel()->void:
	r.erase("praise_started");_release();remove_actress()
func _exit_tree()->void:_release()
