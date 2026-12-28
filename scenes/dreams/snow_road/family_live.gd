extends SpriteRig3D
## A close-up detail view of an existing painted character, not a second actor.
## The source TableauActor still owns the world origin, costume/pose selection,
## route, contact points and render layers. Distant shots keep the one-card rig.

const SNOW_FINISH := preload("res://scenes/dreams/snow_road/family_live_snow.gdshader")

var snow_texture: Texture2D
var mask_texture: Texture2D
const MOTION := preload("res://scenes/characters/painted_motion.gd")
var story_angles := Vector3.ZERO
var exact_pose := false
var child_pose := false
var contact_pose := false
var pose_key := ""
var stage_clock := 0.0
var seed := 0.0

class RegisteredLayers extends SpriteRig:
	var story_angles := Vector3.ZERO
	var exact_pose := false
	var neutral_eyes := false
	var constrained := false
	var stage_clock := 0.0
	var footfall := 0.0
	var seed := 0.0
	var pose_key := ""
	var style := Vector3(4.28,.92,.92)

	func _apply_pose(_delta: float) -> void:
		if _bones.is_empty():
			return
		# One neutral registered hierarchy. Reset even on a held exhibition cel;
		# runtime staging never uses an inspection hold to lock a seat or a prop.
		for id in _bones:
			_set_bone(id,Vector2.ZERO)
		if exact_pose:
			return
		var h := _canvas_size.y
		var b := MOTION.breath(stage_clock,style.x,seed)*style.y
		var delayed := MOTION.breath(stage_clock,style.x,seed,.24)*style.y
		var balance := MOTION.weight(stage_clock,seed)*style.z
		var carry := pose_key in ["holiday_hold","father_carry"]
		var seated := pose_key in ["young_tea","liza_seat","hero_seat","hero_listen","father_seat","swing_boy"]
		var lock_shell := carry or pose_key in ["father_push","swing_boy","girl_glass_reach","young_stand"]
		var lying := pose_key == "hero_lying"
		var limit := .56 if constrained else 1.0
		# Compression and recoil happen about the pelvis; legs/seat never drift.
		var chest := Vector2(balance*.003+footfall*.003,-b*.006-absf(footfall)*.0082)*h*limit
		if seated:
			chest = Vector2.ZERO # hips remain on the physical board
		if lock_shell or lying:
			chest = Vector2.ZERO
		var rib := Vector2(1.+b*.009*limit,1.+b*.013*limit)
		if lying:
			rib = Vector2(1.+b*.007,1.+b*.012) # low breath travels across the lying chest
		elif lock_shell:
			rib = Vector2.ONE
		if _bones.has("torso"):
			_set_bone("torso",chest,story_angles.x,rib)
		if _bones.has("head"):
			var neck := Vector2(balance*.0022,-delayed*.0038)*h
			if lying:
				neck = Vector2.ZERO
			if carry:
				neck *= .53
			_set_bone("head",neck,story_angles.y)
		if _bones.has("arm_right"):
			_set_bone("arm_right",Vector2.ZERO,story_angles.z)
		if _bones.has("arm_left"):
			var linked := carry or pose_key in ["swing_boy","liza_camera","liza_arms","girl_glass_reach","father_carry","hero_lying","young_tea"]
			var sleeve := Vector2(-balance*.0018,-delayed*.002)*h*limit if not linked else Vector2.ZERO
			_set_bone("arm_left",sleeve,(-balance*.028-delayed*.012)*limit if not linked else 0.)
		# Children and held family cels keep their painted eyes exactly on the head.
		# Hair/loose fabric trail the movement instead of following the camera.
		if _bones.has("hair"):
			var lag := MOTION.weight(stage_clock-.21,seed)
			var hair_gain := .53 if neutral_eyes or carry else 1.0
			_set_bone("hair",Vector2(lag*.0019,-delayed*.0012)*h*hair_gain,
				(lag*.028-delayed*.012)*hair_gain if not lying else 0.)

func _create_rig() -> SpriteRig:
	var bones := RegisteredLayers.new()
	bones.neutral_eyes = child_pose
	bones.constrained = contact_pose
	bones.exact_pose = exact_pose
	bones.story_angles = story_angles
	bones.stage_clock = stage_clock
	bones.seed = seed
	bones.pose_key = pose_key
	bones.style = MOTION.style(pose_key)
	# The adapter sets the pose synchronously ahead of both viewport passes and
	# gameplay prop readers. No one-frame lag nor independent LOD clock.
	return bones


func _authored_live_orientation() -> bool:
	return true


func _live_finish_shader() -> Shader:
	return SNOW_FINISH if snow_texture else super._live_finish_shader()


func _configure_finish() -> void:
	super._configure_finish()
	if _live_material and snow_texture:
		_live_material.set_shader_parameter("snow_air_field", snow_texture)


func _surface_masks_texture() -> Texture2D:
	return mask_texture


func animated_canvas_pin(pin: Vector2, joint: StringName) -> Vector2:
	# Prop anchors remain on the actual painted bones after the detail switch.
	# Cancel the RigViewport camera scale back to the original source canvas.
	var part := "arm_right" if joint == &"arm" else ("head" if joint == &"head" else "torso")
	var layer := rig_def.get_layer(part)
	var node := _rig._bones.get(part) as Node2D
	if not layer or not node:
		return pin
	var canvas := Vector2(rig_def.canvas_size)
	return node.to_global(pin * canvas - layer.pivot) / Vector2(_viewport.size)


func inverse_registered_rows(joint: StringName) -> Array[Vector3]:
	# Map composed UV back into the authored texture for prop masks / IK.
	var part := "arm_right" if joint == &"arm" else "torso"
	var layer := rig_def.get_layer(part)
	var node := _rig._bones.get(part) as Node2D
	if not layer or not node:
		return [Vector3.RIGHT,Vector3.UP]
	var canvas := Vector2(rig_def.canvas_size)
	var size := Vector2(_viewport.size)
	var inverse := node.global_transform.affine_inverse()
	var x := inverse.x * size.x / canvas
	var y := inverse.y * size.y / canvas
	var at := (inverse.origin + layer.pivot) / canvas
	return [Vector3(x.x,y.x,at.x),Vector3(x.y,y.y,at.y)]


func sync_stage(alpha: float, angles: Vector3, animate: bool, freeze_pose: bool, layers: int, elapsed: float, footfall: float) -> void:
	story_angles = angles
	exact_pose = freeze_pose
	playing = animate
	var bones := _rig as RegisteredLayers
	bones.story_angles = story_angles
	bones.exact_pose = exact_pose
	bones.stage_clock = elapsed
	bones.footfall = footfall
	bones._apply_pose(0.0)
	_mesh.layers = layers
	var tint := Color(1.0, 1.0, 1.0, alpha)
	_material.albedo_color = tint
	if _live_material:
		_live_material.set_shader_parameter("tint", tint)
