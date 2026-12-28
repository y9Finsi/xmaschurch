@tool
extends SpriteRig
## Contact-locked seated joints. Shoulder breaths, a held cheek and a planted
## knee are independent; only the loose ankle is free to swing.
signal cheek_action_finished
const Presence := preload("res://scenes/characters/angel/presence.gd")
const CHEEK_ACTION_SECONDS := .96
const LIPS := preload("res://scenes/characters/angelessa/seated_lips.gdshader")

var speech_open := 0.0
var anticipation := 0.0
var cheek_action_progress := 1.0
var gesture_gain := 1.0
var transition_gain := 1.0
var _presence := Presence.new()

func _build_bones() -> void:
	super._build_bones()
	Presence.registration(self)


func reuse_pose(pose: SpriteRigDef) -> void:
	super.reuse_pose(pose)
	Presence.registration(self)


func start_cheek_action() -> void:
	cheek_action_progress = 0.0
	_apply_pose(0.0)


func _apply_pose(delta: float) -> void:
	if rig_def == null or not _bones.has("head"):
		return
	var opening := rig_def.id == "angelessa_opening_seated"
	var previous := cheek_action_progress
	if playing and delta > 0.0:
		_time += delta * breath_speed
		cheek_action_progress = minf(1.0, cheek_action_progress + delta / CHEEK_ACTION_SECONDS)
		_presence.advance(delta,speech_open)
	var phase := _time * .31 + .16
	var breath := Presence.breath(phase)
	var back_breath := Presence.breath(phase - .083)
	var wing_breath := Presence.breath(phase - .15)
	var lag := back_breath-wing_breath
	var settle := sin(cheek_action_progress * PI) ** 2
	var release := exp(-cheek_action_progress * 5.2) * cos(cheek_action_progress * 13.0) * transition_gain
	var pulse := (_presence.cue() + .33 * _presence.energy) * gesture_gain
	var anticip := anticipation if opening else 0.0
	var sway := sin(_time * 1.53 + .54)
	var gaze := sin(_time * 1.69 - .47)
	var breath_gain := (breath - .37) * breath_depth
	var stance := .73 + .27 * sway_amount
	# The waist pivot is above the chair contact. The anchored lap and pelvis
	# don't move to follow the chest, and the head anticipates its next pose.
	_joint("torso", Vector2((sway*2.2 + (anticip+.65*release)*2.6 + (breath-back_breath)*1.5)*stance,
		-breath_gain*6.8-anticip*2.1-release),
		.48*sway-breath_gain*.51-anticip*.62-release*.45)
	var torso := _bones["torso"] as Node2D
	torso.scale = Vector2.ONE + Vector2(.013,.033 if opening else .018)*(breath_gain+.14*pulse)
	if opening:
		# The connected painted shirt and sleeves meet at the two folded
		# hands. Hinge the local respiratory stretch around the stationary
		# resting contact rather than translating the shoulder cut away
		# from those hands. The longer vertical expansion keeps the
		# shoulder excursion without moving the lap or chair.
		var at := Vector2(315,432)
		var lap := _bones["lap"] as Node2D
		Presence.pin(torso,at-rig_def.get_layer("torso").pivot,
			lap.to_global(at-rig_def.get_layer("lap").pivot))
	_joint("head", Vector2(gaze * (4.5 if opening else 3.35) + anticip * 2.3 + release * 1.7,
		back_breath*1.24+pulse*2.7+settle*3.0-1.25*release),
		gaze*(1.85 if opening else 1.40)-anticip*2.1-release*1.7
		+ settle*2.5+pulse*(2.5 if opening else 1.85)+lag*1.55)
	var head := _bones["head"] as Node2D
	head.scale = Vector2.ONE / torso.scale if head.get_parent() == torso else Vector2.ONE
	_joint("arm_left", Vector2.ZERO, (sway*1.52 + pulse*.54 + anticip*.87 + settle*.72) * stance)
	_joint("arm_right", Vector2.ZERO, (-sway*1.38 - pulse*.29 + anticip*.33 - settle*.32) * stance)
	# Drive the arms from their concrete contacts. The arms rotate around
	# those contacts while the shoulder moves, they don't float off the lap.
	if opening:
		# Both hands are one interlocking painted contact. Give the sleeve
		# pair a single rigid change about that contact, rather than pulling
		# the two overlapping fingers apart during a breath.
		# Both sleeve cels inherit the pinned torso affine exactly, so the
		# visible drawing shares a continuous boundary all the way from
		# shoulders to the stationary overlapping fingers.
		for key in ["arm_left","arm_right"]:
			_joint(key,Vector2.ZERO,0.)
			(_bones[key] as Node2D).scale = Vector2.ONE
	else:
		_pin("arm_left","head",Vector2(271,223),8.0)
		_pin("arm_right","lap",Vector2(376,437),7.0)
	# The upper hair edge is the same painted hairline as the head.
	# Inherit its motion at that join; reduce independent swing of the
	# long hair cut so no thin duplicate outline prints at the shoulders.
	_join_head_hair(head, (1.22*sin(_time*1.82-.62)+settle*1.10-release*.42+lag*1.62)*stance)
	var wingbeat := sin(_time * 1.30 - .30)
	_joint("wing_l", Vector2.ZERO, (2.8 * (wing_breath-.42) + 1.55 * wingbeat - pulse*.56 - anticip*1.15) * stance)
	_joint("wing_r", Vector2.ZERO, (-2.35 * (back_breath-.43) - 1.43 * sin(_time * 1.30 - .58) + pulse*.62 + settle*.65) * stance)
	var boot := maxf(0.0,sin(_time*1.02-.57)) ** 1.45
	_joint("foot", Vector2.ZERO, (6.2 if opening else 5.0) * sin(_time*3.65) * boot)
	if not opening:
		_joint("neckline", Vector2(gaze * .44, 0.0), gaze*.26)

	var sprite := (_bones["head"] as Node2D).get_node("Sprite") as Sprite2D
	var layer := rig_def.get_layer("head")
	Presence.deform_lips(sprite,LIPS,layer.canvas_uv_rect(Vector2(rig_def.canvas_size)),
		Vector2(320,173) if opening else Vector2(314,217),_presence.opening)
	if rig_def.get_layer("hair_far").parent == "head":
		_pin_direct_drawings(opening, head)

	if previous < 1.0 and cheek_action_progress == 1.0:
		cheek_action_finished.emit()


func _join_head_hair(head: Node2D, lag: float) -> void:
	# In the lap pose the curled contact tip is carried by the folded
	# forearm; the free long hair keeps the original head-root animation.
	var root_key := "hair_far" if rig_def.id == "angelessa_opening_seated" else "hair_back"
	var hair := _bones[root_key] as Node2D
	var anchor := rig_def.get_layer(root_key).pivot
	var head_anchor := anchor-rig_def.get_layer("head").pivot
	var aligned := head.to_global(head_anchor)
	# Rotation about the common illustrated root permits a natural small
	# tip lag without separating the front and back hair along that root.
	hair.rotation = head.rotation*.76 + deg_to_rad(lag*.24)
	hair.scale = head.scale
	Presence.pin(hair,Vector2.ZERO,aligned)



func _pin_direct_drawings(opening: bool, head: Node2D) -> void:
	# Two complete cells share their crown. Retain the head's full acting
	# while keeping the overlapping ink at one exact registration.
	var hair := _bones["hair_far"] as Node2D
	hair.position = _base_pos["hair_far"]
	hair.rotation = 0.0
	hair.scale = Vector2.ONE
	if opening:
		return
	# The author painted the folded sleeves into her whole body cel.
	# Keep that overlap rigid, then pivot the head about the actual palm
	# contact. The loose boot and both full wings remain independent.
	var torso := _bones["torso"] as Node2D
	var lap := _bones["lap"] as Node2D
	var anchor := Vector2(376, 437)
	var shift := torso.position - (_base_pos["torso"] as Vector2)
	torso.scale.y -= shift.y / (anchor.y - 260.0)
	Presence.pin(torso, anchor-rig_def.get_layer("torso").pivot, lap.to_global(anchor-rig_def.get_layer("lap").pivot))
	head.scale = Vector2.ONE / torso.scale
	for k in ["arm_left", "arm_right", "neckline"]:
		var joint := _bones[k] as Node2D
		joint.position = _base_pos[k]
		joint.rotation = 0.0
		joint.scale = Vector2.ONE
	var hand := _bones["arm_left"] as Node2D
	var contact := Vector2(271, 223)
	Presence.pin(head, contact-rig_def.get_layer("head").pivot, hand.to_global(contact-rig_def.get_layer("arm_left").pivot))


func _pin(name: String, carrier: String, at: Vector2, limit: float) -> void:
	var joint := _bones[name] as Node2D
	var to_bone := _bones[carrier] as Node2D
	var before := joint.position
	Presence.pin(joint,at-rig_def.get_layer(name).pivot,
		to_bone.to_global(at-rig_def.get_layer(carrier).pivot))
	joint.position = before + (joint.position - before).limit_length(limit)


func _joint(key: String, delta_pos: Vector2, degrees: float) -> void:
	var joint := _bones.get(key) as Node2D
	if joint == null:
		return
	joint.position = (_base_pos[key] as Vector2) + delta_pos
	joint.rotation = deg_to_rad(degrees)
