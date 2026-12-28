extends SpriteRig3D
## Close-only presentation. CharacterSprite/tableau remain the gameplay actors.
## Pose clock is owned by ParishDrawing, so switching representation changes
## neither the route nor the story's expression state.
const PART_NORMAL_ROOT := "res://assets/characters/parish_rigs/detail_normals/"
const BASE_PROFILE := preload("res://addons/sprite_rig/live/base_hero.tres")
# Church colors differ from the Snow Road props / grading, even when they
# share a drawing. Child, elder, distorted apparition and wool garments
# have separate finish budgets; none changes their authored light or motion.
const PARISH_PIGMENT := {
	"guest_scarf": Vector4(.54,49.,.69,.34),
	"guest_woman": Vector4(.63,56.,.67,.31),
	"guest_cap": Vector4(.68,57.,.66,.31),
	"guest_jacket": Vector4(.44,61.,.65,.48),
	"guest_braid": Vector4(.72,42.,.85,.41),
	"young_stand": Vector4(.77,47.,.82,.32),
	"guest_man": Vector4(.63,59.,.66,.36),
}

const PART_DEPTHS := {"legs":.23, "torso":.32, "arm_left":.36, "arm_right":.42,
	"scarf":.47, "cane":.28, "head":.32, "hair_far":.72, "hair":.78, "cap":.73,
	"eyes":.59, "glint":.59}

const ACTING := preload("res://scenes/characters/painted_motion.gd")

class CueRig extends SpriteRig:
	# Both painted sleeves meet at these existing transparent-free joins.
	const CLASP_MARKS := {"guest_scarf":Vector2(111.,431.)}
	# These fronts have a continuous coat hem / sleeve cut and no hidden
	# donor. Keep the paper connected, including the pocket and cuffs.
	const JOINED_COATS := ["guest_woman","guest_jacket","young_stand","guest_braid","guest_man"]
	const CANE_FRONT := Vector2(428.,601.5)
	const CANE_FRONT_EDGE := Vector2(453.,601.5)
	var cue_angles := Vector3.ZERO
	var planted_cane := false
	var neutral_child := false
	var rear_view := false
	var whole_cel := false
	var walking := false
	var seated := false
	var motion_gain := 1.0
	var motion_key := ""
	var external_time := 0.0
	var variation := 0.0
	var _last_pose_time := 0.0

	func _apply_pose(_delta: float) -> void:
		if _bones.is_empty():
			return
		var h := _canvas_size.y
		var t := external_time
		var style := ACTING.style(motion_key)
		var pulse := ACTING.breath(t,style.x,variation)*style.y*motion_gain
		var lag := ACTING.breath(t,style.x,variation,.21)*style.y*motion_gain
		var transfer := ACTING.weight(t,variation)*style.z*motion_gain
		var cadence := 5.85 if neutral_child else 4.85
		var gait := sin(t*cadence+variation) if walking else 0.0
		var float_step := (.5-.5*cos(t*cadence*2.0+variation)) if walking else 0.0
		var eye_open := _update_blink(maxf(0.,t-_last_pose_time)) if playing and not neutral_child and not rear_view else 1.0
		_last_pose_time = t
		for id in _bones:
			_set_bone(id,Vector2.ZERO)
		if not playing:
			return
		var reserve := .47 if seated else 1.
		if whole_cel:
			# These cels only have visible pigment at their artificial cuts.
			# Share a planted affine rather than pulling a strip off the cut.
			# Inhale opens upward from the soles only within the native canvas.
			var lift := (pulse+absf(style.y*motion_gain))*.5
			var sway := transfer*.014+gait*.009+clampf(cue_angles.x*.24,-.036,.036)
			var whole := Transform2D(Vector2.RIGHT,Vector2(sway,1.-lift*.009),_base_pos["legs"])
			var planted := _bones.get("legs") as Node2D
			if planted:
				planted.transform = whole
			return
		if motion_key in JOINED_COATS:
			var lift := (pulse + absf(style.y*motion_gain))*.5
			var reserve_y := .52 if seated else 1.0
			var bow := clampf(cue_angles.x*.18,-.022,.022)
			var look := clampf(cue_angles.y*.05,-.010,.010)
			var sway := (transfer*.007 + gait*.004 + bow + look)*reserve
			# Expand back to the native outline on inhale, not outside the
			# actor canvas; the feet or seat stay at the original anchor.
			var height_scale := 1.0-(absf(style.y*motion_gain)-lift)*.011*reserve_y
			var planted := _bones.get("legs") as Node2D
			if planted:
				planted.transform = Transform2D(Vector2.RIGHT,Vector2(sway,height_scale),_base_pos["legs"])
			if motion_key == "young_stand":
				# The visible open sleeve can shift within its overlap;
				# the opposite sleeve remains welded to the pocket.
				var offer := clampf(cue_angles.z*.61,-.14,.14)
				_set_bone("arm_right",Vector2.ZERO,.070*offer-.0016*lag)
			if _bones.has("eyes") and not neutral_child:
				_set_bone("eyes",Vector2.ZERO,0.0,Vector2(1.0,eye_open))
			return
		var bow := clampf(cue_angles.x*.42,-.055,.055)
		var neck := clampf(cue_angles.y*.60,-.14,.14)
		var shell := Vector2(transfer*.0020,-pulse*.0030-float_step*.0035)*h*reserve
		var body_turn := (transfer*.015+gait*.010)*reserve + bow
		# Where the face has no collar underpaint, let the look cue travel
		# via posture rather than separating the face from its clothing.
		var joined_collar := CLASP_MARKS.has(motion_key) or planted_cane
		if joined_collar:
			body_turn += clampf(neck*.20,-.022,.022)*reserve
		var rib := Vector2(1.+pulse*.011,1.+pulse*.013)
		if seated:
			# Crop is a fixed pew edge, not the top of a bobbing root.
			shell = Vector2.ZERO
			body_turn *= .62
		if planted_cane:
			shell *= .50
			body_turn *= .40
		var torso := _bones.get("torso") as Node2D
		if torso:
			_set_bone("torso",shell,body_turn,rib)
		if _bones.has("head"):
			var turn := (transfer*.029 - lag*.011 - gait*.010 + neck) * (.63 if neutral_child else 1.)
			if joined_collar:
				turn = 0.0
			else:
				turn *= .60
			_set_bone("head",Vector2.ZERO,turn)
		var gesture := clampf(cue_angles.z*.61,-.14,.14)
		var swing := (gait*.038-lag*.023)*reserve
		if CLASP_MARKS.has(motion_key):
			var touch: Vector2 = CLASP_MARKS[motion_key]
			var shift := Vector2(transfer*.0004,(-gesture*.008+lag*.0012-gait*.0009))*h*reserve
			_pin_distal("arm_left",touch,shift)
			_pin_distal("arm_right",touch,shift)
		elif not planted_cane:
			_set_bone("arm_left",Vector2.ZERO,-.18*swing-.08*gesture)
			_set_bone("arm_right",Vector2.ZERO,.21*swing+.09*gesture)
		if planted_cane and torso:
			# The shaft touches the sleeve along a horizontal line in the
			# author cel. Keep both ends, not only an unpainted point.
			var held := _bones.get("arm_right") as Node2D
			if held:
				var sleeve_root: Vector2 = _base_pos["arm_right"]
				var sleeve_pivot := rig_def.get_layer("arm_right").pivot
				var torso_pivot := rig_def.get_layer("torso").pivot
				var torso_rest: Vector2 = _base_pos["torso"]
				var undo_torso := torso.transform.affine_inverse()
				var near := undo_torso*(torso_rest+CANE_FRONT-torso_pivot)
				var far := undo_torso*(torso_rest+CANE_FRONT_EDGE-torso_pivot)
				var authored := Transform2D(CANE_FRONT-sleeve_pivot,CANE_FRONT_EDGE-sleeve_pivot,Vector2.ZERO)
				var attached := Transform2D(near-sleeve_root,far-sleeve_root,sleeve_root)
				held.transform = attached*authored.affine_inverse()
			# The opposite hand stays in the coat pocket.
			_set_bone("arm_left",Vector2.ZERO,clampf(-.08*swing-.05*gesture,-.004,.004))
		if _bones.has("scarf"):
			_set_bone("scarf",Vector2.ZERO,(-transfer*.005 + lag*.005)*reserve)
		if _bones.has("eyes") and not neutral_child:
			_set_bone("eyes",Vector2.ZERO,0.,Vector2(1.,eye_open))

	func _pin_distal(key: String, mark: Vector2, shift: Vector2) -> void:
		var joint := _bones.get(key) as Node2D
		if not joint:
			return
		var root: Vector2 = _base_pos[key]
		var delta := mark-rig_def.get_layer(key).pivot
		var moved := delta+shift
		if delta.length_squared() < 1. or moved.length_squared() < 1.:
			return
		var axis := delta.normalized()
		var base := Transform2D(axis,axis.orthogonal(),Vector2.ZERO)
		var pose := Transform2D(moved/delta.length(),moved.normalized().orthogonal(),root)
		joint.transform = pose*base.affine_inverse()

var _registered_masks: Texture2D
var _part_normals: Resource
var _neutral_child := false
var _planted_cane := false
var _rear_variant := false
var _pose_variant := false
var _motion_key := ""

func configure(pose: SpriteRigDef, fields: Resource, masks: Texture2D,
		legacy_style: LivePaintingProfile, texels: float) -> void:
	_registered_masks = masks
	var detail_path := PART_NORMAL_ROOT + pose.id.trim_prefix("parish_") + ".res"
	_part_normals = load(detail_path) if ResourceLoader.exists(detail_path) else null
	_neutral_child = pose.id.begins_with("parish_guest_jacket")
	_rear_variant = pose.id.ends_with("_rear")
	_pose_variant = _rear_variant or pose.id.ends_with("_distorted") or pose.id.begins_with("parish_guest_spirit")
	_planted_cane = pose.get_layer("cane") != null
	_motion_key = pose.id.trim_prefix("parish_").trim_suffix("_flip").trim_suffix("_rear").trim_suffix("_distorted")
	var style := BASE_PROFILE.duplicate(false) as LivePaintingProfile
	var finish: Vector4 = PARISH_PIGMENT.get(_motion_key, Vector4(.43,57.,.60,.48))
	if _motion_key == "guest_spirit":
		# No shine that would make cool spectral ink opaque or corporeal.
		finish = Vector4(.34,62.,.51,.52)
	elif pose.id.ends_with("_distorted"):
		finish = Vector4(.47,58.,.54,.50)
	elif _rear_variant:
		finish.x *= .82
		finish.z *= .90
	style.pigment_detail = finish.x
	style.lock_exponent = finish.y
	style.peak_scale = finish.z
	style.bright_trim = finish.w
	style.layer_fields = fields
	style.layer_depths = PART_DEPTHS
	style.feet = false # The host owns the original contact shadow.
	style.follow = not _neutral_child and not _pose_variant
	style.gaze = .22 if style.follow and pose.get_layer("eyes") else 0.
	style.gaze_layer = "eyes" if style.gaze > 0. else ""
	style.head_pivot = pose.get_layer("head").pivot / Vector2(pose.canvas_size)
	style.left_eye = pose.get_meta("left_eye", Vector2.ZERO)
	style.right_eye = pose.get_meta("right_eye", Vector2.ZERO)
	style.eye_radius = Vector2(.034,.009)
	style.hair_span = Vector2(maxf(.02,style.head_pivot.y-.11),style.head_pivot.y+.018)
	style.center = Vector2(.50,.40)
	style.radius = Vector2(.30,.14)
	style.breathing = .83 if not _neutral_child else .58
	style.gesture = .72 if not _neutral_child else 0.
	style.rim = 1.44
	style.contact = legacy_style.contact
	style.highlights = 1.44
	style.cel = legacy_style.cel
	style.bounce = legacy_style.bounce
	style.line = .88
	style.relief = 1.44
	style.hair = .65 if not _neutral_child else .32
	style.weight = .28
	style.approach = .14
	style.curvature = .40
	style.echo = 0.0
	style.heat = 0.0
	motion_profile = style
	rig_def = pose
	world_height = float(pose.canvas_size.y) / texels
	render_scale = .55
	parallax_depth = .55
	camera_parallax = not _neutral_child and not _pose_variant
	breath_depth = .60 if not _planted_cane else .34
	if _pose_variant:
		breath_depth = .26
	sway_amount = .58 if not _pose_variant else .25
	self_illumination = .22

func _create_rig() -> SpriteRig:
	var body := CueRig.new()
	body.planted_cane = _planted_cane
	body.neutral_child = _neutral_child
	body.rear_view = _rear_variant
	body.whole_cel = _pose_variant
	body.motion_key = _motion_key
	body.motion_gain = .78 if _pose_variant else (.86 if _neutral_child else 1.0)
	return body

func _bind_surface_layers() -> void:
	super._bind_surface_layers()
	if not _layers or not _part_normals:
		return
	var dim := Vector2(rig_def.canvas_size)
	for part in rig_def.layers:
		var proxy := _layers._proxy_by_key.get(part.key) as Sprite2D
		var slope := _part_normals.get_meta(part.key, null) as Texture2D if _part_normals.has_meta(part.key) else null
		if not proxy or not slope:
			continue
		# The fine map's crop is precisely the pigment crop, not the
		# compact SDF bounds. Keep the shared canonical form for joins.
		var material := proxy.material as ShaderMaterial
		material.set_shader_parameter("slope", slope)
		material.set_shader_parameter("slope_rect",part.canvas_uv_rect(dim))

func _surface_masks_texture() -> Texture2D:
	return _registered_masks

func set_presentation(alpha: float, cue: Vector3, layers: int, elapsed := 0.0, phase_seed := 0.0) -> void:
	if not _mesh or not _material or not _rig:
		return
	_mesh.layers = layers
	_material.albedo_color.a = alpha
	if _live_material:
		_live_material.set_shader_parameter("tint", _material.albedo_color)
	var puppet := _rig as CueRig
	puppet.cue_angles = cue
	puppet.external_time = elapsed
	puppet.variation = phase_seed

func set_variant_motion(walking: bool, seated: bool, crop: Vector2, frozen: bool = false) -> void:
	if _rig:
		(_rig as CueRig).walking = walking
		(_rig as CueRig).seated = seated
		_rig.playing = not frozen
	if _live_material:
		_live_material.set_shader_parameter("visible_uv_y",crop)

func fit_card(card_size: Vector2, card_center: Vector3) -> void:
	if _mesh and rig_def:
		_mesh.mesh.size = card_size
		_mesh.position = card_center
		if _live_material:
			_live_material.set_shader_parameter("sheet_size",card_size)
