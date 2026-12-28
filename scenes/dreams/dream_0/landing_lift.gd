extends StaticBody3D
## Upper landing optional cut-through to the downstairs lobby; never a story gate.
const MODEL := preload("res://assets/world_rework_art/dream_0/lift_module/landing_lift.glb")
const STEEL := preload("res://assets/materials/finish_library/forged_iron.tres")
const BOARD := preload("res://assets/materials/finish_library/porch_timber.tres")
const STONE := preload("res://assets/materials/panelka_pack/porch_poured.tres")
var left:Node3D
var right:Node3D
var gate:CollisionShape3D
var panel:StaticBody3D
var warm:OmniLight3D
var opened:=false
var busy:=false
var flow:Node
class CarPanel extends StaticBody3D:
	var lift:StaticBody3D
	func get_prompt()->String: return "[E] На первый этаж" if lift!=null and lift.opened and not lift.busy else ""
	func interact(actor:Node=null)->void:
		if lift!=null: lift.ride(actor)
func _ready()->void:
	flow=get_parent()
	while flow!=null and not flow.has_method("_warp_player"): flow=flow.get_parent()
	var old:=get_parent().get_node_or_null("Stairwell/ApartmentDoor") as Node3D
	if old:old.hide()
	var backing:=get_parent().get_node_or_null("RearSolid") as Node3D
	if backing:backing.position.z=8.08
	var door:=MODEL.instantiate() as Node3D
	door.position=Vector3(1.48,0,0);door.rotation.y=PI;door.scale.x=.987
	add_child(door)
	left=door.find_child("LeafWest",true,false);right=door.find_child("LeafEast",true,false)
	# Keep the functional authored sliding leaves but retire the previous
	# illustrated red-striped wall; this building's concrete defines the surround.
	var former_surround:=door.find_child("ShaftFace",true,false) as Node3D
	if former_surround: former_surround.hide()
	for side:float in [-1.,1.]:
		_box(Vector3(side*.72,1.08,.04),Vector3(.28,2.18,.16),STEEL,false)
	_box(Vector3(0,2.19,.04),Vector3(1.70,.20,.16),STEEL,false)
	_box(Vector3(-.84,1.11,-.06),Vector3(.17,.24,.055),STEEL,false)
	_box(Vector3(-.84,1.13,-.101),Vector3(.055,.058,.027),STONE,false)
	_box(Vector3(0,2.31,.04),Vector3(.40,.14,.12),STEEL,false)
	var floor_mark:=Label3D.new();floor_mark.text="2";floor_mark.font_size=42;floor_mark.pixel_size=.003
	floor_mark.position=Vector3(0,2.31,-.031);floor_mark.rotation.y=PI;floor_mark.modulate=Color("#d0b886");floor_mark.shaded=true;add_child(floor_mark)
	# Geometry behind the actual authored jamb, not painted-on doors.
	_box(Vector3(0,-.08,.94),Vector3(1.86,.16,2.1),STONE)
	_box(Vector3(0,2.23,.95),Vector3(1.86,.10,1.98),STEEL)
	_box(Vector3(0,1.1,1.87),Vector3(1.85,2.2,.10),BOARD)
	for side:float in [-1.,1.]:
		_box(Vector3(side*.89,1.10,.96),Vector3(.06,2.20,1.92),BOARD)
		_box(Vector3(side*.82,.91,1.),Vector3(.045,.047,1.50),STEEL,false)
	gate=CollisionShape3D.new();var sh:=BoxShape3D.new();sh.size=Vector3(1.15,2.10,.07);gate.shape=sh;gate.position=Vector3(0,1.05,.10);add_child(gate)
	var call:=CollisionShape3D.new();var box:=BoxShape3D.new();box.size=Vector3(.23,.32,.13);call.shape=box;call.position=Vector3(-.84,1.11,-.04);add_child(call)
	panel=CarPanel.new();panel.set("lift",self);panel.position=Vector3(.18,1.16,1.78);add_child(panel)
	var key:=MeshInstance3D.new();var b:=BoxMesh.new();b.size=Vector3(.18,.28,.05);key.mesh=b;key.material_override=STEEL;panel.add_child(key)
	var c:=CollisionShape3D.new();var k:=BoxShape3D.new();k.size=Vector3(.4,.45,.16);c.shape=k;panel.add_child(c)
	var tag:=Label3D.new();tag.text="1";tag.position.z=-.035;tag.rotation.y=PI;tag.font_size=32;tag.pixel_size=.003;tag.shaded=true;panel.add_child(tag)
	warm=OmniLight3D.new();warm.position=Vector3(0,1.93,1.12);warm.omni_range=2.1;warm.light_color=Color("#e6bc8b");warm.light_energy=.78;add_child(warm)
func _box(at:Vector3,size:Vector3,mat:Material,solid:=true)->void:
	var part:=MeshInstance3D.new();var box:=BoxMesh.new();box.size=size;part.mesh=box;part.material_override=mat;part.position=at;add_child(part)
	if solid:
		var col:=CollisionShape3D.new();var s:=BoxShape3D.new();s.size=size;col.shape=s;col.position=at;add_child(col)
func get_prompt()->String:
	return "[E] Вызвать лифт" if not opened and not busy else ""
func interact(_actor:Node=null)->void:
	if busy or opened or not left or not right:return
	busy=true
	_sound(preload("res://assets/audio/foley_b/latch_iron.ogg"),-25.)
	await get_tree().create_timer(.47).timeout
	await _doors(true)
	gate.set_deferred("disabled",true);opened=true;busy=false
func _doors(open:bool)->void:
	var t:=create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(left,"position:x",-.585 if open else 0.,.70)
	t.tween_property(right,"position:x",.585 if open else 0.,.70)
	await t.finished
func ride(actor:Node)->void:
	if busy or not opened or not flow or not actor is Node3D:return
	var p:=actor as Node3D
	# If activated through the open door, do not move a player across a wall.
	if to_local(p.global_position).z<.35:return
	busy=true;flow.call("_lock",true)
	flow.call("_set_story_camera",p.get_node("Head").global_transform)
	gate.set_deferred("disabled",false);await _doors(false);opened=false
	_sound(preload("res://assets/audio/foley_b/door_inner_close.ogg"),-26.)
	await flow.call("_fade_to",1.,.32)
	await get_tree().create_timer(.55).timeout
	var local_exit:=get_parent_node_3d().to_global(Vector3(0,.18,2.0))
	flow.call("_warp_player",Transform3D(Basis.IDENTITY,local_exit))
	flow.call("_aim_player",get_parent_node_3d().to_global(Vector3(0,1.35,-1.)))
	flow.call("_set_story_camera",p.get_node("Head").global_transform)
	_sound(preload("res://assets/audio/foley_b/latch_iron.ogg"),-27.)
	await flow.call("_fade_to",0.,.35)
	flow.call("_unlock");busy=false
func _sound(stream:AudioStream,db:float)->void:
	var fx:=AudioStreamPlayer3D.new();fx.stream=stream;fx.volume_db=db;fx.max_distance=5.;fx.bus="SFX" if AudioServer.get_bus_index("SFX")>=0 else "Master";add_child(fx);fx.finished.connect(fx.queue_free);fx.play()
