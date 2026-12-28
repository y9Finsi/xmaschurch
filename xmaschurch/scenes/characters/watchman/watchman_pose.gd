@tool
extends SpriteRig
## Guard's actual hood, lantern arm and rooted staff move independently.
## The event still animates its authored nod, not a generic profile accent.

# Overlap between the authored staff/grip/sleeve unit and the cape.
const RIGHT_CLOAK_PIN := Vector2(1198., 646.)
const ACTING := preload("res://scenes/characters/painted_motion.gd")

var event_material: ShaderMaterial
var _clock := 0.0


func _apply_pose(delta: float) -> void:
	if not _bones.has("torso"):
		return
	if playing:
		_clock += delta * breath_speed
	var breath := ACTING.breath(_clock,4.89,2.63)*breath_depth
	var lag := ACTING.breath(_clock,4.89,2.63,.31)*breath_depth
	var sway := ACTING.weight(_clock,2.76)*sway_amount
	var lantern := sin(_clock*1.17+.46)*.74+sin(_clock*2.29+.59)*.26
	var bow := 0.0
	if event_material:
		var cue: Variant = event_material.get_shader_parameter("nod")
		if cue != null:
			bow = clampf(float(cue), 0.0, 1.0)
	# The staff, fingers and adjacent sleeve are one painted object. Rock
	# about the actual staff tip, then keep the cape pinned to that motion.
	_set_joint("staff",Vector2.ZERO,.0042*sway+.0029*lag)
	var staff := _bones["staff"] as Node2D
	var torso := _bones["torso"] as Node2D
	var seam_at := staff.transform * (RIGHT_CLOAK_PIN-rig_def.get_layer("staff").pivot)
	_set_joint("torso",Vector2.ZERO,.007*sway,Vector2(1.+.016*breath,1.+.014*breath))
	torso.position += seam_at-torso.transform*(RIGHT_CLOAK_PIN-rig_def.get_layer("torso").pivot)
	_set_joint("head",Vector2(1.3*bow,21.0*bow),.020*sway-.012*lag+.049*bow)
	# Lantern, glass and gripping hand share this hinge. Never slide it
	# off the shoulder; the light and material already follow this bone.
	_set_joint("arm_left",Vector2.ZERO,.034*lantern-.020*bow-.012*lag)
	_set_joint("legs",Vector2.ZERO,0.)


func _set_joint(key: String, movement: Vector2, angle: float, extent := Vector2.ONE) -> void:
	var joint := _bones.get(key) as Node2D
	if joint == null:
		return
	joint.position = (_base_pos[key] as Vector2) + movement
	joint.rotation = angle
	joint.scale = extent
