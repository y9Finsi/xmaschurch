extends Node3D
## Shared painted cast for Snow Road, the apartment and recurring characters.
## A layered SpriteRigDef is evaluated on one quad to keep twenty-four mourners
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
const ACTING := preload("res://scenes/characters/painted_motion.gd")
const FINISH := preload("res://scenes/dreams/snow_road/cast_finish.gd")
const FAMILY_LIVE := preload("res://scenes/dreams/snow_road/family_live.gd")
const FAMILY_ART := "res://assets/dream3/family_live/"
const MOURNER_ART := "res://assets/dream3/mourner_opt/"
const FAMILY_POSES := ["liza_neutral", "liza_arms", "girl_home", "girl_glass", "father_stand"]
const TABLEAU_ART := "res://assets/dream3/tableau_live/"
const SOURCE_OWNED_RELIEF := FAMILY_ART + "detail/"
# Only the two fitted hybrid cards that keep opaque support on every sampled
# phase. Props, lap, ropes and hands keep the original actor transform.
const CONTACT_BREATH := {
	"swing_boy": Vector4(.481,.486,.115,.082),
	"holiday_hold": Vector4(.254,.323,.077,.101),
}
const PARISH_ART := "res://assets/characters/parish_rigs/"
const CONSTRAINED_POSES := ["boy_ground","swing_boy","father_push","father_seat","liza_seat",
	"young_tea","holiday_hold","liza_camera","hero_seat","hero_lying","hero_listen","father_carry",
	"girl_star","girl_glass_reach","father_floor"]
const FAMILY_ENTER := 5.65
const FAMILY_EXIT := 6.35
var _family_live: FAMILY_LIVE
var _family_warm_frames := 0
var _family_missed := 0.0
var _front_materials: Texture2D
var _detail_normal_path := ""
var _breath_window := Vector4.ZERO
var _hybrid_live := false
var _sampling_pin := false

# Only the studio overrides the casting call; the game always uses _select().
var studio_pose := ""
# Explicit close presentation in the isolated character review studio.
var studio_detail := false
# Explicit casting for the shared apartment, independent of the Snow Road names.
var apartment_pose := ""
## An explicit canonical pose for a recurring actor in a different scene.
@export var cast_pose := ""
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
var gait_weight := 0.0
var _footfall := 0.0
var _walking_phase := 0.0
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
var _timing := Vector3(4.28,.92,.92)
var _presentation_clock := 0.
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
	if not is_processing():
		_tick_bank=0.
		_release_family_detail()

func _select()->String:
	if studio_pose!="":return studio_pose
	if apartment_pose!="":return apartment_pose
	if cast_pose!="":return cast_pose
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
	_release_family_detail()
	_key=new_key
	var author_path:=AUTHOR_DIR+_key+"/"+_key+".rig.tres"
	_author_rig=ResourceLoader.exists(author_path)
	var fallback:={"girl_glass_reach":"girl_glass","father_seat":"hero_listen","father_stand":"father_push","girl_star":"girl_home","holiday_hold":"father_carry"}
	var old_key:String=fallback.get(_key,_key)
	current=load(author_path if _author_rig else DIR+old_key+"/"+old_key+".rig.tres") as SpriteRigDef
	if current==null:
		push_error("Missing Snow Road rig: "+_key);return
	motion_profile=FINISH.make(current,_key,_crowd)
	_timing=ACTING.style(_key)
	FINISH.bind(_mat,motion_profile,_key,_crowd)
	_bind_card_materials()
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
		_mat.set_shader_parameter(tname[l.key],_read_cast_texture(l.texture_path))
		if l.key!="legs":
			var pin:={"torso":"trunk_pin","head":"neck_pin","arm_right":"shoulder_pin"}
			_mat.set_shader_parameter(pin[l.key],l.pivot)
	_mat.set_shader_parameter("canvas",canvas)
	_mat.set_shader_parameter("rest_drawing",_read_cast_texture(current.reference_texture))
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
	_detail_normal_path = ""
	if _key in FAMILY_POSES and not _crowd:
		var enhanced := SOURCE_OWNED_RELIEF + _key + ".res"
		if ResourceLoader.exists(enhanced):
			_detail_normal_path = enhanced
	_mat.set_shader_parameter("paper_normal",_read_cast_texture(_detail_normal_path if not _detail_normal_path.is_empty() else current.composite_normal))
	_breath_window = CONTACT_BREATH.get(_key,Vector4.ZERO)
	_mat.set_shader_parameter("family_breath_window",_breath_window)
	_mat.set_shader_parameter("family_breath_shift",Vector2.ZERO)
	_mat.set_shader_parameter("paper_field",_read_cast_texture(current.reference_texture.get_base_dir()+"/paper_field.png"))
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

func _registered_material_path() -> String:
	if _key in FAMILY_POSES:
		return FAMILY_ART + _key + "/sliced/surface_masks.png"
	if _key in PROFILES or _key == "young_stand":
		return PARISH_ART + _key + "/surface_masks.png"
	return TABLEAU_ART + _key + "/sliced/surface_masks.png"

func _bind_card_materials() -> void:
	# Same UV-normalized authoring plate as current.reference_texture;
	# no per-instance viewport/tangent pass or new mourning crowd textures.
	var path := _registered_material_path()
	_front_materials = load(path) as Texture2D if not _crowd and ResourceLoader.exists(path) else null
	_mat.set_shader_parameter("use_cast_materials",_front_materials != null)
	_mat.set_shader_parameter("cast_materials",_front_materials)

func _read_cast_texture(source: String) -> Texture2D:
	# Leave shared near-shot textures and source drawings untouched. The six
	# funeral plates each share one set of compressed resources across rows.
	if _crowd:
		var optimized := MOURNER_ART + _key + "/" + source.get_file()
		if ResourceLoader.exists(optimized):
			return load(optimized) as Texture2D
	return load(source) as Texture2D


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
	var lift:=SIP_MOUTH*c + Vector2(-4.,17.)
	# Track the actual tilted mouth; cancel the composed torso so the target
	# is expressed in the same authored panel as the two sleeve pivots.
	if _hybrid_live and is_instance_valid(_family_live):
		var face := _family_live.animated_canvas_pin(SIP_MOUTH,&"head")
		var rows := _family_live.inverse_registered_rows(&"torso")
		var v := Vector3(face.x,face.y,1.)
		lift = Vector2(rows[0].dot(v),rows[1].dot(v))*c + Vector2(-4.,17.)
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
	var x:=1.-pin.x if _mirrored_pose or _key=="father_floor" else pin.x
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
	_sampling_pin=true
	var p:=authored_pin(key,fallback,&"arm")
	_sampling_pin=false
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
	# The old 0/1 exposure toggle advanced only twice a cycle and froze entire
	# production poses. Keep discrete plates in the inspection tool, but play
	# overlap, anticipation and delayed settling on the actor in the game.
	var lively:=inspection_motion and inspection_pose<0
	if lively:
		_presentation_clock += dt
	var t:=_presentation_clock*motion_profile.tempo
	var breath:=ACTING.breath(t,_timing.x,_phase)*_timing.y if lively else 0.
	var lag:=ACTING.breath(t,_timing.x,_phase,.25)*_timing.y if lively else 0.
	var pendulum:=ACTING.weight(t,_phase)*_timing.z if lively else 0.
	var elapsed:=fposmod(t+_phase, maxf(2.85,cadence*4.9))
	var q:=ACTING.accent(elapsed,.38,1.10,2.38) if lively and alternate else (1. if inspection_pose==1 else 0.)
	var overshoot:=ACTING.settle(maxf(0.,elapsed-1.10),4.8)*q
	var body:=base_lean + (alternate_lean*.26+.007)*q + pendulum*.014
	var head:=pendulum*.038 + lag*.014 + q*.028 + overshoot*.018 + look_beat
	var arm:=-pendulum*.035 + lag*.016 + q*.032 - overshoot*.021
	if _key in FINISH.CHILD:
		# Secondary movement only; no gaze, blinking or deliberate posing.
		head*=.48;arm*=.62;body*=.65
	if _key.begins_with("liza"):
		arm*=.72;body*=.65
	var pinned:=_key in CONSTRAINED_POSES or _segment=="BusStop"
	if pinned:
		body*=.43;arm*=.38
	if _key in ["father_push","swing_boy","holiday_hold","girl_glass_reach"] or (_key=="young_stand" and _segment=="BusStop"):
		body=0.
	if _key in ["father_push","swing_boy","holiday_hold","girl_glass_reach","liza_camera","liza_arms"] or (_key=="young_stand" and _segment=="BusStop"):
		arm=0. # links, coupled family silhouette, glass palm and lens stay on their pins
	if _key in ["girl_star","holiday_hold"]:
		arm+=wrist_release
	if _key=="liza_seat" and _segment=="BusStop":
		arm=0.;head+=sip_phase*.072
	# Apartment path motion holds the floor and rolls weight through the
	# upper body; its arm cradles/painted garments are not turned into steps.
	if lively and gait_weight>.001:
		_walking_phase+=dt*(8.4 if _key in FINISH.CHILD else 6.9)
	_footfall=sin(_walking_phase)*gait_weight if lively else 0.
	body+=gesture_body+.026*_footfall
	arm+=gesture_arm-.055*_footfall
	head-=.018*_footfall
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
	var breath_gain:=.0042 if pinned else .0074
	if _key in ["father_push","swing_boy","holiday_hold","girl_glass_reach"] or (_key=="young_stand" and _segment=="BusStop"):
		breath_gain=0.0 # contact shells stay rigid; the head and loose details continue to move
	if _breath_window.z>0.:
		# The actual fitted card reads the same inhale for color and normals.
		# Keep the authored far card and its prop pin solve unchanged.
		var shift := Vector2((lag-breath)*.00065,breath*.0033) if lively else Vector2.ZERO
		_mat.set_shader_parameter("family_breath_shift",shift)
	_breathing_pixels=(breath*breath_gain+absf(_footfall)*.0072)*current.canvas_size.y
	var phase:=t+_phase
	_mat.set_shader_parameter("ink_clock",phase if lively else 0.)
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
	if _key in FINISH.STUDIO_POSES and not _crowd:
		_update_family_detail(eye, dt)
	if _key=="liza_seat" and _segment=="BusStop":
		_aim_cup()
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


func _release_family_detail() -> void:
	if not is_instance_valid(_family_live):
		return
	_mat.set_shader_parameter("use_live_card",false)
	_mat.set_shader_parameter("live_has_surface",false)
	_hybrid_live=false
	_family_live.hide()
	_family_live._viewport.render_target_update_mode=SubViewport.UPDATE_DISABLED
	if _family_live._layers:
		_family_live._layers.render_target_update_mode=SubViewport.UPDATE_DISABLED
	_family_live.queue_free()
	_family_live = null
	_family_warm_frames = 0
	_family_missed = 0.0
	_paper.show()


func _update_family_detail(eye: Camera3D, dt: float) -> void:
	# Prop/optical poses with specially fitted geometry or a drawn accessory
	# remain on their authored card. There must never be a viewport per mourner.
	# Keep the already-calibrated theatre geometry for seated, swinging,
	# flexing, mirrored, monochrome and optical costume cues. A near full
	# compositor feeds that existing mesh; the old prop overlays apply last.
	var specialized := _seat_hips.y>=0.0 or _mirrored_pose or _key=="father_floor" or scarf_mode!=0 or hide_held_tea
	specialized = specialized or _key in ["young_stand","swing_boy"] or _segment in ["Cemetery","Tower","BusStop"]
	specialized = specialized or _key in ["hero_lying","holiday_hold"]
	# Legacy star-bearing layers have an authored inverse relocation that
	# cannot be applied twice; the brief release keeps the exact old cue.
	if not eye or _paper.layers==0 or (scene_opacity<.035 and not studio_detail) or (star_released and not _author_rig and not studio_detail):
		_release_family_detail()
		return
	var distance := eye.global_position.distance_to(_paper.global_position)
	var limit := FAMILY_EXIT if is_instance_valid(_family_live) else FAMILY_ENTER
	var half_height := _paper.global_basis.y * _height * .40
	var center := _paper.global_position
	var in_frame := (eye.is_position_in_frustum(center)
		or eye.is_position_in_frustum(center + half_height)
		or eye.is_position_in_frustum(center - half_height))
	if not studio_detail and (not in_frame or distance > limit):
		_family_missed += dt
		if _family_missed > .20:
			_release_family_detail()
		return
	_family_missed = 0.0
	var snow := _mat.get_shader_parameter("snow_air_field") as Texture2D if _mat.get_shader_parameter("passage_air") else null
	if is_instance_valid(_family_live) and _family_live.snow_texture != snow:
		_release_family_detail()
		return
	if not is_instance_valid(_family_live):
		var path := (FAMILY_ART if _key in FAMILY_POSES else (PARISH_ART if _key in PROFILES or _key == "young_stand" else TABLEAU_ART)) + _key + "/"
		var rig_path := path + _key + ".rig.tres"
		if not ResourceLoader.exists(rig_path):
			return
		var reused := path.begins_with(PARISH_ART)
		var details := load(rig_path) as SpriteRigDef
		var masks := load(path + ("surface_masks.png" if reused else "sliced/surface_masks.png")) as Texture2D
		if details == null or masks == null:
			return
		_family_live = FAMILY_LIVE.new()
		_family_live.name = "RegisteredFamilyRig"
		if not _detail_normal_path.is_empty():
			# Local definition only; never change the shared art or its material.
			# All proxy bones now sample the detailed map in their own registered UV.
			details = details.duplicate(false) as SpriteRigDef
			details.composite_normal = _detail_normal_path
			details.set_meta(&"source_rig_path",rig_path)
		_family_live.rig_def = details
		_family_live.snow_texture = snow
		_family_live.mask_texture = masks
		_family_live.child_pose = _key in FINISH.CHILD
		_family_live.contact_pose = _key in CONSTRAINED_POSES
		if reused:
			var p := FINISH.make(details,_key,false)
			p.layer_fields = load(PARISH_ART + "parish_fields.res")
			p.layer_depths = {"legs":.23,"torso":.32,"arm_left":.36,"arm_right":.42,"scarf":.47,"cane":.28,"head":.32,"hair_far":.72,"hair":.78,"cap":.73,"eyes":.59,"glint":.59}
			p.gaze=0.0;p.follow=false;p.gaze_layer="";p.feet=false;p.curvature=0.0;p.approach=0.0
			_family_live.motion_profile=p
		elif details.motion_profile:
			var style := details.motion_profile.duplicate(false) as LivePaintingProfile
			FINISH.apply_pigment(style,_key,_family_live.contact_pose)
			_family_live.motion_profile = style
		_family_live.world_height = _height
		_family_live.render_scale = .55
		_family_live.billboard_mode = 0 if inspection_facing and not stage_locked_facing else 2
		_family_live.camera_parallax = false
		_family_live.self_illumination = float(_mat.get_shader_parameter("readable_fill"))
		_family_live.render_priority = _mat.render_priority
		_family_live.pose_key = _key
		_family_live.seed = _phase
		_family_live.stage_clock = _presentation_clock * motion_profile.tempo
		_family_live.exact_pose = not inspection_motion
		_family_live.story_angles = _hinges
		add_child(_family_live)
		_family_live._rig.set_process(false) # this actor publishes the pose ahead of both paint passes
		# Render two transparent warmup frames without adding a second silhouette.
		# The viewports stay eligible even though the world quad is invisible.
		_family_live._viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		if _family_live._layers:
			_family_live._layers.request_update()
		_family_warm_frames = 2
	if _family_warm_frames > 0:
		_family_warm_frames -= 1
	_hybrid_live = specialized and not studio_detail
	_family_live.sync_stage(0.0 if _family_warm_frames else scene_opacity, _hinges,
		inspection_motion and inspection_pose < 0, not inspection_motion, _paper.layers, _presentation_clock*motion_profile.tempo, _footfall)
	# Geometry, view-dependent light and authored costume/prop cues remain
	# on the existing mesh; the near compositor supplies living colour and
	# normals, never a parallel visible sprite. During warmup use the old card.
	var ready := _family_warm_frames==0
	_family_live._mesh.visible = not _hybrid_live
	_mat.set_shader_parameter("use_live_card",ready and _hybrid_live)
	if ready and _hybrid_live:
		_mat.set_shader_parameter("live_sheet",_family_live._viewport.get_texture())
		_mat.set_shader_parameter("live_has_surface",_family_live._layers!=null)
		if _family_live._layers:
			_mat.set_shader_parameter("live_surface",_family_live._layers.get_texture())
		if scarf_mode!=0 or hide_held_tea or (_key=="liza_seat" and _segment=="BusStop"):
			var trunk := _family_live.inverse_registered_rows(&"torso")
			var cuff := _family_live.inverse_registered_rows(&"arm")
			_mat.set_shader_parameter("live_trunk_x",trunk[0])
			_mat.set_shader_parameter("live_trunk_y",trunk[1])
			_mat.set_shader_parameter("live_cuff_x",cuff[0])
			_mat.set_shader_parameter("live_cuff_y",cuff[1])
	_paper.visible = not ready or _hybrid_live


func set_star_released()->void:
	star_released=true
	if not _author_rig:_mat.set_shader_parameter("released_star",true)
	if _key in ["girl_star","holiday_hold"]:inspection_motion=true
	var release:=.265 if _key=="holiday_hold" else (-.13 if _author_rig else .48)
	var motion := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	motion.tween_property(self,"wrist_release",release*1.07,.26)
	motion.tween_property(self,"wrist_release",release,.18).set_trans(Tween.TRANS_SINE)

func set_render_layer(layer:int)->void:
	_paper.layers=layer
	var contact:=get_node_or_null("Contact") as Sprite3D
	if contact:contact.layers=layer
	for mark in _support_shades:mark.layers=layer

func animated_pin_world(pin:Vector2,joint:StringName=&"torso")->Vector3:
	if not _sampling_pin and is_instance_valid(_family_live) and _family_warm_frames==0:
		return paper_pin_world(_family_live.animated_canvas_pin(pin, joint))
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
