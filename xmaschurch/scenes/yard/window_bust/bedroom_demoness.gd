extends Node3D
## The same canonical rig plays the distant and close appearances. While its
## boots move between marks, this root stays at the center of the actual pane.

const Identity := preload("res://scenes/characters/demon_identity.gd")
const Demon := preload("res://scenes/characters/demon_girl_3d.gd")
const FROST := preload("res://scenes/yard/window_bust/condensation.gdshader")
const ACTOR_HEIGHT := 1.78
const NIGHT_ACTOR_LAYER := 1 << 11
const NEAR_BOOTS := Vector3(-.085, -1.675, -.225)
const BREATH_FACE := -.0145 # Outside of the existing 25 mm window pane.
const CLOSE_LENGTH := 1.32
const EXHALE_START := .16
const EXHALE_FULL := .53

var actor: Demon
var _mist: MeshInstance3D
var _condensation: ShaderMaterial
var _window_key: OmniLight3D
var _age := 0.0
var _deposit := 0.0
var _spread := 0.0
var _breath_positioned := false
var _ending := false


func _ready() -> void:
	set_meta(&"character_id", Identity.ID)
	actor = load(Identity.SCENE).instantiate() as Demon
	actor.name = "CanonicalDemoness"
	actor.world_height = ACTOR_HEIGHT
	actor.prepare_window_staging(NIGHT_ACTOR_LAYER)
	add_child(actor)
	_mist = MeshInstance3D.new()
	_mist.name = "BreathOnNorthGlass"
	var patch := QuadMesh.new()
	patch.size = Vector2(.68,.48)
	_mist.mesh = patch
	_mist.hide()
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_condensation = ShaderMaterial.new()
	_condensation.shader = FROST
	_condensation.render_priority = 4
	_mist.material_override = _condensation
	add_child(_mist)
	_window_key = OmniLight3D.new()
	_window_key.name = "ColdWindowCatch"
	_window_key.light_color = Color(.72,.80,.98)
	_window_key.light_cull_mask = NIGHT_ACTOR_LAYER
	_window_key.light_volumetric_fog_energy = 0.0
	_window_key.light_specular = .06
	_window_key.light_energy = .42
	_window_key.omni_range = .92
	_window_key.position = Vector3(-.34,.075,.09)
	_window_key.hide()
	add_child(_window_key)


func show_porch(boots: Vector3) -> void:
	if actor.emotion != Demon.Emotion.ANGRY:
		actor.emotion = Demon.Emotion.ANGRY
	actor.global_position = boots
	actor.rotation = Vector3(0.,-.16,0.)
	actor.set_window_ink(false)
	actor.show()
	_window_key.hide()


func conceal() -> void:
	actor.hide()
	_window_key.hide()


func prepare_reveal() -> void:
	conceal()
	actor.prepare_window_scare_pose()


func reveal() -> void:
	# Set the pose and transform before visibility so the sound/first image
	# arrive together, not after a full-body rise or a slow crossfade.
	if actor.emotion != Demon.Emotion.GRIN:
		actor.prepare_window_scare_pose()
	actor.set_window_ink(true)
	play_at(0.0)
	actor.show()
	_window_key.show()


func eye_point() -> Vector3:
	return actor.window_feature_world(&"eyes")


func play_at(beat_seconds: float) -> void:
	_age = beat_seconds
	var snap := 1.0 - smoothstep(0.0,.085,_age)
	var slip := smoothstep(1.05,CLOSE_LENGTH,_age)
	actor.position = NEAR_BOOTS + Vector3(-.043*snap - .24*slip,-.020*snap - .035*slip,-.09*snap - .40*slip)
	actor.rotation = Vector3(-.05 + .030*snap, -.05 + .065*snap - .18*slip, -.022*smoothstep(.15,.80,_age))
	if _age >= EXHALE_START and not _breath_positioned:
		var mouth := to_local(actor.window_feature_world(&"mouth"))
		# Project to the outside glass face once. As the figure withdraws the
		# deposit stays on the pane instead of following her animation.
		_mist.position = Vector3(clampf(mouth.x,-.52,.52),clampf(mouth.y-.048,-.48,.46),BREATH_FACE)
		_breath_positioned = true
	var exhale := smoothstep(EXHALE_START,EXHALE_FULL,_age)
	_deposit = .38 * exhale * (1.0 - .18*smoothstep(.75,1.42,_age))
	_spread = smoothstep(EXHALE_START,.91,_age)
	_mist.visible = _deposit > .003
	_condensation.set_shader_parameter("bloom", _spread)
	_condensation.set_shader_parameter("density", _deposit)


func leave_breath() -> void:
	if _ending:
		return
	_ending = true
	conceal()
	if _deposit <= .003:
		queue_free()
		return
	var drying := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	drying.tween_property(_condensation, "shader_parameter/density", 0., 2.45)
	drying.tween_property(_condensation, "shader_parameter/bloom", 1., 1.55)
	drying.chain().tween_callback(queue_free)
