extends Control
## The actual painted Demoness palms/cuffs from the north window. No player arms
## and no black cut. Animation is viewport-relative, including ultrawide.
const HANDS:=preload("res://assets/characters/demon_girl/window_bust/braced_palms.png")
var amount:=0.0:
	set(x):amount=x;queue_redraw()
func _ready()->void:
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
func _draw()->void:
	if amount<.001:return
	for i in 2:
		var a:=smoothstep(.0,.84,amount) if i==0 else smoothstep(.14,1.,amount)
		var side:float=-1. if i==0 else 1.
		var scale_h:=size.y*.88
		var w:=scale_h*.60
		var inside:=Vector2(size.x*.5+side*w*.38,size.y*.31)
		var outside:=Vector2(size.x*(.1 if i==0 else .90),-scale_h*.68)
		var center:=outside.lerp(inside,a)
		# Wrists reach down from behind and above, fingers overlap the sky.
		draw_set_transform(center,side*(.31+.20*(1.-a)),Vector2(1,-1))
		var region:=Rect2(65,229,213,363) if i==0 else Rect2(641,253,207,342)
		draw_texture_rect_region(HANDS,Rect2(Vector2(-w*.5,-scale_h*.5),Vector2(w,scale_h)),region,Color(.80,.75,.82,1.))
	draw_set_transform(Vector2.ZERO,0.,Vector2.ONE)
	draw_rect(Rect2(Vector2.ZERO,size),Color(.025,.018,.021,amount*.19))
