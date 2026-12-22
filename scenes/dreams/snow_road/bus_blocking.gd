extends RefCounted
## The person, not a timeline of global teleports, owns each held object.
## Timeline runs on the stage's pause-aware tween; fast E enqueues the next beat.
const SILK=preload("res://scenes/dreams/snow_road/scarf_paint.gd")
const CUP_HAND:=Vector2(.443,.503)
const MOUTH:=Vector2(.531,.174)
var stage
var stop:Node3D
var boy
var liza
var transit:MeshInstance3D
var active:Tween
var requested:=0
var completed:=0
var phase:="waiting"
var handed:=false
var origin:=Vector3.ZERO
var stance:=Vector3.ZERO
var crouch:=0.
var target_sit_drop:=0.
var past:=0.
var cloth_open:=0.
var sit_from:=Vector3.ZERO
var taking_thermos:=0.
var pour:=0.
var seat_eye_error:=0.
var scarf_error:=0.
var max_stream_horizontal:=0.
var max_stream_length:=0.
var smallest_lip_gap:=9.
const STANDING_LEAN:=.075
const STANDING_ARM:=.53
const LEAN_DEPTH:=-.25
const BOARD_TOP:=.457
const DECK_TOP:=.180
const SEAT_YOUNG:=Vector3(-.19,BOARD_TOP,-.28)
const STANDBY:="res://scenes/dreams/snow_road/scarf_world.gdshader"
func setup(host)->void:
	stage=host;boy=host.young;liza=host.receiving;stop=stage.points.BusStop
	boy.stage_locked_facing=true;boy.rotation.y=.24
	boy.position=Vector3(-1.01,DECK_TOP,.267)
	liza.stage_locked_facing=true;liza.rotation.y=.03
	liza.fit_seat(Vector2(.789,.605),Vector3(.336,BOARD_TOP,-.338),DECK_TOP,.252,true)
	liza.hide_held_tea=true
	boy.scarf_external=true;boy.set_scarf(1)
	var sheet:=PlaneMesh.new();sheet.orientation=PlaneMesh.FACE_Z;sheet.size=Vector2(1,1);sheet.subdivide_depth=8
	transit=MeshInstance3D.new();transit.name="ScarfInTransit";transit.mesh=sheet;stop.add_child(transit)
	var mat:=ShaderMaterial.new();mat.shader=load(STANDBY);mat.set_shader_parameter("weave",SILK.texture(false));transit.material_override=mat
	transit.layers=boy._paper.layers;transit.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stage.mobile_thermos.position=SEAT_YOUNG+Vector3(.263,.003,.018)
	stage.mobile_thermos.rotation.z=-.035
	origin=boy.position
	_sync_scarf()

func pending()->bool:return completed<requested or (is_instance_valid(active) and active.is_running())
func ask(beat:int)->void:
	requested=maxi(beat,requested)
	if active and active.is_running():return
	_next()

func _next()->void:
	if completed>=requested:return
	active=stage.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	match completed+1:
		1:
			stage.gift=active
			_prepare_reach()
			active.tween_method(_step,0.,1.,1.14)
			active.tween_method(_offer,0.,1.,.66)
			active.tween_callback(_handover)
			active.tween_method(_let_wool_fall,0.,1.,.34)
			active.tween_method(_back,0.,1.,.48)
			active.tween_callback(_sit_plan)
			active.tween_method(_lower_to_board,0.,1.,.69)
			active.tween_callback(_take_seat)
			active.tween_method(_lift_flask,0.,1.,.38)
		2:
			phase="aim_pour"
			active.tween_method(_tilt,0.,1.,.56)
			active.tween_interval(.50)
			active.tween_method(_tilt,1.,0.,.39)
		3:
			phase="lift_cup"
			active.tween_method(_sip,0.,1.,.69)
			active.tween_interval(.48)
			active.tween_method(_sip,1.,0.,.59)
	active.finished.connect(_finished,CONNECT_ONE_SHOT)

func _finished()->void:
	completed+=1
	if completed>=requested:phase=["waiting","seated","poured","drank"][completed]
	active=null;_next()

func _prepare_reach()->void:
	phase="step"
	origin=boy.position
	var neck:Vector3=liza.animated_pin_world(liza.scarf_pin())
	# One reachable final stance computed in X/Z only. Y comes from bent
	# knees and a rotated shoulder. No frame-by-frame body correction.
	boy.bus_stance(0.,STANDING_LEAN,STANDING_ARM,LEAN_DEPTH)
	var hand:Vector3=boy.animated_pin_world(boy.scarf_pin(),&"arm")
	crouch=clampf((hand.y-neck.y)/maxf(.01,boy.scale.y),.025,.43)
	boy.bus_stance(crouch,STANDING_LEAN,STANDING_ARM,LEAN_DEPTH)
	var offset:Vector3=stop.to_local(neck)-stop.to_local(boy.animated_pin_world(boy.scarf_pin(),&"arm"))
	stance=origin+Vector3(offset.x,0.,offset.z).limit_length(1.32)
	boy.bus_stance(0.,0.,0.,0.)
	past=0.

func _step(t:float)->void:
	phase="step";past=t
	boy.position=origin.lerp(stance,t)
	# Two measured steps for each foot. When one sole is planted its world
	# position remains fixed while the pelvis travels; the other bends/lifts.
	var pair:=minf(t,.999999)*2.
	var local:=fposmod(pair,1.);var step_no:=floorf(pair)
	var left_t:=smoothstep(0.,.5,local);var right_t:=smoothstep(.5,1.,local)
	var walk:Vector3=boy._paper.global_basis.inverse()*(stop.global_basis*(stance-origin))
	boy.shoe_left=walk*((step_no+left_t)*.5-t)+Vector3.UP*(sin(PI*left_t)*.046)
	boy.shoe_right=walk*((step_no+right_t)*.5-t)+Vector3.UP*(sin(PI*right_t)*.046)
	boy.bus_stance(.041*sin(t*PI),STANDING_LEAN*.32*t,.11*t,LEAN_DEPTH*.12*t)
	_sync_scarf()

func _offer(t:float)->void:
	phase="reach";cloth_open=t*.82
	liza.scarf_receive=smoothstep(.30,.98,t)*.92;liza._process(0.)
	boy.bus_stance(crouch*t,lerpf(STANDING_LEAN*.32,STANDING_LEAN,t),lerpf(.11,STANDING_ARM,t),lerpf(LEAN_DEPTH*.12,LEAN_DEPTH,t))
	_sync_scarf()

func _handover()->void:
	if handed:return
	handed=true;stage.scarf_transferred=true;phase="contact"
	var hand:Vector3=boy.animated_pin_world(boy.scarf_pin(),&"arm")
	var collar:Vector3=liza.animated_pin_world(liza.scarf_pin())
	scarf_error=hand.distance_to(collar);stage.set_meta(&"scarf_contact_error_m",scarf_error)
	boy.set_scarf(0);liza.scarf_external=true;liza.set_scarf(2)
	_sync_scarf()

func _let_wool_fall(t:float)->void:
	phase="settle";cloth_open=lerpf(.82,1.,t);_sync_scarf()

func _back(t:float)->void:
	phase="release";liza.scarf_receive=lerpf(.92,0.,t);liza._process(0.)
	if transit.visible:
		transit.hide();liza.scarf_external=false;liza.set_scarf(2)
	boy.bus_stance(crouch*(1.-.49*t),STANDING_LEAN*(1.-t),STANDING_ARM*(1.-t),LEAN_DEPTH*(1.-t))
	boy.position=stance.lerp(stance+Vector3(-.057,0.,.062),t)

func _sit_plan()->void:
	sit_from=boy.position
	var eyepin:=Vector2(.516,.103)
	var next_rig:SpriteRigDef=load("res://assets/dream3/shadow_cast/young_tea/young_tea.rig.tres")
	var next_texels:=float(next_rig.get_meta(&"texels_per_m"))
	var final_eye:float=SEAT_YOUNG.y+(.596-.123)*next_rig.canvas_size.y/next_texels*boy.scale.y
	boy.bus_stance(0.,0.,0.)
	var old:Vector3=boy.paper_pin_world(eyepin)
	target_sit_drop=clampf((old.y-final_eye)/boy.scale.y,.38,.78)

func _lower_to_board(t:float)->void:
	phase="sitting"
	# Feet slide back only in the first third; at the bottom the boots are planted.
	var feet_at:=Vector3(SEAT_YOUNG.x,DECK_TOP,SEAT_YOUNG.z+.37)
	boy.position=sit_from.lerp(feet_at,smoothstep(0.,.65,t))
	boy.bus_stance(lerpf(crouch*.51,target_sit_drop,t),-.06*sin(t*PI),-.083*sin(t*PI),-.33*t)

func _take_seat()->void:
	var end_stand:Vector3=boy.paper_pin_world(Vector2(.516,.103))
	boy.bus_stance(0.,0.,0.);boy.use_authored_pose("seated");boy.rotation.y=-.03
	# Seat location is a ray-measured board surface; do not snap to a camera.
	boy.fit_seat(Vector2(.51,.596),SEAT_YOUNG,DECK_TOP,.415,false)
	boy.hide_held_tea=true;stage.tea_has_cap=true;phase="seated"
	seat_eye_error=absf(end_stand.y-boy.paper_pin_world(Vector2(.52,.123)).y)
	stage.thermal_cap.show();taking_thermos=0.;sync_drinks()

func _lift_flask(t:float)->void:
	phase="flask";taking_thermos=t;sync_drinks()

func _tilt(t:float)->void:
	phase="pour";pour=t;stage.tea_pour_weight=t
	boy.gesture_body=.12*t;boy.gesture_arm=-.36*t
	liza.cup_reach=t*1.18;liza._process(0.);boy._process(0.);sync_drinks()

func _sip(t:float)->void:
	phase="sip";liza.sip_phase=t;liza._process(0.);sync_drinks()

func tick()->void:
	if not stop.is_visible_in_tree():return
	if transit.visible:_sync_scarf()
	if stage.tea_has_cap:sync_drinks()

func _sync_scarf()->void:
	if not transit.visible:return
	var p:float=cloth_open
	var hand:Vector3=boy.animated_pin_world(boy.scarf_pin(),&"arm") if not handed else liza.animated_pin_world(liza.scarf_pin())
	var giver:Basis=boy._paper.global_basis.orthonormalized()
	var wearer:Basis=liza._paper.global_basis.orthonormalized()
	var orientation:=giver.slerp(wearer,p)
	var size:Vector2=Vector2(.155,.138).lerp(Vector2(.30,.30)*liza.scale.y,p)
	var depth:float=lerpf(.012,.004,p)
	transit.global_basis=orientation
	transit.global_position=hand+orientation.z*depth-orientation.y*size.y*.29
	var mat:ShaderMaterial=transit.material_override;mat.set_shader_parameter("cloth_size",size)
	mat.set_shader_parameter("hang",clampf(1.-p,0.,1.));mat.set_shader_parameter("swing",sin(past*PI)*.08+sin(p*PI)*.14)

func sync_drinks()->void:
	var palm:Vector3=boy.animated_pin_world(Vector2(.561,.516),&"arm")
	var lip:Vector3=liza.animated_pin_world(MOUTH,&"head")
	var cup:Vector3=liza.bus_cup_pin()
	# A tiny surface offset prevents z fighting; it is fixed to her palm,
	# not the camera, so neither side view nor the camcorder changes the hold.
	cup+=liza._paper.global_basis.z.normalized()*.015
	stage.thermal_cap.global_basis=liza._paper.global_basis.orthonormalized()*Basis(Vector3.BACK,-.28*liza.sip_phase)
	stage.thermal_cap.global_position=cup
	var rim:Vector3=cup+stage.thermal_cap.global_basis.y*.023
	smallest_lip_gap=minf(smallest_lip_gap,rim.distance_to(lip))
	var stand:=stop.to_global(SEAT_YOUNG+Vector3(.263,.003,.018))
	var d:Vector3=palm.direction_to(rim+Vector3.UP*.085)
	var axis:=Vector3.UP.slerp(d,pour*.94).normalized()
	var base:=palm-axis*.045
	stage.mobile_thermos.global_basis=Basis(Quaternion(Vector3.UP,axis))
	stage.mobile_thermos.global_position=stand.lerp(base,taking_thermos)
	var spout:Vector3=stage.mobile_thermos.global_position+axis*.228
	var v:=rim-spout
	var runs:=pour>.79 and v.y<-.018 and taking_thermos>.99
	stage.thermal_stream.visible=runs
	if runs:
		max_stream_horizontal=maxf(max_stream_horizontal,Vector2(v.x,v.z).length())
		max_stream_length=maxf(max_stream_length,v.length())
		stage._draw_drink_stream(stage.thermal_stream,spout,rim)
