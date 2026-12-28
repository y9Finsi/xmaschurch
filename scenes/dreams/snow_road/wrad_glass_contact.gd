extends Node3D
## A world-space player hand outside the drawn daughter's bottle. The story
## controls timing and dialogue; this node only owns staging, IK and optics.
const Arms := preload("res://scenes/characters/wrad/wrad_arms.tscn")
const ShotFinish := preload("res://scenes/dreams/snow_road/glass_contact_skin.gdshader")
const Coat := preload("res://scenes/dreams/snow_road/glass_coat_sleeve.gd")

const SIDE := &"r"
const HAND_LIGHT_LAYER := 1 << 17
const FACETS := 64
const LIFT_SECONDS := 1.06
const LOWER_SECONDS := .77
const GLASS_CLEARANCE := .009
const STANCE_DISTANCE := .525
const DIGITS_AT_REST := [.52, .60, .70, .76, .80]
const DIGITS_AT_GLASS := [.028, -.038, -.059, -.032, .021]
const DIGIT_CUE := [.30, .35, .42, .49, .56]
# A relaxed palm is a little narrower than the model's splayed rest hand.
const DIGIT_WIDTH := [-.026, -.055, -.007, .048, .074]

enum Beat { HIDDEN, READY, LIFT, HOLD, LOWER }

class Surface:
	var point: Vector3
	var normal: Vector3

	func _init(near: Vector3, outward: Vector3) -> void:
		point = near
		normal = outward

var _wall: MeshInstance3D
var _daughter: Node3D
var _profile: PackedVector2Array
var _rig: Node3D
var _sleeve: MeshInstance3D
var _portrait_light: OmniLight3D
var _stance_head: Node3D
var _actor: CharacterBody3D
var _lens: PhantomCamera3D
var _stored_lens: Camera3DResource
var _stored_fov := 75.
var _shot_fov := 75.
var _base_head := Vector3.ZERO
var _base_look := Vector3.ZERO
var _crouched := Vector3.ZERO
var _reading_eye := Vector3.ZERO
var _stance_forward := Vector3.FORWARD
var _stance_right := Vector3.RIGHT
var _hold_head := Vector3.ZERO
var _hold_pitch := 0.
var _hold_roll := 0.
var _clock := 0.
var _last_aim := Vector3.ZERO
var _last_facing := Vector3.FORWARD
var _last_fingers := Vector3.UP
var _retreat_aim := Vector3.ZERO
var _retreat_facing := Vector3.FORWARD
var _retreat_fingers := Vector3.UP
var _beat := Beat.HIDDEN
var _gap := INF
var _palm_gap := INF
var _reach_error := INF
var _solid: Surface


func configure(wall: MeshInstance3D, daughter: Node3D, profile: PackedVector2Array) -> void:
	_wall = wall
	_daughter = daughter
	_profile = profile
	_rig = Arms.instantiate()
	add_child(_rig)
	_rig.set_draw_layer(HAND_LIGHT_LAYER)
	_rig.set_finish(ShotFinish)
	_rig.gray_world(1.)
	_sleeve = Coat.new()
	_sleeve.layers = HAND_LIGHT_LAYER
	add_child(_sleeve)
	_portrait_light = OmniLight3D.new()
	_portrait_light.name = "ColdGlazeAlongKnuckles"
	_portrait_light.light_color = Color("#d2d2d2")
	_portrait_light.light_cull_mask = HAND_LIGHT_LAYER
	_portrait_light.light_energy = 0.
	_portrait_light.omni_range = .92
	_portrait_light.omni_attenuation = 1.46
	_portrait_light.shadow_enabled = false
	add_child(_portrait_light)
	_portrait_light.hide()
	set_process(false)


func prepare() -> void:
	if _beat == Beat.HIDDEN and _rig and _rig.is_bound():
		_beat = Beat.READY
		_solid = glass_surface(_palm_pin())
		_clock = 0.


func start_lift() -> void:
	if _beat != Beat.READY or not is_instance_valid(_solid) or not is_instance_valid(_actor):
		return
	_beat = Beat.LIFT
	_clock = 0.
	# Pose the hidden mesh first; never expose its imported T-pose for a frame.
	_process(0.)
	_rig.show_side(SIDE, true)
	_sleeve.show()
	_portrait_light.show()
	set_process(true)


func curtain() -> void:
	if _rig:
		_rig.show_side(SIDE, false)
	if _sleeve:
		_sleeve.hide()
	if _portrait_light:
		_portrait_light.hide()
	if is_instance_valid(_stance_head):
		_stance_head.position = _base_head
		_stance_head.rotation.z = _base_look.z
		if _beat != Beat.LOWER:
			_stance_head.rotation.x = _base_look.x
	_stance_head = null
	if is_instance_valid(_lens):
		_lens.fov = _stored_fov
		if is_instance_valid(_stored_lens):
			_lens.camera_3d_resource = _stored_lens
	_lens = null
	_stored_lens = null
	_actor = null
	_solid = null
	_beat = Beat.HIDDEN
	_clock = 0.
	_gap = INF
	_palm_gap = INF
	_reach_error = INF
	set_process(false)


func lower() -> void:
	if _beat == Beat.HIDDEN or _beat == Beat.LOWER:
		return
	if _beat == Beat.READY:
		curtain()
		return
	if is_instance_valid(_stance_head):
		_hold_head = _stance_head.position
		_hold_pitch = _stance_head.rotation.x
		_hold_roll = _stance_head.rotation.z
	_retreat_aim = _last_aim
	_retreat_facing = _last_facing
	_retreat_fingers = _last_fingers
	_beat = Beat.LOWER
	_clock = 0.


func move_to_contact(player: CharacterBody3D, head: Node3D, eye_line: Vector3) -> void:
	if _beat != Beat.READY or not is_instance_valid(player) or not is_instance_valid(head):
		return
	_solid = glass_surface(_palm_pin())
	var point := _solid.point
	var outward := Vector3(_solid.normal.x, 0., _solid.normal.z).normalized()
	var start := player.global_position
	_stance_forward = -player.global_basis.z.slide(Vector3.UP).normalized()
	_stance_right = _stance_forward.cross(Vector3.UP).normalized()
	var tangent := Vector3.UP.cross(outward)
	# Keep the player's yaw even on oblique arrivals. Plant the feet so the
	# hand appears on their right naturally, rather than turning the world.
	# Foot placement is a collision-tested step, not a camera teleport.
	var aligned := point - _stance_forward * STANCE_DISTANCE - _stance_right * .104
	var analytic := point + outward * STANCE_DISTANCE - tangent * .104
	var floor_mark := analytic.lerp(aligned, .78)
	floor_mark -= tangent * maxf(0.,_stance_forward.dot(tangent)) * .13
	var clearance := (floor_mark - point).dot(outward)
	if clearance < .39:
		floor_mark += outward * (.39 - clearance)
	floor_mark.y = start.y
	_actor = player
	_stance_head = head
	_base_head = head.position
	_base_look = head.rotation
	_lens = head.get_node_or_null("PlayerPhantomCamera") as PhantomCamera3D
	if _lens:
		_stored_fov = _lens.fov
		_shot_fov = lerpf(_stored_fov,81.,.72)
		_stored_lens = _lens.camera_3d_resource
		_lens.camera_3d_resource = _stored_lens.duplicate()
	_reading_eye = eye_line
	_crouched = Vector3(_base_head.x-.026, clampf(eye_line.y - start.y + .181, 1.23, 1.43), _base_head.z-.012)
	var distance := start.distance_to(floor_mark)
	var staging := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	staging.tween_method(func(t: float):
		var advance := smoothstep(0., .93, t)
		var step := start.lerp(floor_mark, advance) - player.global_position
		step.y = 0.
		if step.length_squared() > .0000002:
			player.move_and_collide(step)
		var kneel := smoothstep(.18, 1., t)
		head.position = _base_head.lerp(_crouched, kneel)
		head.position.y += sin(advance * PI) * minf(.021, distance * .024)
		head.rotation.x = lerpf(_base_look.x, _pitch_to(eye_line+Vector3.UP*.041, head.global_position), smoothstep(.09,.97,t))
		head.rotation.z = _base_look.z - deg_to_rad(1.05) * kneel
		if is_instance_valid(_lens):
			_lens.fov = lerpf(_stored_fov,_shot_fov,smoothstep(.20,.96,t))
	, 0., 1., clampf(.49 + .32 * distance, .53, 1.12))
	await staging.finished
	if not is_instance_valid(_actor):
		return
	# Store a torso frame, not a point attached to the lens. Tilting or
	# settling the head no longer drags the forearm out from under it.
	_last_aim = _coat_rest()
	_last_facing = -outward


func glass_surface(world_pin: Vector3) -> Surface:
	# shell_mesh() is a 64-sided lathe along TiltedBottle's LOCAL y axis,
	# not an upright cylinder and not the coarse capsule-blocker for feet.
	var local := _wall.to_local(world_pin)
	var angle := fposmod(atan2(local.x, local.z), TAU)
	var arc := TAU / float(FACETS)
	var mid := (floorf(angle / arc) + .5) * arc
	var axis := Vector3(sin(angle), 0., cos(angle))
	var facet_normal := Vector3(sin(mid), 0., cos(mid))
	var radius := _profile[-1].x
	var slope := 0.
	for i in range(1, _profile.size()):
		var high := _profile[i]
		if local.y <= high.y:
			var low := _profile[i - 1]
			radius = lerpf(low.x, high.x, clampf(inverse_lerp(low.y, high.y, local.y), 0., 1.))
			slope = (high.x - low.x) / maxf(.001, high.y - low.y)
			break
	var plane_radius := radius * cos(arc * .5) / maxf(.96, axis.dot(facet_normal))
	var on_glass := axis * plane_radius + Vector3.UP * local.y
	var local_normal := (facet_normal - Vector3.UP * slope * cos(arc * .5)).normalized()
	var wall_normal := (_wall.global_basis.inverse().transposed() * local_normal).normalized()
	return Surface.new(_wall.to_global(on_glass), wall_normal)


func _through_glass(eye: Vector3, interior: Vector3) -> Surface:
	# Project from the player, not sideways from the bottle axis: in a
	# close shot the painted hand and glass have visible parallax.
	var low := eye
	var high := interior + eye.direction_to(interior) * .25
	var end := glass_surface(high)
	var entry := glass_surface(low)
	if (high - end.point).dot(end.normal) > .0 or (low - entry.point).dot(entry.normal) < .0:
		return glass_surface(interior)
	for i in 12:
		var middle := low.lerp(high, .5)
		var particular := glass_surface(middle)
		if (middle - particular.point).dot(particular.normal) > .0:
			low = middle
		else:
			high = middle
	var touch := glass_surface(low.lerp(high, .5))
	# Keep the two silhouettes distinguishable just at the overlap: the
	# physical palms still overlap, but the girl's thumb is not erased.
	var visible_seam := Vector3.UP.cross(touch.normal).normalized() * .04
	return glass_surface(touch.point + visible_seam - Vector3.UP * .009)


func contact_metrics() -> Dictionary:
	return {
		"beat": _beat, "t": _clock, "gap_m": _gap, "palm_gap_m": _palm_gap, "wrist_error_m": _reach_error,
		"palm": _rig.palm_world(SIDE) if _rig and _rig.is_bound() else Vector3.ZERO,
		"surface": _solid.point if _solid else Vector3.ZERO,
		"normal": _solid.normal if _solid else Vector3.ZERO,
		"elapsed": _clock, "lower_s": LOWER_SECONDS
	}


func daughter_pad_on_glass() -> Vector3:
	var contact := glass_surface(_palm_pin())
	return contact.point + contact.normal * .003


func _palm_pin() -> Vector3:
	var fallback := Vector2(.783, .258)
	var source: Vector3 = _daughter.authored_pin(&"palm", fallback, &"arm")
	# The marked cue on this authored cutout is between fingers (291,220 in
	# 323x1036). Follow its live arm transform, then move into the actual pad
	# (254,268). Do not change the drawing, the rig, or anybody else's pins.
	if str(_daughter.get("_key")) != "girl_glass_reach":
		return source
	var current: Resource = _daughter.get("current")
	var authored_uv: Vector2 = current.get_meta(&"palm_uv", fallback)
	var pad: Vector3 = _daughter.animated_pin_world(fallback, &"arm")
	var cue: Vector3 = _daughter.animated_pin_world(authored_uv, &"arm")
	return source + pad - cue


func _pitch_to(point: Vector3, eye: Vector3) -> float:
	var d := point-eye
	var depth := maxf(.15, _stance_forward.dot(d))
	return clampf(atan2(d.y, depth), deg_to_rad(-42.), deg_to_rad(17.))


func _coat_rest() -> Vector3:
	# The arm lives on the player's ribcage; this first pose is down by the
	# coat, BEHIND the visible frame. It never spawns in camera coordinates.
	return _actor.global_position + _stance_right*.245 + Vector3.UP*(_crouched.y-.478) + _stance_forward*.106


func _arc(a: Vector3, b: Vector3, c: Vector3, d: Vector3, t: float) -> Vector3:
	var p := a.lerp(b,t).lerp(b.lerp(c,t),t)
	var q := b.lerp(c,t).lerp(c.lerp(d,t),t)
	return p.lerp(q,t)


func _articulation(opening: float, release: float) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for i in DIGIT_CUE.size():
		# Fingers don't spread like a fan in the same frame. The index leads;
		# ring and little finger finish when the palm has found the glass.
		var unfold := smoothstep(float(DIGIT_CUE[i]), float(DIGIT_CUE[i])+.41, opening)
		var peel := smoothstep(.035+.022*float(i), .45+.034*float(i), release)
		var flex := lerpf(float(DIGITS_AT_REST[i]),float(DIGITS_AT_GLASS[i]),unfold)
		flex = lerpf(flex,float(DIGITS_AT_REST[i])*.87,peel)
		result.append(Vector2(flex,float(DIGIT_WIDTH[i])*unfold*(1.-.83*peel)))
	return result


func _staged_head(opening: float, release: float) -> void:
	if not is_instance_valid(_stance_head):
		return
	var head := _stance_head
	if _beat == Beat.LOWER:
		# The wrist peels first. The body only straightens after it has given
		# the daughter one last look; no horizontal camera steering.
		var stand := smoothstep(.22, 1., release)
		head.position = _hold_head.lerp(_base_head, stand)
		var look_back := _pitch_to(_reading_eye + Vector3.UP*.103, head.global_position)
		head.rotation.x = lerpf(_hold_pitch, look_back, smoothstep(.06,.90,release))
		head.rotation.z = lerpf(_hold_roll, _base_look.z, stand)
		if is_instance_valid(_lens):
			_lens.fov = lerpf(_shot_fov,_stored_fov,stand)
		return
	var follow := smoothstep(.08,.71,opening)
	var meet := smoothstep(.30,.93,opening)
	var read_again := smoothstep(.13,.92,_clock) if _beat == Beat.HOLD else 0.
	var trace := _reading_eye.lerp(_solid.point + Vector3.UP*.058, .55*follow*(1.-.66*read_again)) + Vector3.UP*(.041+.010*read_again)
	var stillness := sin(_clock*2.65)*.0026 * read_again if _beat == Beat.HOLD else 0.
	head.position = _crouched + Vector3(-.011*meet, -.032*meet+stillness, -.057*meet+.019*read_again)
	head.rotation.x = _pitch_to(trace,head.global_position)
	head.rotation.z = _base_look.z - deg_to_rad(1.05 + 1.21*follow - .82*read_again)


func _plant_hand(shoulder: Vector3, elbow: Vector3, wrist: Transform3D, digits: Array[Vector2]) -> void:
	_reach_error = _rig.pose_world(SIDE, shoulder, elbow, wrist)
	_rig.pose_contact_digits(SIDE, digits)


func _process(dt: float) -> void:
	var eye := get_viewport().get_camera_3d()
	if not eye or not _solid or not is_instance_valid(_daughter) or not is_instance_valid(_actor):
		return
	_clock += dt
	if _beat == Beat.LIFT and _clock >= LIFT_SECONDS:
		_beat = Beat.HOLD
		_clock = 0.
	if _beat == Beat.LOWER and _clock >= LOWER_SECONDS:
		_staged_head(1., 1.)
		curtain()
		return

	var next := _through_glass(eye.global_position, _palm_pin())
	var smoothing := 1. - exp(-dt * (9. if _beat == Beat.HOLD else 17.))
	# A blend between two facets lies inside the bottle. Smooth the target
	# position, then project back to the real supporting facet every frame.
	_solid = glass_surface(_solid.point.lerp(next.point, smoothing))
	var pad := _solid.point
	var outward := _solid.normal
	var right := _stance_right
	var from := _coat_rest()
	var opening := clampf(_clock/LIFT_SECONDS,0.,1.) if _beat == Beat.LIFT else 1.
	var give := clampf(_clock/LOWER_SECONDS,0.,1.) if _beat == Beat.LOWER else 0.
	_staged_head(opening,give)
	var motion := smoothstep(.065,.96,opening)
	var shift := smoothstep(.29,.90,opening)
	var near_glass := pad + outward*.017
	var rest_normal := (-outward + Vector3.DOWN*.87 - right*.21).normalized()
	var fingers := Vector3.UP.lerp((Vector3.UP+right*.19).normalized(),shift)
	# Across the tiny tilt of the pane, a slight yielding wrist brings the
	# heel of the palm forward without driving fingertips through glass.
	var laid_flat := (-outward+Vector3.UP*.213).normalized()
	var facing := rest_normal.slerp(laid_flat,shift)
	var aim := _arc(from,from+Vector3.UP*.161+right*.056,near_glass+outward*.135-Vector3.UP*.011,near_glass,motion)
	if _beat == Beat.LOWER:
		var travel := smoothstep(0.,1.,give)
		var knuckles := (_retreat_fingers+right*.19).normalized()
		fingers = knuckles.lerp(Vector3.UP, smoothstep(.13,.78,give)).normalized()
		facing = _retreat_facing.slerp((rest_normal+right*.32).normalized(),smoothstep(.07,.68,give))
		aim = _arc(_retreat_aim,_retreat_aim+outward*.134+Vector3.UP*.018,from+Vector3.UP*.122+right*.066,from,travel)

	# Clavicle and elbow are rooted lower and wider than the camera. Slight
	# weight transfer at impact is in the upper arm, not a floating wrist.
	var shoulder := _actor.global_position + Vector3.UP*(_crouched.y-.289) + right*.219 + _stance_forward*(.088+.022*shift*(1.-give))
	var elbow := shoulder + right*(.145-.045*shift) + Vector3.DOWN*(.278-.028*shift) + _stance_forward*.082
	var desired: Transform3D = _rig.wrist_for_pad(SIDE, aim, facing, fingers)
	var digits := _articulation(opening,give)
	_plant_hand(shoulder,elbow,desired,digits)
	if opening > .72 and give < .32:
		_gap = _rig.minimum_pad_clearance(SIDE, pad, outward, false, true)
		var required := lerpf(.022, GLASS_CLEARANCE, smoothstep(.72, .985, opening)) + smoothstep(.025, .32, give)*.018
		# Correct out of the pane only. Pulling in the other direction causes
		# the skin edge to flash through it as the camera follows the hand.
		for pass_index in 2:
			var correction := clampf(required - _gap, 0., .085)
			if correction <= .0005:
				break
			desired.origin += outward * correction
			aim += outward * correction
			_plant_hand(shoulder, elbow, desired, digits)
			_gap = _rig.minimum_pad_clearance(SIDE, pad, outward, false, true)
		_palm_gap = _rig.minimum_pad_clearance(SIDE, pad, outward, true)
	else:
		_gap = INF
		_palm_gap = INF
	_last_aim = aim
	_last_facing = facing
	_last_fingers = fingers
	_sleeve.drape(_rig.bone_world(&"wrist.r"), _rig.bone_world(&"forearm.r").origin,
		_rig.bone_world(&"bicep.r").origin, shift*(1.-give))

	# Side light is owned by the pane rather than shining out of the lens.
	# It never bleaches the family, the liquid, or a later actress pose.
	_portrait_light.global_position = pad + outward*.23 - right*.35 + Vector3.UP*.185
	_portrait_light.light_energy = lerpf(.11,.53,smoothstep(.21,.95,opening)) * (1.-.78*give)
