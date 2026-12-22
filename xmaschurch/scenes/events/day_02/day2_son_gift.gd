extends "res://scenes/dreams/dream_1/dream1_actor.gd"
## A standing/action pose for the original room child, only in the short visit.
## The ink, sweater stripe, head paths, hair and eye marks reuse his seated art.
## The christmas ball itself is the actual shared Day 3 prop, not baked into ink.
var eye:Camera3D
var gift:Node3D
var raise:=0.
var raised_before:=false
var last_grip:=Vector3.ZERO
var gift_at_hand:=false
const GRIPS:=[Vector2(48,128),Vector2(46,120),Vector2(43,113),Vector2(40,105),Vector2(54,124),Vector2(50,120)]

func _ready()->void:
	role=Role.CHILD
	super._ready()
	_sprite.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_sprite.pixel_size=.00825

func _child(frame:int)->String:
	var edge:="#748196"
	var arm:=Vector2(GRIPS[frame])
	var bob:= -2 if frame in [4,5] else 0
	var stride:float=1. if frame==4 else (-1. if frame==5 else 0.)
	var s:=""
	for side in [-1.,1.]:
		var hi:=Vector2(80+side*9,141+bob)
		var knee:=Vector2(hi.x+side*(6.+5.*stride),167-absf(stride)*3)
		var toe:=Vector2(hi.x+side*(8.+5.*stride)+stride*8.,195.-maxf(0.,stride*side)*14.)
		s+=_path("M%.1f %.1f Q%.1f %.1f %.1f %.1f L%.1f %.1f Q%.1f %.1f %.1f %.1f L%.1f %.1f Z"%[hi.x-6.,hi.y,knee.x-5.,knee.y,toe.x-6.,toe.y,toe.x+5.,toe.y,knee.x+5.,knee.y+3.,hi.x+7.,hi.y+5.,hi.x+5.,hi.y],"#1b202b",edge,.85)
		s+=_path("M%.1f %.1f Q%.1f %.1f %.1f %.1f L%.1f %.1f L%.1f %.1f Z"%[toe.x-5.,toe.y-3.,toe.x-11.,toe.y+1.,toe.x-8.,toe.y+3.,toe.x+7.,toe.y+3.,toe.x+5.,toe.y-3.],BLACK,edge,.82)
	s+='<g transform="translate(0 %d)">'%bob
	s+=_path("M63 98Q78 91 92 98L103 103 103 145Q85 152 56 145L56 112Z","#202431","#778899")
	s+=_path("M58 124L101 121L102 127L58 130Z","#404554")
	s+=_path("M96 104Q105 105 108 120L112 135Q111 140 105 139L98 130L92 114Z","#191d27",edge)
	s+=_path("M106 135Q100 144 106 147Q111 145 113 138Z",BLACK,edge,.85)
	s+=_path("M62 102Q51 102 50 120L%.1f %.1f Q%.1f %.1f %.1f %.1f L62 127 69 111Z"%[arm.x-1.,arm.y+2.,arm.x-6.,arm.y-3.,arm.x+6.,arm.y-6.],"#1b1e28","#7d8394")
	s+=_path("M%.1f %.1f Q%.1f %.1f %.1f %.1f L%.1f %.1f L%.1f %.1f Z"%[arm.x+4.,arm.y-4.,arm.x-5.,arm.y-6.,arm.x-5.,arm.y,arm.x-1.,arm.y+3.,arm.x+5.,arm.y],BLACK,edge,.8)
	s+='<g transform="translate(0 -41) rotate(-3 81 132)">'
	s+=_path("M57 116Q60 98 86 101 106 106 103 127L96 139 72 142 60 132Z",BLACK,"#8b92a1")
	s+=_path("M56 121Q57 95 89 101L105 112 94 111 89 119 85 112 75 118 70 113Z","#262630")
	s+=_eyes(64,123,13)+'</g></g>'
	return s

func gesture(_kind:int=0)->void:
	raised_before=true
	var t:=create_tween().set_trans(Tween.TRANS_SINE)
	t.tween_property(self,"raise",1.,.31)

func _process(dt:float)->void:
	if not is_visible_in_tree() or _poses.size()!=POSES:return
	_time+=dt
	var frame:int=[0,4,0,5][int(_time*8.2)%4] if _walking else clampi(roundi(raise*3.),0,3)
	_sprite.texture=_poses[frame]
	_sprite.scale.y=1.+.003*sin(_time*2.)
	if not is_instance_valid(eye) or not is_instance_valid(gift):return
	var v:=eye.global_position-global_position;v.y=0.;v=v.normalized()
	var right:=Vector3.UP.cross(v).normalized()
	var grip:=Vector2(GRIPS[frame])
	var bob:= -2. if frame in [4,5] else 0.
	last_grip=global_position+right*(grip.x-80.)*_sprite.pixel_size+Vector3.UP*(199.-grip.y-bob)*_sprite.pixel_size*_sprite.scale.y+v*.045
	gift.global_position=last_grip
	gift.rotation.z=.06*sin(_time*(8.7 if _walking else 2.2))*(1. if _walking else .35)
	gift_at_hand=true
