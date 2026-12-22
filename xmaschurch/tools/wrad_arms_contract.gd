extends SceneTree
## Geometry/skin regression check; the GPU checks exercise the scenes separately.
## Run with an isolated HOME: godot --headless --path . --script tools/wrad_arms_contract.gd

const Rig := preload("res://scenes/characters/wrad/wrad_arms.tscn")
const Body := preload("res://scenes/characters/wrad/intro_body_cutout.gd")
var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var neutral := Rig.instantiate()
	var muddy := Rig.instantiate()
	root.add_child(neutral)
	root.add_child(muddy)
	_check(neutral.is_bound() and muddy.is_bound(), "both imported instances are usable")
	if _fails > 0:
		quit(_fails)
		return
	_check(neutral.skeleton.get_bone_count() == 50, "author skeleton")
	_check(neutral.skeleton.find_bone(&"wrist_ik.r") >= 0, "IK controller exported")
	_check(neutral.skeleton.find_bone(&"arm_target.l") >= 0, "pole controller exported")

	for side in [&"r", &"l"]:
		var mesh_name := "RightArm" if side == &"r" else "LeftArm"
		var shape := neutral.find_child(mesh_name, true, false) as MeshInstance3D
		var dirty_shape := muddy.find_child(mesh_name, true, false) as MeshInstance3D
		_check(is_instance_valid(shape) and not shape.is_visible_in_tree(), "%s hidden by default" % side)
		_check(shape.mesh.surface_get_array_index_len(0) / 3 == 598, "%s retains original faces" % side)
		_check(shape.skin.get_bind_count() == 50, "%s retains original skin" % side)
		neutral.show_side(side, true)
		_check(shape.is_visible_in_tree() and not dirty_shape.is_visible_in_tree(), "%s isolated visibility" % side)

		var s := 1. if side == &"r" else -1.
		var shoulder := Vector3(s * .19, -.29, .015)
		var palm := Vector3(s * .098, -.18, -.37)
		var pole := Vector3(s * .34, -.48, -.14)
		var wrist: Transform3D = neutral.wrist_for_pad(side, palm, Vector3.FORWARD, Vector3.UP)
		var error: float = neutral.pose_world(side, shoulder, pole, wrist, -.20)
		_check(error < .001 and Vector3(neutral.palm_world(side)).distance_to(palm) < .002, "%s contact" % side)
		_check(is_finite(neutral.minimum_pad_clearance(side, palm, Vector3.BACK)), "%s skin contributes contact" % side)

		var far := Transform3D(wrist.basis, wrist.origin + Vector3.FORWARD * 1.2)
		_check(neutral.pose_world(side, shoulder, pole, far, .7) > .4, "%s impossible distance is reported" % side)
		var bound: Transform3D = neutral.bone_world("wrist." + str(side))
		_check(bound.origin.distance_to(shoulder) < neutral.max_reach(side) + .001, "%s stays within physical reach" % side)

		muddy.set_skin_soil(.86)
		muddy.set_skin_wetness(.42)
		_check(is_equal_approx(float(dirty_shape.get_instance_shader_parameter(&"skin_soil")), .86),
			"%s local grime" % side)
		var default_soil: Variant = shape.get_instance_shader_parameter(&"skin_soil")
		_check(default_soil == null or is_zero_approx(float(default_soil)),
			"%s unrelated instances stay clean" % side)
		muddy.set_skin_soil(0.)
		_check(is_zero_approx(float(dirty_shape.get_instance_shader_parameter(&"skin_soil"))), "%s washes clean" % side)

	var hero := (load("res://assets/models/hero/Superhero_Male_FullBody.gltf") as PackedScene).instantiate()
	root.add_child(hero)
	var original_skeleton := hero.find_child("Skeleton3D", true, false) as Skeleton3D
	for node in hero.find_children("*", "MeshInstance3D", true, false):
		var piece := node as MeshInstance3D
		if piece.skin and piece.mesh.get_aabb().size.x > 1.:
			var trim := Body.without_arms(piece, original_skeleton)
			_check(trim and trim.surface_get_array_index_len(0) / 3 == 8004, "intro original body: only arms removed")
			_check(piece.mesh.surface_get_array_index_len(0) / 3 == 12566, "base asset unchanged")
			break
	print("WRAD_ARMS_CONTRACT failures=", _fails)
	quit(_fails)


func _check(ok: bool, description: String) -> void:
	if not ok:
		_fails += 1
		push_error("WRAD: " + description)
