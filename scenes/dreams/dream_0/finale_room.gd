extends Node3D
## A bounded, entirely black walkable set, with separate anchors for the two seats.
const ANGELESSA := preload("res://scenes/characters/angelessa/angelessa_3d.tscn")
const SeatedAngelessa := preload("res://scenes/characters/angelessa/angelessa_3d.gd")
const ANGELESSA_SPEAKER := "Ангелесса"
const WOODEN_CHAIR := preload("res://scenes/props/wooden_chair.tscn")
const WINGBACK := preload("res://assets/models/psx_furniture_clean/PSX_Furniture_1_Clean_GLB/GLB_Clean/armchair_wingback.glb")
# Single CC0 strike, unchanged attack; the late decay is stretched to
# survive the renderer/scene-load gap without restarting in the morning.
const BELL := preload("res://assets/audio/story_a/dream_1_drop_bell.ogg")
const FALL_AIR := preload("res://assets/audio/foley_b/wind_gust.ogg")
const FALL_STREAKS := preload("res://assets/shaders/dream_1_fall_streaks.gdshader")
const DAY4_FALL_STREAKS := preload("res://assets/shaders/day4_fall_edges.gdshader")
const DROP_SECONDS := 7.0
const CLOSE_SECONDS := .83
const SPAWN := Vector3(.26, .045, 14.5)
const LIGHT_SHAFT := preload("res://scenes/environment/atmosphere_reset/chair_air.gdshader")
const VOID_AIR := preload("res://assets/audio/sfx/dreamscape_loop.wav")
var _air: AudioStreamPlayer
var _shafts: Array[ShaderMaterial] = []
var _dust: CPUParticles3D
var _floor_view: MeshInstance3D
const SEAT_SPOT := Vector3(0, 0.009, 0.0)
const CHAIR_SPOT := Vector3(0.15, 0.0, -1.89)
const SEATED_EYE := Vector3(0, 1.12, .04)
const FOCUS := Vector3(.15, .73, -1.83)

var wood_chair: SeatTarget
var seat_visual: Node3D
var chair: Node3D
var actor: SeatedAngelessa
var _completed_angelessa_lines: Array[String] = []
var _walkable: StaticBody3D
var _practical: SpotLight3D
var _key: SpotLight3D
var _fill: OmniLight3D
var _fall_air: AudioStreamPlayer
var _fall_streaks: ShaderMaterial
var _fall_edge_light: OmniLight3D
var _fall_canvas: CanvasLayer


class SeatTarget extends StaticBody3D:
	var enabled: Callable
	var on_seat: Callable

	func get_prompt() -> String:
		return "[E] Сесть" if enabled.is_valid() and enabled.call() else ""

	func interact(_player: Node = null) -> void:
		if not get_prompt().is_empty() and on_seat.is_valid():
			on_seat.call()


func create(can_sit: Callable, on_sit: Callable) -> void:
	var solid := StaticBody3D.new()
	solid.name = "InvisibleFloorAndBounds"
	_walkable = solid
	add_child(solid)
	var back := SPAWN.z + 2.
	var center := (back-.71)*.5
	_box(solid, Vector3(0,-.19,center), Vector3(6.,.38,back+1.))
	for side in [-1.,1.]:
		_box(solid, Vector3(side*2.7,1.1,center), Vector3(.3,2.2,back+1.))
	_box(solid, Vector3(0,1.1,back), Vector3(5.4,2.2,.25))
	_box(solid, Vector3(0,1.1,-.71), Vector3(5.4,2.2,.25))
	_void_atmosphere()

	wood_chair = SeatTarget.new()
	wood_chair.name = "WoodChairInteract"
	wood_chair.position = SEAT_SPOT
	wood_chair.enabled = can_sit
	wood_chair.on_seat = on_sit
	add_child(wood_chair)
	_box(wood_chair, Vector3(0,.42,0), Vector3(.46,.84,.52))
	seat_visual = WOODEN_CHAIR.instantiate()
	wood_chair.add_child(seat_visual)
	seat_visual.name = "WoodenChairWithBackrest"

	_practical = _spot("WoodChairTopLight", Vector3(-.43, 4.15, .55), Vector3(0,.37,0), Color("#ffe9c3"), 11.8, 6.4, 23.5, true)
	_spot("CoolRim", Vector3(1.56,2.46,-1.38), Vector3(0,.62,0), Color("#84aeeb"), 2.2, 3.85, 24., false)
	chair = Node3D.new()
	chair.name = "ArmchairReveal"
	chair.position = CHAIR_SPOT
	chair.hide()
	add_child(chair)

	var fitted := _fit_model(WINGBACK, chair, Vector3(.96,1.05,.86), Vector3.ZERO)
	fitted.name = "RedUpholsteredArmchair"
	_recolor(fitted)

	actor = ANGELESSA.instantiate() as SeatedAngelessa
	# The crossed knee sits at the cushion edge, shoulder/head lean into the
	# backrest, and the lower foot stays ahead of the chair, not inside it.
	actor.start_with_hands_on_lap = true
	actor.position = Vector3(.08, -.021, .568)
	actor.rotation_degrees.x = -12.0
	chair.add_child(actor)

	_key = _spot("ChairKey", Vector3(-.87,2.76,-.42), Vector3(.15,.75,-1.73), Color("#ffd3a7"), 3.25, 4.2, 22.0, true)
	_key.hide()
	_fill = OmniLight3D.new()
	_fill.name = "ChairCoolFill"
	_fill.position = Vector3(1.10,1.31,-.73)
	_fill.light_color = Color("#829ecc")
	_fill.light_energy = .54
	_fill.omni_range = 3.0
	_fill.hide()
	add_child(_fill)


func environment() -> Environment:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#e1d4c4")
	env.ambient_light_energy = .034
	env.fog_enabled = false
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = .017
	env.volumetric_fog_length = 19.
	env.volumetric_fog_ambient_inject = 0.
	env.volumetric_fog_anisotropy = .23
	env.volumetric_fog_sky_affect = 0.
	env.glow_enabled = true
	env.glow_intensity = .38
	return env


func _void_atmosphere() -> void:
	# The family morning uses the room as a prop factory long before this set is built.
	# Allocate its effects here, where the corresponding nodes acquire a scene parent.
	_air = AudioStreamPlayer.new()
	var stream := VOID_AIR.duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = int(stream.get_length()*stream.mix_rate)
	_air.stream = stream
	_air.pitch_scale = .74
	_air.volume_db = -60.
	add_child(_air)
	_air.play()
	create_tween().tween_property(_air,"volume_db",-23.,2.6)
	# Actual matte floor under the key. Outside its spot the near-black
	# surface disappears; no painted pool can float above player geometry.
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(18., 22.)
	var falloff := GradientTexture2D.new()
	falloff.fill = GradientTexture2D.FILL_RADIAL
	falloff.fill_from = Vector2(.5,.36)
	falloff.fill_to = Vector2(.74,.36)
	falloff.gradient = Gradient.new()
	falloff.gradient.offsets = PackedFloat32Array([0.,.4,1.])
	falloff.gradient.colors = PackedColorArray([Color.WHITE,Color.WHITE,Color.BLACK])
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_texture = falloff
	floor_mat.albedo_color = Color(0.12, 0.105, 0.091)
	floor_mat.roughness = 1.0
	floor_mat.metallic_specular = 0.0
	floor_mesh.material = floor_mat
	_floor_view = MeshInstance3D.new()
	var floor_view := _floor_view
	floor_view.name = "StageBlackMatteFloor"
	floor_view.mesh = floor_mesh
	floor_view.position = Vector3(0, .001, 2.6)
	floor_view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(floor_view)

	# A local depth-respecting volume follows the real overhead cone. Its
	# transparent geometry is unaffected by the camera heading.
	var haze := ShaderMaterial.new()
	haze.shader = LIGHT_SHAFT
	var top := Vector3(-.43, 4.08, .55)
	var bottom := Vector3(0., .12, .01)
	var vertical := (bottom - top).normalized()
	var side := vertical.cross(Vector3.FORWARD).normalized()
	var cone := CylinderMesh.new()
	cone.height = top.distance_to(bottom)
	cone.top_radius = 1.65
	cone.bottom_radius = .23
	cone.radial_segments = 32
	cone.material = haze
	haze.set_shader_parameter("cone_height", cone.height)
	var beam := MeshInstance3D.new()
	beam.name = "ChairLightAir"
	beam.mesh = cone
	beam.transform = Transform3D(Basis(side, vertical, side.cross(vertical)), (top + bottom) * .5)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shafts.append(haze)
	add_child(beam)
	var grain := StandardMaterial3D.new()
	grain.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	grain.emission_enabled = true
	grain.emission = Color("ffddad")
	grain.emission_energy_multiplier = .36
	grain.roughness = 1.
	grain.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	grain.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	grain.distance_fade_min_distance = .46
	grain.distance_fade_max_distance = .96
	grain.vertex_color_use_as_albedo = true
	var speck := SphereMesh.new()
	speck.radius = .0056
	speck.height = .0112
	speck.radial_segments = 4
	speck.rings = 1
	speck.material = grain
	_dust = CPUParticles3D.new()
	_dust.mesh = speck
	_dust.amount = 385
	_dust.lifetime = 6.2
	_dust.preprocess = 6.2
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_dust.emission_box_extents = Vector3(1.14,1.93,1.12)
	_dust.position = Vector3(-.08,2.04,.16)
	_dust.gravity = Vector3(.001,-.008,0)
	_dust.direction = Vector3(-.5,-.6,0)
	_dust.initial_velocity_min = .025
	_dust.initial_velocity_max = .135
	_dust.scale_amount_min = .28
	_dust.scale_amount_max = 1.34
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.,.28,.72,1.])
	fade.colors = PackedColorArray([Color(0,0,0,0),Color(.91,.76,.54,.76),Color(.64,.62,.59,.42),Color(0,0,0,0)])
	_dust.color_ramp = fade
	_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_dust)
	# A second, dimmer depth layer catches the key as the figure arrives.
	var veil := _dust.duplicate() as CPUParticles3D
	veil.name = "SeatMotes"
	veil.position = Vector3(.06,1.44,-1.4)
	veil.emission_box_extents = Vector3(1.36,1.32,.87)
	veil.amount = 148
	veil.scale_amount_max = .86
	veil.visible = false
	add_child(veil)


func reveal() -> void:
	actor.set_arrival(0.)
	_key.light_energy = 0.
	_fill.light_energy = 0.
	chair.show()
	$SeatMotes.show()
	_key.show()
	_fill.show()
	var lights := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	lights.tween_property(_practical,"light_energy",1.35,1.3)
	lights.tween_property(_fill,"light_energy",.37,1.55)
	lights.tween_property(_key,"light_energy",3.25,2.18).set_delay(.42)
	lights.tween_method(actor.set_arrival,0.,1.,2.12).set_delay(.35)
	lights.tween_property(_air,"volume_db",-33.,2.4)
	for shaft in _shafts:
		lights.tween_method(func(v: float): shaft.set_shader_parameter("energy",v),1.,.09,1.24)
	await lights.finished


func ring_bell() -> void:
	# Keep the non-looped tail alive over exactly one scene change.
	var bell := AudioStreamPlayer.new()
	bell.name = "Dream1FinalDropBell"
	bell.stream = BELL
	bell.volume_db = -8.0
	bell.pitch_scale = .86
	get_tree().root.add_child(bell)
	bell.finished.connect(bell.queue_free, CONNECT_ONE_SHOT)
	bell.play()


func drop(camera: Camera3D, player: Node3D, dark_edges_only := false) -> void:
	_walkable.collision_layer = 0
	_dust.emitting = false
	$SeatMotes.emitting = false
	create_tween().tween_property(_air,"volume_db",-65.,5.)
	# The single strike bridges the last stretch and the first breath.
	var chime := create_tween()
	chime.tween_interval(DROP_SECONDS-3.48)
	chime.tween_callback(ring_bell)
	if dark_edges_only:
		$ChairLightAir.hide()
		$CoolRim.hide()
		_practical.light_energy = 1.15
		_practical.light_volumetric_fog_energy = 0.0
	_add_fall_effects(dark_edges_only)
	var from := camera.position
	var angle := camera.rotation
	var lens := camera.fov
	var chair_from := wood_chair.position
	var practical_from := _practical.position
	var player_from := player.global_position
	var sink := create_tween()
	sink.tween_method(_drop_frame.bind(camera, player, from, angle, lens, chair_from, practical_from, player_from, dark_edges_only),
		0.0, 1.0, DROP_SECONDS)
	await sink.finished
	_fall_air.stop()
	if dark_edges_only:
		_fall_canvas.queue_free()


func _add_fall_effects(dark_edges_only: bool) -> void:
	var fx := CanvasLayer.new()
	fx.name = "FinaleFallEffects"
	fx.layer = 0
	add_child(fx)
	_fall_canvas = fx
	var screen := ColorRect.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fall_streaks = ShaderMaterial.new()
	_fall_streaks.shader = DAY4_FALL_STREAKS if dark_edges_only else FALL_STREAKS
	screen.material = _fall_streaks
	fx.add_child(screen)
	_fall_air = AudioStreamPlayer.new()
	_fall_air.name = "FinaleFallAir"
	_fall_air.stream = FALL_AIR
	_fall_air.volume_db = -58.0
	_fall_air.pitch_scale = 1.03
	add_child(_fall_air)
	_fall_air.play()
	if dark_edges_only:
		return
	# A tiny traveling bounce keeps the wood readable as the viewer sees its underside.
	_fall_edge_light = OmniLight3D.new()
	_fall_edge_light.name = "WoodChairFallBounce"
	_fall_edge_light.light_color = Color("#98a6bf")
	_fall_edge_light.light_energy = 0.0
	_fall_edge_light.omni_range = 1.18
	_fall_edge_light.light_specular = 0.04
	add_child(_fall_edge_light)


func _drop_frame(t: float, camera: Camera3D, player: Node3D, from: Vector3, angle: Vector3,
		lens: float, chair_from: Vector3, practical_from: Vector3, player_from: Vector3,
		dark_edges_only: bool) -> void:
	# First the floor gives way. Both bodies accelerate together until the
	# chair catches the air, tips back and tumbles past the player's shoulder.
	# Dissolve the light pool before the camera crosses the floor plane.
	_floor_view.transparency = smoothstep(.01,.115,t)
	_floor_view.visible = t < .115
	var release := smoothstep(.01,.18,t)
	var focus := smoothstep(.0,.22,t)
	var drift := smoothstep(.04,.35,t)
	var tumble := smoothstep(.44,.97,t)
	# Let the chair hang in frame for an instant before accelerating past it.
	var suspension := smoothstep(.25,.50,t)
	var plunge := smoothstep(.54,.94,t)
	var shared_fall := .12*release + 38.*pow(t,2.3)
	var extra_fall := 8.4*pow(maxf(0.,(t-.45)/.55),2.)
	# Ease sideways into a half-orbit while the relative fall is slow.
	var arc := smoothstep(.19,.59,t)*(1.-smoothstep(.64,.99,t))
	var displacement := Vector3(.22*drift+.18*tumble+.87*arc,-shared_fall-extra_fall,1.04*drift+.57*tumble-.34*arc)
	camera.position = from + displacement
	player.global_position = player_from + displacement
	var pivot := Vector3.UP*.41
	wood_chair.rotation = Vector3(-.25*drift-1.45*tumble,.23*drift+.87*tumble,-.19*drift-.72*tumble)
	wood_chair.position = chair_from + Vector3(-.075*drift,-shared_fall,-.11*drift) + pivot - wood_chair.basis*pivot
	# Keep the seated figure as the visual anchor while the floor drops away.
	var gaze := camera.global_position.direction_to(to_global(FOCUS + Vector3.UP*.31*focus))
	var tilt := asin(clampf(gaze.y,-1.,1.))
	var turn := atan2(-gaze.x,-gaze.z)
	camera.rotation = Vector3(lerp_angle(angle.x,tilt,focus),lerp_angle(angle.y,turn,focus),
		angle.z - .048*sin(t*PI) + .067*tumble)
	camera.fov = lens - 5.5*focus + 14.*plunge
	_practical.position = practical_from + Vector3.DOWN * shared_fall * .93

	var gust := (.42*release-.19*suspension+.77*smoothstep(.47,.76,t)) * (1.0 - smoothstep(.86, 1., t))
	_fall_streaks.set_shader_parameter("progress", t)
	_fall_streaks.set_shader_parameter("intensity", clampf(gust * (1.40 if dark_edges_only else .77), 0.0, 1.0))
	_fall_air.pitch_scale = lerpf(.76,1.18,smoothstep(.22,.96,t))
	_fall_air.volume_db = lerpf(-49.0, -15.5, gust)
	if dark_edges_only:
		_practical.light_energy = 1.15 * (1.0 - smoothstep(.27, .76, t))
	else:
		_fall_edge_light.position = wood_chair.position + Vector3(.64-.97*plunge,.11,.43)
		_fall_edge_light.light_energy = (.78+1.13*sin(PI*plunge))*smoothstep(.23,.58,t) * (1.0 - smoothstep(.82, 1.0, t))


## Use the balloon's real glyph events rather than the preview's demo pulses.
func bind_angelessa_dialogue(balloon: Node) -> void:
	var line := balloon.get_node_or_null("%DialogueLabel") as DialogueLabel
	if line == null:
		return
	line.spoke.connect(_on_seated_glyph.bind(line))
	line.finished_typing.connect(_on_seated_line_finished.bind(line))
	line.skipped_typing.connect(reset_angelessa_speech)
	balloon.tree_exiting.connect(reset_angelessa_speech, CONNECT_ONE_SHOT)


func _on_seated_glyph(letter: String, _letter_index: int, _speed: float, line: DialogueLabel) -> void:
	if not is_instance_valid(line.dialogue_line) or line.dialogue_line.character != ANGELESSA_SPEAKER:
		reset_angelessa_speech()
		return
	var lower := letter.to_lower()
	var opening := 0.0
	if not lower.is_empty():
		if "аеёиоуыэюяaeiouy".contains(lower):
			opening = .82
		elif lower != lower.to_upper():
			opening = .30
	actor.set_mouth_open(opening)


func _on_seated_line_finished(label: DialogueLabel) -> void:
	reset_angelessa_speech()
	var line := label.dialogue_line as DialogueLine
	if line == null or line.character != ANGELESSA_SPEAKER or _completed_angelessa_lines.has(line.id):
		return
	_completed_angelessa_lines.append(line.id)
	if _completed_angelessa_lines.size() == 2:
		actor.relax_to_cheek()


func reset_angelessa_speech() -> void:
	if is_instance_valid(actor):
		actor.set_mouth_open(0.0)


func _box(body: StaticBody3D, at: Vector3, size: Vector3) -> void:
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	collider.position = at
	body.add_child(collider)


func _spot(label: String, from: Vector3, toward: Vector3, tint: Color, energy: float, reach: float, angle: float, shadows: bool) -> SpotLight3D:
	var beam := SpotLight3D.new()
	beam.name = label
	beam.position = from
	beam.light_color = tint
	beam.light_energy = energy
	beam.spot_range = reach
	beam.spot_angle = angle
	beam.spot_attenuation = 1.12
	beam.shadow_enabled = shadows
	beam.light_size = .26
	beam.shadow_blur = 1.55
	beam.spot_angle_attenuation = 1.38
	beam.light_volumetric_fog_energy = 1.3 if label == "ChairKey" else .43
	add_child(beam)
	beam.look_at(to_global(toward), Vector3.UP)
	return beam


func _fit_model(source: PackedScene, host: Node3D, dimensions: Vector3, at: Vector3, fwd_yaw := 0.0) -> Node3D:
	var wrapper := Node3D.new()
	var model := source.instantiate() as Node3D
	host.add_child(wrapper)
	wrapper.add_child(model)
	model.rotate_y(fwd_yaw)
	var have_bounds := false
	var bounds := AABB()
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		var local_box: AABB = (wrapper.global_transform.affine_inverse() * mesh.global_transform) * mesh.get_aabb()
		bounds = bounds.merge(local_box) if have_bounds else local_box
		have_bounds = true
	if have_bounds:
		wrapper.scale = dimensions / bounds.size.max(Vector3.ONE * 0.001)
		wrapper.position = at - Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z) * wrapper.scale
	else:
		wrapper.position = at
	return wrapper


func _recolor(model: Node3D) -> void:
	for node in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var old := mesh.get_active_material(i) as StandardMaterial3D
			if old == null:
				continue
			var mat := old.duplicate() as StandardMaterial3D
			var named := (str(mesh.name) + " " + mat.resource_name).to_lower()
			if "wood" in named or "veneer" in named:
				continue
			# Linear tint keeps the imported fabric's variation rather than a red fill.
			mat.albedo_color = Color("#aa4450")
			mat.metallic = 0.0
			mat.roughness = .94
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			mesh.set_surface_override_material(i, mat)
