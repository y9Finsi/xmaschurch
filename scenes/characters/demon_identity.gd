extends RefCounted
## Canonical identity for the Demoness. Full-body staging uses one PackedScene.
## The window and porch share that rig. A curtain glimpse uses a small
## occluded card cut from the same head and clothing layers.
const ID := &"demoness"
const SCENE := "res://scenes/characters/demon_girl_3d.tscn"
const FULL_ART := preload("res://assets/characters/demon_girl/reference.png")
const CURTAIN_SILHOUETTE := FULL_ART
const FULL_NORMAL := preload("res://assets/characters/demon_girl/normals/composite_n.png")
const LIVE := preload("res://scenes/characters/demon_live.tres")
const SILHOUETTE := preload("res://scenes/characters/profiles/silhouette.tres")
const WINDOW := preload("res://scenes/characters/profiles/window.tres")

# Fit the immutable identity profile to the scene's painted registration. A
# near-window plate has no exposed feet and no permission to reveal her eyes.
static func plate_profile(window: bool) -> LivePaintingProfile:
	var local := LIVE.duplicate(false) as LivePaintingProfile
	var fit: LivePaintingProfile = WINDOW if window else SILHOUETTE
	local.resource_name = "Demoness · window" if window else "Demoness · silhouette"
	local.center = fit.center
	local.radius = fit.radius
	local.inertia = fit.inertia
	local.line = fit.line
	local.relief = LivePaintingProfile.SURFACE_GAIN
	local.rim = LivePaintingProfile.SURFACE_GAIN
	local.contact = fit.contact
	local.highlights = LivePaintingProfile.SURFACE_GAIN
	local.cel = fit.cel
	local.bounce = fit.bounce
	local.tempo = fit.tempo
	local.breathing = fit.breathing
	local.layer_fields = null
	local.sheet_normal = FULL_NORMAL
	local.sheet_normal_source_path = FULL_ART.resource_path
	local.gaze_layer = ""
	local.follow = false
	local.feet = false
	return local


static func curtain_card() -> MeshInstance3D:
	# One reveal card, dressed in the canonical rig's original art, progresses
	# through whichever doorway the player actually turns toward.
	const SCALE := 1.74 / 2985.0 # The same metric scale as the full adult rig.
	const SOURCE_MIN := Vector2(286, 0)
	const SOURCE_MAX := Vector2(1045, 1545)
	const SOURCE_GAZE := Vector2(675, 335)
	var card := MeshInstance3D.new()
	card.name = "DemonessCurtainInk"
	card.set_meta(&"character_id", ID)
	var canvas := QuadMesh.new()
	canvas.size = (SOURCE_MAX - SOURCE_MIN) * SCALE
	var center := (SOURCE_MIN + SOURCE_MAX) * .5 - SOURCE_GAZE
	canvas.center_offset = Vector3(center.x, -center.y, 0.0) * SCALE
	card.mesh = canvas
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ink := ShaderMaterial.new()
	ink.shader = preload("res://scenes/dreams/curtain_demoness.gdshader")
	var motion := plate_profile(false)
	motion.center = Vector2(.53,.44)
	motion.radius = Vector2(.34,.32)
	motion.line = .69
	motion.inertia = .51
	motion.relief = LivePaintingProfile.SURFACE_GAIN
	motion.bind_paper(ink)
	ink.set_shader_parameter("ink_torso", preload("res://assets/characters/demon_girl/grin/torso.png"))
	ink.set_shader_parameter("ink_head", preload("res://assets/characters/demon_girl/head.png"))
	ink.set_shader_parameter("ink_eyes", preload("res://assets/characters/demon_girl/eyes.png"))
	ink.set_shader_parameter("ink_brows", preload("res://assets/characters/demon_girl/brows.png"))
	ink.set_shader_parameter("ink_nose", preload("res://assets/characters/demon_girl/nose.png"))
	ink.set_shader_parameter("ink_mouth", preload("res://assets/characters/demon_girl/mouth.png"))
	ink.set_shader_parameter("ink_grin", preload("res://assets/characters/demon_girl/grin/mouth.png"))
	ink.set_shader_parameter("ink_hair", preload("res://assets/characters/demon_girl/hair.png"))
	card.material_override = ink
	return card
