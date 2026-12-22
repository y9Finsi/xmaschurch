extends RefCounted
## Private finish per Snow Road pose. All pigments, white eyes and normals come
## from the original registered paintings. One GPU card per actor, no viewports.
const PROFILE := preload("res://addons/sprite_rig/live/profile.gd")
# x: normal relief, y: layer contact, z: local paper fill, w: garment inertia.
const SURFACE := {
 "liza_seat":Vector4(.29,.59,.245,.32), "liza_neutral":Vector4(.25,.49,.23,.35),
 "liza_arms":Vector4(.23,.57,.225,.19), "liza_camera":Vector4(.24,.55,.22,.14),
 "young_stand":Vector4(.32,.56,.25,.38), "young_tea":Vector4(.30,.64,.235,.19),
 "boy_ground":Vector4(.28,.47,.27,.18), "swing_boy":Vector4(.24,.54,.24,.16),
 "father_push":Vector4(.37,.56,.235,.27), "father_seat":Vector4(.34,.68,.235,.20),
 "father_stand":Vector4(.32,.53,.22,.19), "father_carry":Vector4(.29,.6,.235,.11),
 "holiday_hold":Vector4(.31,.61,.248,.08), "girl_star":Vector4(.22,.45,.26,.11),
 "girl_home":Vector4(.22,.44,.235,.16), "girl_glass":Vector4(.23,.49,.235,.12),
 "girl_glass_reach":Vector4(.23,.49,.235,.10), "hero_seat":Vector4(.32,.64,.205,.22),
 "hero_listen":Vector4(.30,.58,.20,.14), "hero_lying":Vector4(.28,.63,.19,0),
 "son_down":Vector4(.30,.64,.215,.17), "son_up":Vector4(.34,.61,.215,.20),
 "friend_cap":Vector4(.30,.48,.205,.32), "guest_jacket":Vector4(.31,.59,.215,.17),
 "guest_cap":Vector4(.32,.55,.22,.14), "guest_scarf":Vector4(.27,.59,.225,.16),
 "guest_man":Vector4(.30,.55,.223,.13), "guest_braid":Vector4(.23,.53,.227,.21),
 "guest_woman":Vector4(.24,.55,.225,.17), "mother":Vector4(.26,.52,.245,.25),
 "father_floor":Vector4(.29,.57,.22,.18),"friend_curls":Vector4(.27,.55,.205,.33),
}
const EYES := {
	"boy_ground": Vector4(0.4743,0.3370,0.5921,0.3320),
	"father_carry": Vector4(0.4774,0.0910,0.5968,0.0890),
	"father_floor": Vector4(0.5896,0.1600,0.6532,0.1590),
	"father_push": Vector4(0.8316,0.1510,0.8316,0.1510),
	"father_seat": Vector4(0.4321,0.1260,0.5196,0.1120),
	"father_stand": Vector4(0.3544,0.0710,0.2360,0.0890),
	"friend_cap": Vector4(0.3794,0.1040,0.4492,0.0960),
	"friend_curls": Vector4(0.8077,0.1130,0.8868,0.1230),
	"girl_glass": Vector4(0.4298,0.1280,0.2807,0.1470),
	"girl_glass_reach": Vector4(0.5128,0.1350,0.3462,0.1490),
	"girl_home": Vector4(0.5046,0.2060,0.4120,0.2480),
	"girl_star": Vector4(0.5911,0.1370,0.5177,0.1400),
	"guest_braid": Vector4(0.3943,0.0690,0.3943,0.0690),
	"guest_cap": Vector4(0.4082,0.1090,0.3082,0.1110),
	"guest_jacket": Vector4(0.4961,0.0900,0.3516,0.0750),
	"guest_man": Vector4(0.5361,0.1030,0.6683,0.1080),
	"guest_scarf": Vector4(0.4159,0.0960,0.6121,0.0960),
	"guest_woman": Vector4(0.6652,0.1160,0.5112,0.1170),
	"hero_listen": Vector4(0.5889,0.1750,0.6745,0.1820),
	"hero_lying": Vector4(0.8430,0.4517,0.8730,0.5597),
	"hero_seat": Vector4(0.6730,0.1700,0.7664,0.1950),
	"holiday_hold": Vector4(0.3230,0.0920,0.4091,0.0890),
	"liza_arms": Vector4(0.5948,0.0830,0.4684,0.0830),
	"liza_camera": Vector4(0.5922,0.1080,0.5922,0.1080),
	"liza_neutral": Vector4(0.6000,0.0830,0.4240,0.0830),
	"liza_seat": Vector4(0.5471,0.1210,0.4631,0.1200),
	"mother": Vector4(0.4276,0.1060,0.5140,0.1070),
	"son_down": Vector4(0.3612,0.2377,0.2835,0.2613),
	"son_up": Vector4(0.3588,0.1230,0.4262,0.1090),
	"swing_boy": Vector4(0.4300,0.2280,0.5740,0.2280),
	"young_stand": Vector4(0.4707,0.0890,0.5230,0.0960),
	"young_tea": Vector4(0.5353,0.1270,0.6235,0.1200),
}
const CHILD := ["boy_ground","swing_boy","girl_home","girl_star","girl_glass","girl_glass_reach"]
# These tableaux look at someone in the memory, not at the viewer.
const WITNESS := ["boy_ground","swing_boy","father_seat","father_push","father_stand","father_carry","holiday_hold","girl_star","liza_camera","son_down","son_up","hero_lying"]
const STUDIO_POSES := ["boy_ground","father_seat","liza_seat","swing_boy","father_push","young_stand","young_tea","holiday_hold","liza_camera","son_down","son_up","guest_woman","guest_cap","guest_scarf","guest_man","guest_jacket","guest_braid","friend_cap","hero_seat","liza_arms","girl_home","hero_lying","hero_listen","liza_neutral","girl_glass","girl_glass_reach","father_stand"]

static func values(key:String)->Vector4:
 return SURFACE.get(key,Vector4(.27,.5,.235,.18))

static func make(rig:SpriteRigDef,key:String,crowd:bool)->LivePaintingProfile:
 var p:=rig.motion_profile.duplicate(false) as LivePaintingProfile if rig.motion_profile else PROFILE.new() as LivePaintingProfile
 var v:=values(key)
 p.resource_name="SnowRoad/"+key
 p.relief=v.x;p.contact=v.y;p.inertia=v.w
 p.moving_normals=true
 p.volume=.88 if key.begins_with("liza") or key=="holiday_hold" else 1.0
 p.bounce=.27 if crowd else .41
 p.cel=.32 if crowd else .43
 p.rim=.035 if crowd else .08
 p.highlights=.07 if crowd else (.19 if key in ["young_tea","liza_camera"] else .14)
 p.line=.12 if crowd else (.09 if key.begins_with("girl_") else .15)
 p.follow=not crowd and key not in WITNESS
 p.gaze=.0 if key in CHILD or not p.follow else .56
 p.breathing=0. if key=="hero_lying" or key=="holiday_hold" else (.30 if crowd else .70)
 p.tempo=.84 if crowd else (.90 if key.ends_with("seat") else 1.)
 p.hair=.0 if crowd or key in ["hero_lying","holiday_hold","father_push","swing_boy"] else .36
 p.weight=.28 if crowd else .5
 p.lod=true;p.paint_fps=8 if crowd else 24
 var e:Vector4=EYES.get(key,Vector4(-2,-2,-2,-2))
 p.left_eye=Vector2(e.x,e.y);p.right_eye=Vector2(e.z,e.w)
 for layer in rig.layers:
  if layer.key=="head":
   p.head_pivot=layer.pivot/Vector2(rig.canvas_size)
 p.hair_span=Vector2(maxf(0.,p.head_pivot.y-.09),p.head_pivot.y+.019)
 # The secondary window is the lower shirt/coat or cuff, never a child's body.
 p.center=Vector2(.50,.44) if key not in CHILD else Vector2(.60,.55)
 p.radius=Vector2(.35,.182) if key not in CHILD else Vector2(.24,.13)
 return p

static func bind(material:ShaderMaterial,p:LivePaintingProfile,key:String,crowd:bool)->void:
 material.set_shader_parameter("live_style",Vector4(p.rim,p.contact,p.highlights,p.cel))
 material.set_shader_parameter("live_bounce",p.bounce)
 material.set_shader_parameter("relief",p.relief if p.moving_normals else 0.)
 material.set_shader_parameter("readable_fill",values(key).z*(.90 if crowd else 1.))
 material.set_shader_parameter("ink_line",p.line)
 material.set_shader_parameter("relief_volume",p.volume)
 material.set_shader_parameter("eye_a",p.left_eye)
 material.set_shader_parameter("eye_b",p.right_eye)
 var eye_dist:=p.left_eye.distance_to(p.right_eye)
 var rad_x:=clampf(eye_dist*.41,.018,.075)
 if p.left_eye==p.right_eye:rad_x=.044
 material.set_shader_parameter("eye_radius",Vector2(rad_x,clampf(rad_x*rig_aspect(p,key),.012,.036)))
 material.set_shader_parameter("garment_window",Vector4(p.center.x,p.center.y,p.radius.x,p.radius.y))

static func rig_aspect(_p:LivePaintingProfile,key:String)->float:
 return .68 if key in ["girl_star","girl_home","hero_lying"] else .49
