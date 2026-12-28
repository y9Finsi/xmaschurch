extends Node3D
## Flat cutouts like the parishioners. Each pose is drawn once, in sprite pixels.
## No mesh rig, world lighting or camera-dependent facial features.
enum Role { WIFE, CHILD, VASYA, QUIET, CURLY }
@export var role: Role = Role.WIFE
const HEIGHT := [1.69,.84,1.72,1.73,1.68]
const EDGES := ["#a27d62","#6c849b","#967452","#708099","#8a8071"]
const COATS := ["#211d26","#1a212b","#211e21","#191f2a","#1b2223"]
const BLACK := "#101016"
const FOLD := "#393641"
const EYE := "#ded8b9"
const POSES := 6
var _poses: Array[Texture2D] = []
@onready var _sprite := Sprite3D.new()
var _walking := false
var _time := 0.0
var _gesture := 0.0

func _ready() -> void:
	_sprite.name = "Silhouette"
	_sprite.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_sprite.pixel_size = HEIGHT[role] / (98.0 if role==Role.CHILD else 191.0)
	_sprite.offset.y = 97.0
	_sprite.modulate = Color(.83,.83,.86)
	_add_contact()
	_sprite.shaded = false
	_sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	_sprite.alpha_scissor_threshold = .42
	_sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_sprite)
	preload("res://addons/sprite_rig/live/cutout.gd").attach(_sprite, 1.0, preload("res://scenes/characters/profiles/dream.tres"))
	for pose in POSES:
		var image := Image.new()
		if image.load_svg_from_string(_draw_pose(pose)) != OK:
			push_error("Cannot draw Dream 1 pose %s for %s" % [pose,role])
			set_process(false)
			return
		_poses.append(ImageTexture.create_from_image(image))
	_sprite.texture = _poses[0]

func _add_contact() -> void:
	var fade := GradientTexture2D.new()
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(.5,.5)
	fade.fill_to = Vector2(1,.5)
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(.028,.026,.055,.68),Color(.045,.052,.09,0.)])
	var contact := Sprite3D.new()
	contact.name = "Contact"
	contact.texture = fade
	contact.rotation.x = -PI*.5
	contact.pixel_size = .013
	contact.scale.y = .63
	contact.position.y = .022
	contact.shaded = false
	contact.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(contact)


func set_walking(walking: bool) -> void:
	_walking = walking
	_time = 0.0

func gesture(_cue := 0) -> void:
	_gesture = 2.25

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_gesture = maxf(0.,_gesture-delta)
	var frame := 0
	if _walking:
		frame = [0,4,0,5][int(_time*7.5)%4]
	elif _gesture > 0.0:
		frame = clampi(int(minf(_gesture,2.25-_gesture)*9.),0,3)
	elif role == Role.CHILD or role == Role.CURLY:
		frame = [0,1,2,3,4,5,5,4,3,2,1,0][int(_time*(5.2 if role == Role.CHILD else 2.4))%12]
	_sprite.texture = _poses[frame]
	_sprite.scale.y = 1.0+.005*sin(_time*1.72+role)

func _path(d: String, fill: String, stroke := "none", width := 1.0) -> String:
	return '<path d="%s" fill="%s" stroke="%s" stroke-width="%s"/>' % [d,fill,stroke,width*.72]

func _eyes(x: int,y: int,spacing: int) -> String:
	return '<path d="M%d %dh3v4h-3z m%d 0h3v4h-3z" fill="%s"/>' % [x,y,spacing,EYE]

func _draw_pose(frame: int) -> String:
	var edge: String = EDGES[role]
	var coat: String = COATS[role]
	# Only these two adult cels swing beyond the original transparent canvas.
	# Symmetrical overscan keeps the same 80px art center, floor and scale.
	# In particular the Day 2 child subtype still uses its original canvas.
	var margin := 16 if role in [Role.WIFE, Role.VASYA] else 0
	var width := 160+2*margin
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="204" viewBox="%d 0 %d 204">' % [width,-margin,width]
	if role == Role.CHILD:
		svg += _child(frame)
	else:
		svg += _adult(frame,coat,edge)
	svg += '</svg>'
	return svg

func _adult(frame: int,coat: String,edge: String) -> String:
	var wife: bool = role == Role.WIFE
	var spread: int = 0 if not wife else (8 if frame==4 else (-6 if frame==5 else 0))
	var s := '<g transform="rotate(%d 73 125)">' % spread
	s += _path("M62 111L83 108 78 167 75 189 77 199 53 199Q51 195 61 190L60 160Z",BLACK,edge,.65) + '</g>'
	s += '<g transform="rotate(%d 89 125)">' % -spread
	s += _path("M80 108L101 109 99 157 104 189Q117 194 114 199L88 199 84 174Z",BLACK,edge,.7) + '</g>'
	if wife:
		s += '<g transform="rotate(%d 58 53)">' % (min(frame,3)*20 if frame<4 else 0)
		s += _path("M64 45Q53 43 49 57L47 79 40 102 39 108 45 109 52 105 59 86 64 72Z",coat,edge)
		s += _path("M41 105L39 115 41 124 44 124 46 116 51 113 50 105Z",BLACK,edge,.85)
		s += _path("M42 98L53 102 52 106 41 103Z",FOLD) + '</g>'
		s += _path("M69 37L88 35 101 47 99 78 104 105 110 153Q85 160 53 154L58 107 56 62 61 46Z",coat,edge)
		s += _path("M63 44L75 63 93 41 81 66 78 107 72 109 73 63ZM60 110L100 106 104 112 91 113 94 147 84 116 76 115 67 149 69 115 59 116Z",FOLD)
		s += _path("M62 75L70 80 60 78M86 89L99 83 93 89M72 67h3v3h-3zM73 79h3v3h-3zM73 92h3v3h-3z",edge)
		s += '<g transform="rotate(6 97 53)">'
		s += _path("M94 45Q104 44 107 61L109 83 103 111 96 119 91 114 95 84 91 64Z",coat,edge)
		s += _path("M96 83L106 77 104 83ZM94 103L105 100 104 104 94 106Z",FOLD) + '</g>'
		s += '<g transform="rotate(-10 79 40)">'
		s += _path("M64 20Q61 7 77 7 93 5 96 18 112 10 108 29L98 33 96 45 87 40 75 47 63 37 60 26Z",BLACK,edge)
		s += _path("M62 24Q73 23 76 12L87 22 95 24Q84 17 81 9Q66 9 62 24Z",FOLD)
		s += _eyes(66,28,10) + '</g>'
	else:
		var hem: int = 137 if role==Role.QUIET else 117
		s += _path("M63 37L92 36Q112 40 113 60L110 89 115 %dQ80 %d 48 %dL53 87 49 60Q47 44 63 37Z" % [hem,hem+7,hem],coat,edge)
		s += _path("M55 42L77 57 101 40 96 52 80 61 78 115 75 59 58 51ZM52 102L72 94 68 101ZM91 92L106 100 90 97Z",FOLD)
		s += _path("M61 37L66 27 94 28 101 44 83 50 68 48Z","#2b2a32")
		s += _path("M64 27Q59 10 76 9Q96 6 97 24L92 39 83 45 69 40Z",BLACK,edge,.75)
		if role==Role.VASYA:
			s += _path("M61 25L64 14Q74 1 92 11L100 20 106 25 80 21Z","#29262b",edge)
			s += _path("M57 48Q43 46 44 71L43 99 50 114 60 105 56 87 64 64Z",coat,edge)
			s += '<g transform="rotate(%d 104 55)">' % (-min(frame,3)*37)
			s += _path("M99 47Q110 44 114 66L123 85 116 104 111 112 105 106 108 87 96 69Z",coat,edge) + '</g>'
			s += _path("M50 96L55 95 57 105 62 109 66 129 53 132 48 111 52 106Z","#203333",edge)
			s += _path("M50 115L62 112 64 120 52 123Z","#766755")
		elif role==Role.QUIET:
			s += _path("M61 23Q62 8 69 8L78 3 90 9 98 23Z","#242631",edge)
			s += _path("M61 18L97 17 99 24 60 25Z",FOLD)
			s += _path("M54 48Q43 52 45 77L50 90 99 82 95 71 62 73 64 56M106 48Q121 55 114 83L69 91 66 81 100 72Z",coat,edge,.72)
			s += _path("M72 45L86 44 95 69 82 71Z","#393743")
		else:
			s += _path("M57 35Q51 17 65 10L76 6Q107 4 105 39L92 47 94 25Q82 13 68 23L67 40Z","#292731",edge)
			s += _path("M54 46Q43 45 30 80L49 99 57 94 46 78 60 65Z",coat,edge)
			s += '<g transform="rotate(%d 107 68)">' % (-frame*9)
			s += _path("M103 42Q119 45 122 79L106 98 95 90 109 75 98 58Z",coat,edge)
			s += _path("M92 63L97 62 99 74 104 77 108 97 95 100 91 79 94 75Z","#1f302b",edge)
			s += _path("M93 82L104 80 106 88 94 90Z","#79715e") + '</g>'
		s += _eyes(72,28,12)
	return s

func _child(frame: int) -> String:
	var s := _path("M55 149L62 133 92 134Q111 141 109 173L99 184 53 184Z","#202431","#778899")
	s += _path("M58 170Q37 161 35 181 35 197 61 198L112 194Q132 181 114 171L98 170 80 181Z",BLACK,"#708196")
	s += _path("M44 185L74 190 105 181 81 194 56 193ZM56 153L100 156 99 161 54 158Z",FOLD)
	s += '<g transform="rotate(%d 81 145)">' % (-frame*3)
	s += _path("M57 116Q60 98 86 101 106 106 103 127L96 139 72 142 60 132Z",BLACK,"#8b92a1")
	s += _path("M56 121Q57 95 89 101L105 112 94 111 89 119 85 112 75 118 70 113Z","#262630")
	s += _eyes(64,123,13) + '</g>'
	s += _path("M101 145Q114 149 110 170L91 179 87 170 98 163Z","#191d27","#757483")
	s += '<g transform="rotate(%d 59 151)">' % (frame*11-20)
	s += _path("M57 146Q46 148 41 159L32 173 42 179 61 163Z","#1b1e28","#7d8394")
	s += _path("M25 167H39V181H25Z","#975337","#c68a59") + '</g>'
	return s
