extends Node3D
## The same sheltered gust drives spindrift, the evergreen tips and a single
## world-space wind voice. This never edits the global phase/ambient wind or a gate.
var snow: CPUParticles3D
var sound: AudioStreamPlayer3D
var sprig: Node3D
var _t := 0.
var _weight := 0.
var _base := Vector3.ZERO
var _collar := false

func _ready() -> void:
	snow = CPUParticles3D.new()
	snow.name = "Косая позёмка"
	snow.amount = 105
	snow.lifetime = 1.6
	snow.fixed_fps = 32
	snow.local_coords = false
	snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(1.5,1.35,3.3)
	snow.gravity = Vector3(.42,-.80,-.18)
	snow.direction = Vector3(.92,-.32,-.26)
	snow.spread = 11.
	snow.initial_velocity_min = 2.6
	snow.initial_velocity_max = 4.4
	snow.scale_amount_min = .55
	snow.scale_amount_max = 1.25
	var grain := QuadMesh.new()
	grain.size = Vector2(.014,.046)
	var haze := StandardMaterial3D.new()
	haze.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.albedo_color = Color(.62,.69,.77,.38)
	var frost:=GradientTexture2D.new()
	frost.width=32;frost.height=48
	frost.fill=GradientTexture2D.FILL_RADIAL;frost.fill_from=Vector2(.5,.5);frost.fill_to=Vector2(1.,.5)
	var fade:=Gradient.new();fade.offsets=PackedFloat32Array([0.,.43,1.]);fade.colors=PackedColorArray([Color.WHITE,Color(1,1,1,.78),Color(1,1,1,0.)]);frost.gradient=fade
	haze.albedo_texture=frost
	grain.material = haze
	snow.mesh = grain
	snow.emitting = false
	add_child(snow)
	sound = AudioStreamPlayer3D.new()
	sound.stream = preload("res://assets/audio/foley_b/wind_gust.ogg")
	sound.name = "Ветер в хвое"
	sound.max_distance = 19.
	sound.volume_db = -50.
	add_child(sound)

func bind_spruce(model: Node3D) -> void:
	sprig = model
	_base = sprig.rotation

func drive(player: Node3D, station:float, story_stage:int, delta:float, gap_position:Vector3) -> void:
	_t += delta
	var pilgrimage := story_stage == GameState.Day2Stage.PILGRIMAGE
	var litia := story_stage == GameState.Day2Stage.LITIA
	var searching := story_stage == GameState.Day2Stage.SEARCH
	var wind := smoothstep(-44.,-28.,station) if (pilgrimage or litia) else 0.
	if searching:
		wind = lerpf(.58, .88, 1.-smoothstep(2.,16.,player.global_position.distance_to(gap_position)))
	_weight = move_toward(_weight,wind,delta*.98)
	if not snow: return
	var gust := .46+.54*pow(.5+.5*sin(_t*1.62),2.)
	snow.emitting = _weight > .015
	if _weight > .015:
		var anchor := player.global_position if (pilgrimage or litia) else gap_position.lerp(player.global_position,.65)
		snow.global_position = anchor+Vector3(-2.,1.2,-1.)
		sound.global_position = anchor+Vector3(-3.,1.55,-2.)
		snow.scale_amount_min = lerpf(.32,.80,_weight*gust)
		snow.scale_amount_max = lerpf(.62,1.45,_weight*gust)
		if not sound.playing: sound.play()
		sound.volume_db = lerpf(-38.,-12.5,_weight*gust)
	elif sound.playing: sound.stop()
	if is_instance_valid(sprig):
		sprig.rotation = _base + Vector3(.014*sin(_t*1.37),0.,-.035*gust)*_weight
	if pilgrimage and _weight > .62 and not _collar:
		_collar = true
		preload("res://scripts/game_cues.gd").play(self,preload("res://assets/audio/foley_b/cloth_layers.ogg"),-22.,.90)
