extends Node3D
## Snow Road exclusively. Original Dream 0/1 and primary character rigs are untouched.
## A four-bone SpriteRigDef is evaluated on one quad to keep twenty-four mourners
## cheap, while retaining the smooth curves of the full-size source illustrations.
var role:=0
var still_pose:=0
var next_pose:=2
var cadence:=1.08
var alternate:=true
var alternate_lean:=0.
var base_lean:=0.
var clock:=0.
var story_pose:=""
var current:SpriteRigDef
var _key:=""
var _author_rig:=false
var _mirrored_pose:=false
var seat_contact_local:=Vector3.ZERO
var _paper:MeshInstance3D
var _quad:=QuadMesh.new()
var _mat:ShaderMaterial=preload("res://scenes/dreams/snow_road/liza_ink_master.tres").duplicate() as ShaderMaterial
var _motion:=preload("res://addons/sprite_rig/live/motion.gd").new()
const DIR:="res://assets/dream3/shadow_cast/"
const AUTHOR_DIR:="res://assets/dream3/characters/"
const PROFILES:=[ "guest_woman","guest_cap","guest_scarf","guest_man","guest_jacket","guest_braid" ]
const FINISH := preload("res://scenes/dreams/snow_road/cast_finish.gd")
# Only the studio overrides the casting call; the game always uses _select().
var studio_pose := ""
var motion_profile:LivePaintingProfile
var _tick_bank := 0.
var _late_crease := Vector2.ZERO
# Seated art is not a standing billboard pasted in front of the furniture.
var _seat_hips:=Vector2(-1.,-1.)
var _seat_drop:=1.
var _seat_reach:=0.
var _seat_side:=false
var _support_shades:Array[Sprite3D]=[]
var _height:=1.
var _phase:=0.
var sip_phase:=0.
var scarf_external:=false
var gesture_body:=0.
var gesture_arm:=0.
var standing_knees:=0. # metres in the actor's picture space; boot soles stay planted
var standing_depth:=0.
var cup_reach:=0.
var scarf_receive:=0.
var shoe_left:=Vector3.ZERO
var shoe_right:=Vector3.ZERO
var _tea_angles:=Vector2.ZERO
const CUP_HAND:=Vector2(.443,.503)
const SIP_SHOULDER:=Vector2(.777,.267)
const SIP_ELBOW:=Vector2(.764,.446)
const SIP_MOUTH:=Vector2(.531,.174)
const PLATE="res://assets/dream3/bus_gesture/"
var scarf_mode:=0
const SCARF_PAINT:=preload("res://scenes/dreams/snow_road/scarf_paint.gd")
var _crowd:=false
var _last_step:=-1
var _world_anchor:=0.
var _segment:=""
var inspection_pose := -1
var inspection_motion := true
var inspection_facing := true
var stage_locked_facing := false
var star_released := false
var wrist_release := 0.
var pouring_bend := 0.
var grip_uv := Vector2.ZERO
var hide_held_tea := false
var workshop_piece:Node3D
var scene_opacity := 1.:
	set(v):
		scene_opacity=clampf(v,0.,1.)
		if _mat:_mat.set_shader_parameter("scene_opacity",scene_opacity)
		var grounded:=get_node_or_null("Contact") as Sprite3D
		if grounded:grounded.modulate.a=scene_opacity
		for mark in _support_shades:
			if is_instance_valid(mark):mark.modulate.a=scene_opacity
var _hinges := Vector3.ZERO
var _breathing_pixels := 0.
var look_beat:=0.

func _ready()->void:
	_paper=MeshInstance3D.new()
	_paper.name="InkSilhouette"
	_paper.mesh=_quad
	_paper.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_paper.material_override=_mat
	add_child(_paper)
	_segment=str(get_parent().name)
	_crowd=str(name).begins_with("Mourner")
	_phase=float(absi(str(name).hash()%71))*.13
	refresh_drawings()
	visibility_changed.connect(_visibility_schedule)
	_visibility_schedule()
	if _segment=="BehindGlass" and name==&"Liza":set_scarf(2)
	# Only contact with the actual ground, not an extra black spot on swing,
	# on the bench or in front of the sofa.
	if not _crowd and _key not in ["swing_boy","liza_seat","young_tea","hero_seat","hero_listen","father_carry","girl_glass","father_seat","girl_star"]:
		_contact()

func _visibility_schedule()->void:
	set_process(is_visible_in_tree())
	if not is_processing():_tick_bank=0.

func _select()->String:
	if studio_pose!="":return studio_pose
	var who:=str(name)
	if _crowd:return PROFILES[int(who.trim_prefix("Mourner"))%PROFILES.size()]
	match who:
		"Mother":return "liza_seat" if _segment=="Tower" else "mother"
		"Father":return "father_seat" if _segment=="Tower" else ("father_stand" if _segment=="Temptation" else "father_push")
		"Boy":return "boy_ground" if _segment=="Tower" else "swing_boy"
		"YoungHero":return "young_tea" if story_pose=="seated" else "young_stand"
		"YoungFather":return "holiday_hold"
		"LizaWithCamera":return "liza_camera"
		"Liza":return "liza_seat" if _segment=="BusStop" else ("liza_arms" if _segment=="Dinner" else "liza_neutral")
		"Daughter":return "girl_home" if _segment=="Dinner" else ("girl_glass_reach" if story_pose=="glass_reach" else "girl_glass")
		"HolidayDaughter":return "girl_star"
		"SonAtTheGrave":return "son_up" if still_pose==next_pose else "son_down"
		"Friend":return "friend_cap"
		"SecondFriend":return "guest_jacket"
		"FatherBySofa":return "hero_lying"
		"HimAgain":return "hero_listen"
		"Hero":return "hero_seat"
	push_error("No Snow Road shadow for %s in %s"%[who,_segment]);return ""

func refresh_drawings()->void:
	var new_key:=_select()
	if new_key=="" or new_key==_key:return
	_key=new_key
	var author_path:=AUTHOR_DIR+_key+"/"+_key+".rig.tres"
	_author_rig=ResourceLoader.exists(author_path)
	var fallback:={"girl_glass_reach":"girl_glass","father_seat":"hero_listen","father_stand":"father_push","girl_star":"girl_home","holiday_hold":"father_carry"}
	var old_key:String=fallback.get(_key,_key)
	current=load(author_path if _author_rig else DIR+old_key+"/"+old_key+".rig.tres") as SpriteRigDef
	if current==null:
		push_error("Missing Snow Road rig: "+_key);return
	motion_profile=FINISH.make(current,_key,_crowd)
	FINISH.bind(_mat,motion_profile,_key,_crowd)
	var canvas:=Vector2(current.canvas_size)
	var texels:float=float(current.get_meta(&"texels_per_m",512.))
	_height=canvas.y/texels
	_quad.size=canvas/texels
	_paper.mesh=_seated_swing_card() if _key=="swing_boy" and _author_rig else (_flex_standing_card() if _key=="young_stand" else _quad)
	_world_anchor=0.
	if _key=="swing_boy" and not _author_rig:
		# Origin is the top of the wooden seat, not the soles of the dangling boots.
		_world_anchor=-_height*.35
	_paper.position=Vector3((canvas.x*.5-current.feet_pivot.x)/texels,(current.feet_pivot.y-canvas.y*.5)/texels+_world_anchor,0.)
	_paper.extra_cull_margin=.10
	for l in current.layers:
		var tname:={"legs":"legs_art","torso":"trunk_art","head":"head_art","arm_right":"arm_art"}
		_mat.set_shader_parameter(tname[l.key],load(l.texture_path))
		if l.key!="legs":
			var pin:={"torso":"trunk_pin","head":"neck_pin","arm_right":"shoulder_pin"}
			_mat.set_shader_parameter(pin[l.key],l.pivot)
	_mat.set_shader_parameter("canvas",canvas)
	_mat.set_shader_parameter("rest_drawing",load(current.reference_texture))
	_mat.set_shader_parameter("sofa_sit",false)
	_mat.set_shader_parameter("tea_is_flask",_key=="young_tea")
	_mat.set_shader_parameter("shoe_l",Vector3.ZERO);_mat.set_shader_parameter("shoe_r",Vector3.ZERO)
	_mat.set_shader_parameter("donor_standing",_key=="young_stand")
	var is_sip:=_key=="liza_seat" and _segment=="BusStop"
	_mat.set_shader_parameter("sip_sleeve",is_sip)
	if is_sip:
		for slot in ["fore","upper","sleeve_mask","undercoat"]:
			_mat.set_shader_parameter("bus_"+slot,load(PLATE+slot+".png"))
		_mat.set_shader_parameter("sip_joints",Vector4(SIP_SHOULDER.x,SIP_SHOULDER.y,SIP_ELBOW.x,SIP_ELBOW.y))
	_mat.set_shader_parameter("staged_tower_actor",not _author_rig and _segment=="Tower" and name in [&"Mother",&"Father"])
	if _segment=="Tower" and name==&"Mother":
		_mat.set_shader_parameter("remove_tea_drawing",true)
		_mat.set_shader_parameter("torso_fill",Color("#684b57"))
	if _segment=="Tower" and name==&"Father":
		_mat.set_shader_parameter("torso_fill",Color("#52694f"))
	_mat.set_shader_parameter("monochrome",1. if _crowd or _segment=="Cemetery" else 0.)
	_mat.set_shader_parameter("mirror_painting",_key=="father_floor" or _mirrored_pose)
	_mat.set_shader_parameter("paper_normal",load(current.composite_normal))
	_mat.set_shader_parameter("paper_field",load(current.reference_texture.get_base_dir()+"/paper_field.png"))
	# The two original colour illustrations already have painterly underpainting.
	# Calibrate the remaining clean fills against those, rather than double-shading Liza.
	_mat.set_shader_parameter("painted_volume",.12 if _author_rig or _key in ["liza_arms","liza_neutral"] else 1.)
	var level:=.93 if _key=="holiday_hold" else (.88 if _key=="girl_star" else (1.0 if _author_rig else 1.06))
	if _crowd:
		var ix:=int(str(name).trim_prefix("Mourner"))
		level=.95-.13*floori(ix/8.)+.046*sin(ix*2.14)
	_mat.set_shader_parameter("ink_value",level)
	set_scarf(scarf_mode)
	_last_step=-1

func scarf_pin()->Vector2:
	if _key=="liza_neutral":return Vector2(.51,.162)
	if _key=="liza_seat":return Vector2(.588,.218)
	if _key=="young_stand":return Vector2(.872,.354)
	return Vector2(.51,.46)

func set_scarf(mode:int)->void:
	scarf_mode=mode
	_mat.set_shader_parameter("scarf_mode",0 if scarf_external else mode)
	if mode==0 or not current:return
	_mat.set_shader_parameter("scarf_pigment",SCARF_PAINT.texture(false))
	_mat.set_shader_parameter("scarf_at",scarf_pin())
	# The two drawings have different canvas widths; textile dimensions are in metres.
	var texels:float=float(current.get_meta(&"texels_per_m",512.))
	var dims:=Vector2(.30,.30) if mode==2 else Vector2(.155,.143)
	_mat.set_shader_parameter("scarf_size",dims*texels/Vector2(current.canvas_size))

func _flex_standing_card()->ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 15:
		var a:=float(i)/15.;var b:=float(i+1)/15.
		for j in 8:
			var l:=float(j)/8.;var r:=float(j+1)/8.
			for uv in [Vector2(l,a),Vector2(r,a),Vector2(l,b),Vector2(l,b),Vector2(r,a),Vector2(r,b)]:
				st.set_uv(uv);st.set_normal(Vector3.BACK)
				st.add_vertex(Vector3((uv.x-.5)*_quad.size.x,(.5-uv.y)*_quad.size.y,0.))
	st.generate_tangents();return st.commit()

func bus_stance(knees:float,body:float,arm:float,depth:float=0.)->void:
	standing_knees=knees;gesture_body=body;gesture_arm=arm;standing_depth=depth
	_process(0.)

func bus_cup_pin()->Vector3:
	var c:=Vector2(current.canvas_size)
	var hand:=CUP_HAND*c;var a:=SIP_SHOULDER*c;var b:=SIP_ELBOW*c
	var moved:=a+((b-a)+(hand-b).rotated(_tea_angles.y)).rotated(_tea_angles.x)
	return animated_pin_world(moved/c)

func _aim_cup()->void:
	# Two rigid bones. Reach positions are solved in registered source pixels;
	# matching CPU and GPU pivots keep the physical lid IN the hand.
	var c:=Vector2(current.canvas_size);var a:=SIP_SHOULDER*c;var b:=SIP_ELBOW*c;var h:=CUP_HAND*c
	var lift:=SIP_MOUTH*c+Vector2(-4.,17.)
	var to:Vector2=h.lerp(h+Vector2(-34.,-13.),cup_reach).lerp(lift,sip_phase)
	# An outward arc around the chin, not a cup slid straight through the wrist.
	to+=Vector2(-34.,-8.)*sin(sip_phase*PI)
	# She catches the same edge of the scarf with a free hand BEFORE she is
	# given a lid. The rest of the body stays seated throughout the handoff.
	to=to.lerp(scarf_pin()*c+Vector2(-6.,16.),scarf_receive)
	var ba:=b-a;var hb:=h-b;var at:=to-a
	var d:=clampf(at.length(),absf(ba.length()-hb.length())+.5,ba.length()+hb.length()-.5)
	var alpha:=acos(clampf((d*d+ba.length_squared()-hb.length_squared())/(2.*d*ba.length()),-1.,1.))
	# Choose the elbow solution nearest the original drawing. The other IK
	# branch flips the arm as soon as the first scarf or tea cue begins.
	var theta_a:=at.angle()-alpha
	var theta_b:=at.angle()+alpha
	var theta:=theta_a if absf(wrapf(theta_a-ba.angle(),-PI,PI)) < absf(wrapf(theta_b-ba.angle(),-PI,PI)) else theta_b
	_tea_angles.x=wrapf(theta-ba.angle(),-PI,PI)
	var b1:=a+Vector2.from_angle(theta)*ba.length()
	_tea_angles.y=wrapf((to-b1).angle()-hb.angle()-_tea_angles.x,-PI,PI)
	_mat.set_shader_parameter("sip_angles",_tea_angles)

func _swing_card_depth(v:float)->float:
	if _key!="swing_boy" or not _author_rig:return 0.
	var hips:Vector2=current.get_meta(&"seat_uv",Vector2(.5,.645))
	# One continuous painted card bends forwards just below the hips.
	# The hips remain on the plank; the knees and boots clear its front lip
	# rather than vanishing behind a board drawn through the boy's thighs.
	var cut:=v-hips.y
	if cut<=-.060:return 0.
	if cut<-.020:return lerpf(0.,.015,inverse_lerp(-.060,-.020,cut))
	if cut<.030:return lerpf(.015,.062,inverse_lerp(-.020,.030,cut))
	return lerpf(.062,.073,smoothstep(.030,.19,cut))


func _seated_swing_card()->ArrayMesh:
	var hips:Vector2=current.get_meta(&"seat_uv",Vector2(.5,.645))
	var levels:=[0.,hips.y-.060,hips.y-.020,hips.y+.030,hips.y+.19,1.]
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in levels.size()-1:
		var top:float=levels[i]
		var bottom:float=levels[i+1]
		for at in [Vector2(0.,top),Vector2(1.,top),Vector2(0.,bottom),Vector2(0.,bottom),Vector2(1.,top),Vector2(1.,bottom)]:
			st.set_uv(at)
			st.set_normal(Vector3.BACK)
			st.add_vertex(Vector3((at.x-.5)*_quad.size.x,(.5-at.y)*_quad.size.y,_swing_card_depth(at.y)))
	st.generate_tangents()
	return st.commit()


# The floor and actual seat are fixed, but the original illustration keeps its
# width, head, upper body and line. The lower limbs fold forward in depth on
# the 27-cm bus bench; the sofa only needs a shallow bend around its lip.
func fit_seat(hip:Vector2,seat:Vector3,floor_y:float,reach:float,lateral:bool)->void:
	_seat_hips=hip;_seat_side=lateral;seat_contact_local=seat;_seat_reach=reach
	var base_drop:=maxf(.04,(.985-hip.y)*_quad.size.y*scale.y)
	_seat_drop=clampf((seat.y-floor_y)/base_drop,.48,1.40)
	_paper.mesh=_seated_card()
	var holder:=get_parent_node_3d()
	var delta:=holder.to_global(seat)-paper_pin_world(hip)
	global_position+=delta
	var old:=get_node_or_null("Contact") as Sprite3D
	if old:old.hide()
	if _support_shades.is_empty():
		_add_support_shadow("SupportAtHips",holder.to_global(seat+Vector3.UP*.010),Vector2(.31,.21),.28)
		var ankle:=Vector2(.265,.975) if lateral else Vector2(.235,.975)
		var feet:=paper_pin_world(ankle).lerp(paper_pin_world(Vector2(.365 if lateral else .815,.975)),.50)
		feet.y=holder.to_global(Vector3(0.,floor_y+.008,0.)).y
		_add_support_shadow("SolesOnFloor",feet,Vector2(.31,.15),.24)

func _add_support_shadow(label:String,at:Vector3,dims:Vector2,opacity:float)->void:
	var grad:=GradientTexture2D.new()
	grad.width=48;grad.height=48;grad.fill=GradientTexture2D.FILL_RADIAL
	grad.fill_from=Vector2(.5,.5);grad.fill_to=Vector2(1.,.5);grad.gradient=Gradient.new()
	grad.gradient.colors=PackedColorArray([Color(.06,.038,.037,opacity),Color(.065,.047,.050,0.)])
	var spr:=Sprite3D.new();spr.name=label;spr.texture=grad;spr.pixel_size=1./48.
	spr.scale=Vector3(dims.x,dims.y,1.);spr.rotation.x=-PI*.5
	spr.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(spr);spr.global_position=at;_support_shades.append(spr)

func _card_y(v:float)->float:
	var y:=(.5-v)*_quad.size.y
	if _key=="young_stand":y-=standing_knees*(1.-smoothstep(.44,.981,v))
	if _seat_hips.y<0. or v<=_seat_hips.y:return y
	return (.5-_seat_hips.y)*_quad.size.y+(y-(.5-_seat_hips.y)*_quad.size.y)*_seat_drop

func _paint_depth(st:Vector2)->float:
	if _seat_hips.y<0.:
		if _key=="young_stand":return standing_depth*(1.-smoothstep(.44,.981,st.y))+standing_knees*.23*sin(PI*smoothstep(.46,1.,st.y))
		return _swing_card_depth(st.y)
	var v:=st.y
	var beyond:=smoothstep(_seat_hips.y,_seat_hips.y+.022,v)
	var hinged:=smoothstep(_seat_hips.y-.21,_seat_hips.y+.025,v)
	var knee:=1.-smoothstep(.28,.74,st.x) if _seat_side else smoothstep(.095,.34,absf(st.x-_seat_hips.x))
	return _seat_reach*maxf(beyond,hinged*knee)

func _seated_card()->ArrayMesh:
	var st:=SurfaceTool.new();st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ys:=[0.,.32,_seat_hips.y-.21,_seat_hips.y-.10,_seat_hips.y,_seat_hips.y+.009,_seat_hips.y+.022,.72,.80,.93,1.]
	for y in ys.size()-1:
		for x in 8:
			var l:=x/8.;var rr:=(x+1)/8.
			for uv in [Vector2(l,ys[y]),Vector2(rr,ys[y]),Vector2(l,ys[y+1]),Vector2(l,ys[y+1]),Vector2(rr,ys[y]),Vector2(rr,ys[y+1])]:
				var authored:=Vector2(1.-uv.x if _mirrored_pose else uv.x,uv.y)
				st.set_uv(uv);st.set_normal(Vector3.BACK)
				st.add_vertex(Vector3((uv.x-.5)*_quad.size.x,_card_y(uv.y),_paint_depth(authored)))
	st.generate_tangents()
	return st.commit()

func set_pose_mirrored(value:bool)->void:
	_mirrored_pose=value
	_mat.set_shader_parameter("mirror_painting",value)
	if _seat_hips.y>=0.:_paper.mesh=_seated_card()


func paper_pin_world(pin:Vector2)->Vector3:
	# Match this viewport's upright billboard; the donor moves to a real common
	# contact point, including when the player approaches from the other side.
	var eye:=get_viewport().get_camera_3d()
	var up:=_paper.global_basis.y.normalized()
	var side:=_paper.global_basis.x.normalized()
	if eye and inspection_facing and not stage_locked_facing:side=up.cross(eye.global_position-_paper.global_position).normalized()
	var x:=1.-pin.x if _mirrored_pose else pin.x
	return _paper.global_position+side*((x-.5)*_quad.size.x*_paper.global_basis.x.length())+up*(_card_y(pin.y)*_paper.global_basis.y.length())+_paper.global_basis.z*_paint_depth(pin)

func authored_pin(key:StringName,fallback:Vector2,joint:StringName=&"torso")->Vector3:
	var uv:Vector2=current.get_meta(StringName(str(key)+"_uv")) if current.has_meta(StringName(str(key)+"_uv")) else fallback
	return animated_pin_world(uv,joint)


# Pose calibration uses the same inverse mapping as the ink shader, but does
# not animate or move the visible body while testing candidate hinge angles.
func sample_arm_pin(key:StringName,fallback:Vector2,angle:float)->Vector3:
	var old:=_hinges
	_hinges=Vector3.ZERO
	_hinges.z=angle
	var p:=authored_pin(key,fallback,&"arm")
	_hinges=old
	return p


func use_authored_pose(pose:String)->void:
	if story_pose==pose:return
	story_pose=pose
	refresh_drawings()


func _process(dt:float)->void:
	if not current or not is_visible_in_tree():return
	if str(name)=="SonAtTheGrave" and _key!=_select():refresh_drawings()
	clock+=dt
	if _crowd and motion_profile.lod:
		# Massed mourners share source textures, not uniforms/clocks. No GPU
		# viewport per person; no resubmission of 24 stationary cards at 60 Hz.
		_tick_bank+=dt
		if _tick_bank<1./maxf(1.,motion_profile.paint_fps):return
		dt=_tick_bank;_tick_bank=0.
	var odd:bool=inspection_pose==1 if inspection_pose>=0 else (alternate and int(clock/cadence)%2==1)
	# Intentional two exposures on physical gestures, including a half-held beat.
	# Head and sleeve have independent pivots; feet remain the rest layer.
	var q:=1. if odd else 0.
	var head:=.019*q
	var arm:=.034*q
	var body:=base_lean+alternate_lean*.26*q
	if look_beat!=0.:head+=look_beat*(.7+.3*q)
	if _key in ["swing_boy","girl_glass","girl_glass_reach","father_carry","girl_star"]:
		head*=.43;arm*=.18
	if _author_rig:
		# Preserve the drawn silhouette; a tiny shoulder shift suffices on ink.
		arm*=.48;head*=.76
	if _key in ["girl_star","holiday_hold"]:arm+=wrist_release
	if _key.begins_with("liza"):
		arm*=.31;body*=.41
	if _key=="liza_seat" and _segment=="BusStop":
		_aim_cup();arm=0.;head+=sip_phase*.072
	body+=gesture_body;arm+=gesture_arm
	if _key=="young_stand":
		_mat.set_shader_parameter("shoe_l",shoe_left);_mat.set_shader_parameter("shoe_r",shoe_right)
	_mat.set_shader_parameter("stand_flex",Vector2(standing_knees,standing_depth) if _key=="young_stand" else Vector2.ZERO)
	arm+=pouring_bend
	if _key=="hero_lying":
		arm=0.;body=0.;head=0.
	var eye:=get_viewport().get_camera_3d()
	var follow:=0.
	if eye and not stage_locked_facing and motion_profile.follow:
		var rel:Vector3=to_local(eye.global_position)
		_motion.track(rel,_height,dt)
		follow=_motion.delay.x*.012
	_hinges=Vector3(body,head+follow,arm) if inspection_motion else Vector3.ZERO
	_breathing_pixels=sin(clock*1.83*motion_profile.tempo+_phase)*motion_profile.breathing*.24*current.canvas_size.y/128. if inspection_motion and inspection_pose<0 else 0.
	var lively:=inspection_motion and inspection_pose<0
	var phase:=clock*motion_profile.tempo+_phase
	# Secondary displacement only touches pigmented fabric in the shirt window.
	# The calibrated hand/shoulder pins and lower feet are not displaced.
	var cloth_target:=Vector2(body+arm*.14,head*.11)*.012
	var rest_lag:=_motion.step(cloth_target,dt) if lively and motion_profile.inertia>0. else Vector2.ZERO
	_late_crease=Vector2(sin(phase*1.51)*.0012,sin(phase*1.83)*.0008)*motion_profile.breathing+rest_lag*motion_profile.inertia
	var drift:=_motion.look*motion_profile.gaze if eye and motion_profile.follow and not stage_locked_facing and lively else Vector2.ZERO
	var blink:=0.
	if lively and motion_profile.gaze>0. and not _crowd:
		# Narrow the actual two dots inside their head layer, not added eyes.
		var blink_t:=fposmod(phase,5.8)
		blink=1.-smoothstep(.018,.096,absf(blink_t-.097))
	_mat.set_shader_parameter("subtle_motion",Vector4(_late_crease.x if lively else 0.,_late_crease.y if lively else 0.,drift.x*.0025,drift.y*.0014))
	_mat.set_shader_parameter("eye_close",blink*.73)
	_mat.set_shader_parameter("strand_shift",motion_profile.hair*(_motion.airflow*.0018+sin(phase*.94)*.00055) if lively else 0.)
	_mat.set_shader_parameter("hair_band",motion_profile.hair_span)
	_mat.set_shader_parameter("hinges",_hinges)
	_mat.set_shader_parameter("inhale",_breathing_pixels)
	_mat.set_shader_parameter("face_camera",inspection_facing and not stage_locked_facing)
	_mat.set_shader_parameter("released_star",star_released and not _author_rig)
	_mat.set_shader_parameter("release_turn",wrist_release)
	_mat.set_shader_parameter("hide_held_tea",hide_held_tea)
	if is_instance_valid(workshop_piece):
		var knuckle:=authored_pin(&"hand",Vector2(.535,.927),&"arm")
		var side:Vector3=_paper.global_basis.x.normalized()
		var normal:Vector3=_paper.global_basis.z.normalized()
		# One coloured block at the hand, separate from the stacked tower.
		# It stays on the carpet while he shifts it into place.
		var target:=knuckle+side*.043+normal*.053
		target.y=global_position.y+.049
		# First exposure: his fingers slide the small support towards the
		# tower. The piece stays on the carpet when the figure goes away.
		var settle:=.5+.5*cos(clock*1.31+_phase)
		target+=side*(settle-.5)*.022
		workshop_piece.global_position=target
		workshop_piece.rotation.y=-.17+sin(clock*1.6)*.038


func set_star_released()->void:
	star_released=true
	if not _author_rig:_mat.set_shader_parameter("released_star",true)
	if _key in ["girl_star","holiday_hold"]:inspection_motion=true
	var release:=.265 if _key=="holiday_hold" else (-.13 if _author_rig else .48)
	create_tween().tween_property(self,"wrist_release",release,.34).set_trans(Tween.TRANS_SINE)

func set_render_layer(layer:int)->void:
	_paper.layers=layer
	var contact:=get_node_or_null("Contact") as Sprite3D
	if contact:contact.layers=layer
	for mark in _support_shades:mark.layers=layer

func animated_pin_world(pin:Vector2,joint:StringName=&"torso")->Vector3:
	var canvas:=Vector2(current.canvas_size)
	var p:=pin*canvas
	var trunk:Vector2=_mat.get_shader_parameter("trunk_pin")
	if joint==&"arm":
		var shoulder:Vector2=_mat.get_shader_parameter("shoulder_pin")
		p=shoulder+(p-shoulder).rotated(_hinges.z)
	elif joint==&"head":
		var neck:Vector2=_mat.get_shader_parameter("neck_pin")
		p=neck+(p-neck).rotated(_hinges.y)
	p.y-=_breathing_pixels*clampf((trunk.y-p.y)/maxf(1.,trunk.y),0.,1.)
	p=trunk+(p-trunk).rotated(_hinges.x)
	return paper_pin_world(p/canvas)
func _contact()->void:
	var shadow:=Sprite3D.new()
	shadow.name="Contact";shadow.rotation.x=-PI*.5;shadow.position.y=.014
	var grad:=GradientTexture2D.new();grad.fill=GradientTexture2D.FILL_RADIAL;grad.fill_from=Vector2(.5,.5);grad.fill_to=Vector2(1,.5)
	grad.gradient=Gradient.new();grad.gradient.colors=PackedColorArray([Color(.024,.024,.046,.43),Color(.03,.03,.046,0.)])
	shadow.texture=grad;shadow.pixel_size=.0064;shadow.scale.y=.69;shadow.shaded=false;shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF;add_child(shadow)
