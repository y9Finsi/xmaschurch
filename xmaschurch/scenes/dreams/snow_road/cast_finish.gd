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
 "girl_glass_reach":Vector4(.23,.49,.235,.10), "girl_vision_down":Vector4(.23,.49,.235,.10), "hero_seat":Vector4(.32,.64,.205,.22),
 "hero_listen":Vector4(.30,.58,.20,.14), "hero_lying":Vector4(.28,.63,.19,0),
 "son_down":Vector4(.30,.64,.215,.17), "son_up":Vector4(.34,.61,.215,.20),
 "friend_cap":Vector4(.30,.48,.205,.32), "guest_jacket":Vector4(.31,.59,.215,.17),
 "guest_cap":Vector4(.32,.55,.22,.14), "guest_scarf":Vector4(.27,.59,.225,.16),
 "guest_man":Vector4(.30,.55,.223,.13), "guest_braid":Vector4(.23,.53,.227,.21),
 "guest_woman":Vector4(.24,.55,.225,.17), "mother":Vector4(.26,.52,.245,.25),
 "father_floor":Vector4(.29,.57,.22,.18),"friend_curls":Vector4(.27,.55,.205,.33),
}
# Individual finish: cloth detail / hair lobe exponent / peak scale / pale-paint trim.
# Teen/child and pale linen peaks are broad and restrained; muted wool,
# night funeral silhouettes and face ink stay distinct. Not light energy.
const PIGMENT := {
 "boy_ground":Vector4(0.380,58.000,0.690,0.420),
 "swing_boy":Vector4(0.430,57.000,0.680,0.430),
 "father_seat":Vector4(0.730,53.000,0.720,0.260),
 "father_push":Vector4(0.880,52.000,0.700,0.270),
 "father_stand":Vector4(0.810,52.000,0.720,0.290),
 "liza_seat":Vector4(0.690,42.000,0.880,0.360),
 "liza_neutral":Vector4(0.680,41.000,0.870,0.330),
 "liza_arms":Vector4(0.640,40.000,0.840,0.340),
 "liza_camera":Vector4(0.590,45.000,0.830,0.340),
 "young_stand":Vector4(0.790,43.000,0.870,0.300),
 "young_tea":Vector4(0.720,46.000,0.800,0.320),
 "holiday_hold":Vector4(0.490,52.000,0.730,0.430),
 "girl_star":Vector4(0.340,58.000,0.700,0.570),
 "girl_home":Vector4(0.400,56.000,0.730,0.520),
 "girl_glass":Vector4(0.390,56.000,0.740,0.570),
 "girl_glass_reach":Vector4(0.420,54.000,0.730,0.560),
 "girl_vision_down":Vector4(0.400,55.000,0.720,0.570),
 "son_down":Vector4(0.760,46.000,0.810,0.350),
 "son_up":Vector4(0.700,46.000,0.820,0.360),
 "hero_seat":Vector4(0.700,48.000,0.820,0.310),
 "hero_listen":Vector4(0.730,49.000,0.780,0.300),
 "hero_lying":Vector4(0.520,50.000,0.720,0.340),
 "father_carry":Vector4(0.690,47.000,0.760,0.370),
 "father_floor":Vector4(0.680,48.000,0.730,0.370),
 "mother":Vector4(0.660,49.000,0.750,0.340),
 "friend_cap":Vector4(0.720,54.000,0.770,0.280),
 "friend_curls":Vector4(0.670,42.000,0.860,0.320),
 "guest_woman":Vector4(0.580,55.000,0.640,0.250),
 "guest_cap":Vector4(0.650,55.000,0.700,0.260),
 "guest_scarf":Vector4(0.560,48.000,0.630,0.290),
 "guest_man":Vector4(0.620,58.000,0.620,0.260),
 "guest_jacket":Vector4(0.430,59.000,0.640,0.350),
 "guest_braid":Vector4(0.580,42.000,0.770,0.380),
}
# One-card registered material response: cloth / face / hair / unknown.
# Glass, eyes and removed props retain their authored scene-specific passes.
const MATERIAL_GLOSS := {
 "boy_ground":Vector4(0.083,0.145,0.330,0.154),
 "swing_boy":Vector4(0.100,0.143,0.330,0.149),
 "father_seat":Vector4(0.079,0.170,0.310,0.166),
 "father_push":Vector4(0.081,0.172,0.310,0.164),
 "father_stand":Vector4(0.083,0.170,0.320,0.159),
 "liza_seat":Vector4(0.100,0.170,0.490,0.169),
 "liza_neutral":Vector4(0.102,0.175,0.480,0.165),
 "liza_arms":Vector4(0.094,0.170,0.460,0.162),
 "liza_camera":Vector4(0.087,0.168,0.450,0.160),
 "young_stand":Vector4(0.069,0.189,0.420,0.183),
 "young_tea":Vector4(0.068,0.178,0.400,0.173),
 "holiday_hold":Vector4(0.084,0.141,0.360,0.165),
 "girl_star":Vector4(0.074,0.142,0.370,0.154),
 "girl_home":Vector4(0.066,0.151,0.400,0.163),
 "girl_glass":Vector4(0.058,0.148,0.390,0.158),
 "girl_glass_reach":Vector4(0.062,0.148,0.390,0.158),
 "girl_vision_down":Vector4(0.060,0.150,0.390,0.159),
 "son_down":Vector4(0.082,0.178,0.430,0.173),
 "son_up":Vector4(0.084,0.180,0.420,0.170),
 "hero_seat":Vector4(0.084,0.165,0.440,0.175),
 "hero_listen":Vector4(0.079,0.166,0.430,0.168),
 "hero_lying":Vector4(0.073,0.155,0.400,0.157),
 "father_carry":Vector4(0.070,0.165,0.390,0.173),
 "father_floor":Vector4(0.062,0.170,0.400,0.174),
 "mother":Vector4(0.069,0.167,0.400,0.166),
 "friend_cap":Vector4(0.074,0.166,0.340,0.165),
 "friend_curls":Vector4(0.075,0.173,0.460,0.169),
 "guest_woman":Vector4(0.063,0.162,0.350,0.154),
 "guest_cap":Vector4(0.077,0.160,0.320,0.162),
 "guest_scarf":Vector4(0.062,0.163,0.370,0.153),
 "guest_man":Vector4(0.073,0.160,0.310,0.147),
 "guest_jacket":Vector4(0.081,0.146,0.320,0.159),
 "guest_braid":Vector4(0.074,0.164,0.420,0.155),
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
	"girl_vision_down": Vector4(.55,.127,.36,.144),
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
const CHILD := ["boy_ground","swing_boy","girl_home","girl_star","girl_glass","girl_glass_reach","girl_vision_down","guest_jacket","holiday_hold"]
# These tableaux look at someone in the memory, not at the viewer.
const WITNESS := ["boy_ground","swing_boy","father_seat","father_push","father_stand","father_carry","holiday_hold","girl_star","liza_camera","son_down","son_up","hero_lying"]
const STUDIO_POSES := ["boy_ground","father_seat","liza_seat","swing_boy","father_push","young_stand","young_tea","holiday_hold","liza_camera","son_down","son_up","guest_woman","guest_cap","guest_scarf","guest_man","guest_jacket","guest_braid","friend_cap","hero_seat","liza_arms","girl_home","hero_lying","hero_listen","liza_neutral","girl_glass","girl_glass_reach","girl_vision_down","father_stand","father_carry","father_floor","friend_curls","mother","girl_star"]

static func values(key:String)->Vector4:
 return SURFACE.get(key,Vector4(.27,.5,.235,.18))

static func make(rig:SpriteRigDef,key:String,crowd:bool)->LivePaintingProfile:
 var p:=rig.motion_profile.duplicate(false) as LivePaintingProfile if rig.motion_profile else PROFILE.new() as LivePaintingProfile
 var v:=values(key)
 apply_pigment(p,key,false,crowd)
 p.resource_name="SnowRoad/"+key
 p.relief=1.44;p.contact=v.y;p.inertia=v.w
 p.moving_normals=true
 p.volume=.88 if key.begins_with("liza") or key=="holiday_hold" else 1.0
 p.bounce=.38 if crowd else .56
 p.cel=.40 if crowd else .54
 p.rim=1.44
 p.highlights=1.44
 p.line=.40 if crowd else .90
 p.follow=not crowd and key not in WITNESS and key not in CHILD
 p.gaze=.0 if key in CHILD or not p.follow else .56
 p.breathing=.16 if key in ["hero_lying","holiday_hold"] else (.65 if crowd else .92)
 p.tempo=.84 if crowd else (.90 if key.ends_with("seat") else 1.)
 p.hair=.0 if crowd or key in ["hero_lying","holiday_hold","father_push","swing_boy"] else .36
 p.weight=.28 if crowd else .5
 p.lod=true;p.paint_fps=12 if crowd else 24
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

static func apply_pigment(p:LivePaintingProfile,key:String,constrained:bool,crowd:=false)->void:
 var art:Vector4=PIGMENT.get(key,Vector4(.58,44.,.94,.24))
 # Retain the authored crowd budget. Lower highlight strength by material
 # without invoking the more expensive registered card map for a mourner.
 p.pigment_detail=.32 if crowd else art.x*(.88 if constrained else 1.)
 p.lock_exponent=art.y
 p.peak_scale=art.z
 p.bright_trim=art.w

static func bind(material:ShaderMaterial,p:LivePaintingProfile,key:String,crowd:bool)->void:
 p.bind_pigment(material)
 material.set_shader_parameter("cast_material_gloss",MATERIAL_GLOSS.get(key,Vector4(.076,.171,.39,.164)))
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
