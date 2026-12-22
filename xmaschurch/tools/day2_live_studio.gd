extends Node
## Art QA only. Uses the project's own studio, the original demon rig and the
## same child + ornament as the family vision. No game/lighting resources saved.
const STUDIO=preload("res://tools/live_studio.tscn")
const SON=preload("res://scenes/events/day_02/day2_son_gift.gd")
const TREE=preload("res://scenes/events/day_03/day3_tree.gd")
var _m:RefCounted
var _owner:Node
var _folder:=""
var bad:=0
func _ready()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("/"):_folder=arg
	call_deferred("_run")

func _run()->void:
	_m=preload("res://tools/tape_mcp_probe.gd").new()
	if not await _m.open(self):print("DAY2 STUDIO ERROR Runtime MCP did not authenticate");get_tree().quit(2);return
	_owner=STUDIO.instantiate();add_child(_owner);_owner.set_process(false)
	_owner.get_node("UI").hide()
	var cam:=_owner.get_node("Camera") as Camera3D
	cam.environment=cam.environment.duplicate();cam.make_current()
	var donor:Node=_owner.actor
	donor.emotion=3
	await _render_set("window-smile",donor,1.94)
	donor.emotion=2;donor.play_action()
	await _render_set("folded-arms",donor,1.94)
	var widow_index:=-1
	for i in _owner.cards.size():
		if str(_owner.cards[i].resource_path).contains("day1_01_oldwoman"):
			widow_index=_owner.actors.size()+i;break
	if widow_index>=0:
		_owner.select(widow_index)
		await _render_set("widow",_owner.actor,1.55)
	else:bad+=1
	_owner.actor.hide()
	var child:=SON.new();_owner.add_child(child)
	var toy:Node3D=TREE.ornament(0);_owner.add_child(toy);toy.scale=Vector3.ONE*.87
	child.eye=cam;child.gift=toy
	child.gesture();await get_tree().create_timer(.34,false).timeout
	await _render_set("son-offering",child,1.12)
	if not child.gift_at_hand or child.last_grip.distance_to(toy.global_position)>.008:bad+=1
	print("DAY2 LIVE STUDIO RESULTS 4 poses x 5 light rigs, failures=",bad)
	get_tree().quit(int(bad>0))

func _render_set(id:String,actor:Node3D,height:float)->void:
	var cam:=_owner.get_node("Camera") as Camera3D
	var key:=_owner.get_node("Key") as OmniLight3D
	var fill:=_owner.get_node("Fill") as OmniLight3D
	cam.position=Vector3(.13,height*.55,height*1.34)
	cam.look_at(Vector3(0.,height*.52,0.))
	for mode in ["front","side","back","low","moving"]:
		key.light_energy=3.8;fill.light_energy=.27;cam.environment.ambient_light_energy=.33
		match mode:
			"front":key.position=Vector3(.22,1.8,2.1)
			"side":key.position=Vector3(-1.86,1.42,.14)
			"back":key.position=Vector3(-.5,2.0,-1.05);fill.light_energy=.18
			"low":key.position=Vector3(.4,1.35,2.2);key.light_energy=.0;fill.light_energy=.0;cam.environment.ambient_light_energy=.032
			"moving":
				var shift:=create_tween()
				shift.tween_property(key,"position",Vector3(1.72,1.16,1.01),.36)
				await shift.finished
		for i in 3:await get_tree().process_frame
		var cert:Dictionary=await _m.read_node(actor)
		if cert.is_empty() or cert.has("error"):bad+=1
		if DisplayServer.get_name()=="headless" or _folder.is_empty():continue
		await RenderingServer.frame_post_draw
		var save:="user://screenshots/%s-%s.png"%[id,mode]
		var shot:Dictionary=await _m._send("runtime.screenshot",{"image_response_mode":"disk","save_path":save})
		if not shot.has("path") or not FileAccess.file_exists(save):bad+=1;continue
		var f:=Image.load_from_file(save)
		if not f or f.is_empty():bad+=1;continue
		f.save_png(_folder.path_join("%s-%s.png"%[id,mode]))
