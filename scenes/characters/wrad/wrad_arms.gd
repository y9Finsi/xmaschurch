extends Node3D
## WRAD viewmodel in metres. The imported joints retain their original skin
## bind transforms. glTF exports the control bones, not Blender's constraints,
## so world-space contacts use an analytic, fixed-length two-bone IK solve.
## Nothing is drawn unless a scene explicitly calls show_side.

const COAT_SHADER := preload("res://scenes/characters/wrad/viewmodel_fabric.gdshader")
const DIGITS := [&"thumb", &"index", &"middle", &"ring", &"pinky"]
const SIDES := [&"r", &"l"]
const WORLD_SCALE := .096
const MAX_WRIST_BEND := deg_to_rad(78.)
const MAX_PRONATION := deg_to_rad(98.)

static var _cached_meshes: Array[ArrayMesh] = []
static var _pad_vertices: Array[Array] = []

var skeleton: Skeleton3D
var _parts: Array[MeshInstance3D] = []
var _chains: Dictionary = {}
var _tracked_signature: int = 0
var _source_chains: Dictionary = {}


func _ready() -> void:
	skeleton = find_child("Skeleton3D", true, false) as Skeleton3D
	var imported: MeshInstance3D
	for node in find_children("*", "MeshInstance3D", true, false):
		var shape := node as MeshInstance3D
		if shape.skin and shape.mesh:
			imported = shape
			break
	if not skeleton or not imported:
		push_error("WRAD: missing imported skeleton or skin")
		return
	for side in SIDES:
		var chain := _index_chain(side)
		if chain.is_empty():
			push_error("WRAD: unexpected arm anatomy for %s" % side)
			return
		_chains[side] = chain

	if _cached_meshes.is_empty():
		_cached_meshes = _separate(imported)
	var original := imported.mesh.surface_get_material(0) as StandardMaterial3D
	if _cached_meshes.size() != SIDES.size() or not original or not original.albedo_texture:
		push_error("WRAD: imported skin or texture unavailable")
		return
	var finish := ShaderMaterial.new()
	finish.shader = COAT_SHADER
	finish.set_shader_parameter("skin_texture", original.albedo_texture)
	for i in SIDES.size():
		var part := MeshInstance3D.new()
		part.name = "RightArm" if i == 0 else "LeftArm"
		part.mesh = _cached_meshes[i]
		part.skin = imported.skin
		part.material_override = finish
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.custom_aabb = AABB(Vector3(-12., -12., -16.), Vector3(24., 24., 32.))
		part.visible = false
		imported.add_sibling(part)
		part.transform = imported.transform
		part.skeleton = part.get_path_to(skeleton)
		_parts.append(part)
	imported.hide()


func is_bound() -> bool:
	return is_instance_valid(skeleton) and _parts.size() == SIDES.size()


func show_side(side: StringName, enabled: bool) -> void:
	var index := SIDES.find(side)
	if is_bound() and index >= 0:
		_parts[index].visible = enabled


func gray_world(weight: float) -> void:
	for part in _parts:
		part.set_instance_shader_parameter(&"world_gray", clampf(weight, 0., 1.))


func set_draw_layer(bit: int) -> void:
	for part in _parts:
		part.layers = bit


func set_skin_soil(value: float) -> void:
	for part in _parts:
		part.set_instance_shader_parameter(&"skin_soil", clampf(value, 0., 1.))


func set_skin_wetness(value: float) -> void:
	for part in _parts:
		part.set_instance_shader_parameter(&"skin_wetness", clampf(value, 0., 1.))


func set_sleeve_tint(tint: Color) -> void:
	if is_bound():
		var finish := _parts[0].material_override as ShaderMaterial
		finish.set_shader_parameter("coat", tint)


func set_finish(shader: Shader) -> void:
	# Per instance: do not change the imported art or the shared Day 0/2/3
	# finish for a single shot. Both sides use the same instance material.
	if is_bound() and shader:
		var finish := _parts[0].material_override as ShaderMaterial
		var atlas: Texture2D = finish.get_shader_parameter("skin_texture")
		finish.shader = shader
		finish.set_shader_parameter("skin_texture", atlas)


func max_reach(side: StringName) -> float:
	# Usable upper-arm length + forearm length, with a slight elbow bend.
	if not _chains.has(side):
		return .49
	var chain: Dictionary = _chains[side]
	return (float(chain.upper_len) + float(chain.lower_len)) * WORLD_SCALE * .991


func bone_world(bone_name: StringName) -> Transform3D:
	if not skeleton:
		return global_transform
	var bone := skeleton.find_bone(bone_name)
	if bone < 0:
		return global_transform
	var world_pose := skeleton.global_transform * skeleton.get_bone_global_pose(bone)
	return Transform3D(world_pose.basis.orthonormalized(), world_pose.origin)


func palm_world(side: StringName) -> Vector3:
	var wrist := bone_world("wrist." + str(side))
	return wrist * _pad_offset(side)


func minimum_pad_clearance(side: StringName, surface: Vector3, normal: Vector3, palm_only := false, whole_contact := false) -> float:
	var index := SIDES.find(side)
	if not is_bound() or index < 0 or _pad_vertices.size() <= index:
		return INF
	# Use the actual skinned surface, not the joint centres. Glass contact
	# includes the side of each finger and the visible wrist under the cuff.
	# Other callers can still ask for the original palm/fingertip sample.
	var skin := _parts[index].skin
	var deformations: Dictionary = {}
	var rows: Array = _pad_vertices[index]
	var space := skeleton.global_transform
	var least := INF
	for row in rows:
		if (palm_only and not row[3]) or (not whole_contact and not row[4]):
			continue
		var vertex: Vector3 = row[0]
		var binds: PackedInt32Array = row[1]
		var weights: PackedFloat32Array = row[2]
		var p := Vector3.ZERO
		for i in binds.size():
			var bind := binds[i]
			if not deformations.has(bind):
				var bone := skeleton.find_bone(skin.get_bind_name(bind))
				if bone < 0:
					bone = skin.get_bind_bone(bind)
				if bone < 0:
					continue
				deformations[bind] = skeleton.get_bone_global_pose(bone) * skin.get_bind_pose(bind)
			var deformation: Transform3D = deformations[bind]
			p += (deformation * vertex) * weights[i]
		least = minf(least, (space * p - surface).dot(normal))
	return least


func wrist_for_pad(side: StringName, point: Vector3, pad_normal: Vector3, fingers_up: Vector3) -> Transform3D:
	# The right model's palm is on -X relative to its wrist socket; left is
	# mirrored. Basis stays right handed, without mirroring the actual bones.
	var n := pad_normal.normalized()
	var y := fingers_up.slide(n).normalized()
	var x := n * (-1. if side == &"r" else 1.)
	var axes := Basis(x, y, x.cross(y)).orthonormalized()
	return Transform3D(axes, point - axes * _pad_offset(side))


func pose_camera(side: StringName, camera: Camera3D, shoulder: Vector3, elbow_pole: Vector3, wrist: Transform3D, curl: float = 0.) -> float:
	var eye := camera.global_transform
	return pose_world(side, eye * shoulder, eye * elbow_pole, eye * wrist, curl)


func pose_world(side: StringName, shoulder: Vector3, elbow_pole: Vector3, wrist: Transform3D, curl: float = 0.) -> float:
	if not is_bound() or not _chains.has(side):
		return INF
	var chain: Dictionary = _chains[side]
	var inv := skeleton.global_transform.affine_inverse()
	var start := inv * shoulder
	var target := inv * wrist.origin
	var elbow_guide := inv * elbow_pole
	var upper_len: float = chain.upper_len
	var lower_len: float = chain.lower_len
	var desired_basis := (inv.basis * wrist.basis).orthonormalized()
	var axis := start.direction_to(target)
	if axis.length_squared() < .5:
		axis = -desired_basis.z
	var plane := (elbow_guide - start).slide(axis).normalized()
	if plane.length_squared() < .5:
		plane = desired_basis.x.cross(axis).normalized()
	if plane.length_squared() < .5:
		plane = axis.cross(Vector3.RIGHT if absf(axis.x) < .87 else Vector3.UP).normalized()

	# In a chain of lengths a,b, cosine rule locates the elbow circle.
	# Pole selects one point on it. Clamp reach instead of scaling the mesh.
	var length_limit := (upper_len + lower_len) * .991
	var distance := clampf(start.distance_to(target), maxf(absf(upper_len - lower_len) + .05, length_limit * .18), length_limit)
	var solved_wrist := start + distance * axis
	var run := (upper_len * upper_len - lower_len * lower_len + distance * distance) / (2. * distance)
	var lift := sqrt(maxf(0., upper_len * upper_len - run * run))
	var elbow := start + axis * run + plane * lift
	var upper_axis := start.direction_to(elbow)
	var fore_axis := elbow.direction_to(solved_wrist)
	var bend_plane := upper_axis.cross(fore_axis).normalized()
	var upper_basis := _arm_basis(upper_axis, bend_plane)
	var fore_basis := _arm_basis(fore_axis, bend_plane)
	var arm_pose := Transform3D(upper_basis, start)
	var fore_pose := Transform3D(fore_basis, elbow)

	var wrist_angle := fore_axis.angle_to(desired_basis.y)
	if wrist_angle > MAX_WRIST_BEND:
		var rotation_axis := desired_basis.y.cross(fore_axis).normalized()
		if rotation_axis.length_squared() > .5:
			desired_basis = Basis(rotation_axis, wrist_angle - MAX_WRIST_BEND) * desired_basis
	var wrist_pose := Transform3D(desired_basis, solved_wrist)

	# Shoulder vertices around the outer seam keep following the bicep
	# (they have weights on the clavicle even though the model has no torso).
	var upper_rest: Transform3D = chain.upper_rest
	var shoulder_rest: Transform3D = chain.shoulder_rest
	var shoulder_pose := arm_pose * upper_rest.affine_inverse() * shoulder_rest
	var shoulder_id: int = chain.shoulder
	var upper_id: int = chain.upper
	var fore_id: int = chain.fore
	var wrist_id: int = chain.wrist
	var parent := skeleton.get_bone_parent(shoulder_id)
	_set_local(shoulder_id, skeleton.get_bone_global_pose(parent).affine_inverse() * shoulder_pose)
	_set_local(upper_id, shoulder_pose.affine_inverse() * arm_pose)
	_set_local(fore_id, arm_pose.affine_inverse() * fore_pose)
	_set_local(wrist_id, fore_pose.affine_inverse() * wrist_pose)
	_pose_twist(chain, fore_basis, desired_basis)
	pose_curl(side, curl)
	return (skeleton.to_global(solved_wrist)).distance_to(wrist.origin)


func pose_curl(side: StringName, curl: float) -> void:
	if not _chains.has(side):
		return
	var sign_side := 1. if side == &"r" else -1.
	var chain: Dictionary = _chains[side]
	var value := clampf(curl, -.30, 1.)
	for i in DIGITS.size():
		var finger: Array = chain.fingers[i]
		var variation := [ .44, .83, 1., 1.03, 1.08 ][i] as float
		for segment in finger.size():
			var binding: Dictionary = finger[segment]
			var max_angle := [1.08, 1.17, .79][segment] as float
			var rotated := Quaternion(Vector3.BACK, sign_side * value * variation * max_angle)
			var rest: Quaternion = binding.rest
			skeleton.set_bone_pose_rotation(binding.bone, rest * rotated)


func pose_contact_digits(side: StringName, articulation: Array[Vector2]) -> void:
	# X is flex, Y is each root's abduction from the imported rest pose.
	# Side-specific local axes preserve the wrist and the original skin binds.
	# Other scenes still call pose_curl/retarget_world exactly as before.
	if not _chains.has(side) or articulation.size() != DIGITS.size():
		return
	var sign_side := 1. if side == &"r" else -1.
	var chain: Dictionary = _chains[side]
	for i in DIGITS.size():
		var finger: Array = chain.fingers[i]
		var motion := articulation[i]
		for segment in finger.size():
			var bind: Dictionary = finger[segment]
			var gain := [ .84, 1.09, .72 ][segment] as float
			var bend := Quaternion(Vector3.BACK, sign_side * clampf(motion.x * gain, -.16, 1.20))
			var rest: Quaternion = bind.rest
			var splay := Quaternion(Vector3.RIGHT, clampf(motion.y, -.24, .24)) if segment == 0 else Quaternion.IDENTITY
			skeleton.set_bone_pose_rotation(bind.bone, rest * splay * bend)


func retarget_world(source: Skeleton3D) -> void:
	if not is_bound() or not is_instance_valid(source):
		return
	if source.get_instance_id() != _tracked_signature:
		_tracked_signature = source.get_instance_id()
		_source_chains.clear()
		for side in SIDES:
			var spec := _source_chain(source, side)
			if not spec.is_empty():
				_source_chains[side] = spec
	var body := source.global_transform
	for side in SIDES:
		if not _source_chains.has(side):
			continue
		var src: Dictionary = _source_chains[side]
		var sup := source.get_bone_global_pose(src.upper)
		var sel := source.get_bone_global_pose(src.fore)
		var swr := source.get_bone_global_pose(src.wrist)
		var middle := source.get_bone_global_pose(src.middle).origin
		var index := source.get_bone_global_pose(src.index).origin
		var pinky := source.get_bone_global_pose(src.pinky).origin
		var y := (middle - swr.origin).normalized()
		var thumb_axis := (index - pinky).slide(y).normalized()
		var x := y.cross(thumb_axis)
		if x.length_squared() < .5:
			x = swr.basis.x.normalized()
		var basis_world := (body.basis * _arm_basis(y, x)).orthonormalized()
		var shoulder: Vector3 = body * sup.origin
		var elbow_pole: Vector3 = body * sel.origin
		var wrist_pose := Transform3D(basis_world, body * swr.origin)
		pose_world(side, shoulder, elbow_pole, wrist_pose)
		_retarget_fingers(source, src, side)


func _retarget_fingers(source: Skeleton3D, src: Dictionary, side: StringName) -> void:
	var dst: Dictionary = _chains[side]
	var sign_side := 1. if side == &"r" else -1.
	for i in DIGITS.size():
		var target_finger: Array = dst.fingers[i]
		var source_finger: Array = src.fingers[i]
		for segment in target_finger.size():
			var source_segment: Dictionary = source_finger[segment]
			var bind: Dictionary = target_finger[segment]
			if source_segment.bone < 0:
				continue
			var original: Quaternion = source_segment.rest
			var q_delta := original.inverse() * source.get_bone_pose_rotation(source_segment.bone)
			var bend := Vector3.UP.angle_to(q_delta * Vector3.UP)
			var shift := (q_delta * Vector3.UP).dot(source_segment.curl_direction)
			var flex := clampf(bend * (-1. if shift < -.025 else 1.), -.14, 1.31)
			var rest: Quaternion = bind.rest
			skeleton.set_bone_pose_rotation(bind.bone, rest * Quaternion(Vector3.BACK, sign_side * flex))


func _source_chain(source: Skeleton3D, side: StringName) -> Dictionary:
	var suffix := String(side)
	var wrist := source.find_bone("hand_" + suffix)
	var upper := source.find_bone("upperarm_" + suffix)
	var fore := source.find_bone("lowerarm_" + suffix)
	var middle := source.find_bone("middle_01_" + suffix)
	var index := source.find_bone("index_01_" + suffix)
	var pinky := source.find_bone("pinky_01_" + suffix)
	if mini(mini(mini(wrist, upper), mini(fore, middle)), mini(index, pinky)) < 0:
		return {}
	var curl_side := 1. if side == &"r" else -1.
	var source_pad := source.get_bone_global_rest(wrist).basis.x.normalized() * -curl_side
	var fingers: Array = []
	for digit in DIGITS:
		var group: Array = []
		for i in range(1, 4):
			var b := source.find_bone("%s_0%d_%s" % [digit, i, suffix])
			group.append({
				"bone": b,
				"rest": source.get_bone_rest(b).basis.orthonormalized().get_rotation_quaternion() if b >= 0 else Quaternion.IDENTITY,
				"curl_direction": (source.get_bone_global_rest(b).basis.inverse() * source_pad).slide(Vector3.UP).normalized() if b >= 0 else Vector3.ZERO
			})
		fingers.append(group)
	return {"wrist": wrist, "upper": upper, "fore": fore, "middle": middle, "index": index, "pinky": pinky, "fingers": fingers}


func _index_chain(side: StringName) -> Dictionary:
	var suffix := "." + str(side)
	var shoulder := skeleton.find_bone("shoulder" + suffix)
	var upper := skeleton.find_bone("bicep" + suffix)
	var fore := skeleton.find_bone("forearm" + suffix)
	var wrist := skeleton.find_bone("wrist" + suffix)
	var twist0 := skeleton.find_bone("forearm.Twist0" + suffix)
	var twist1 := skeleton.find_bone("forearm.Twist1" + suffix)
	if mini(mini(mini(shoulder, upper), mini(fore, wrist)), mini(twist0, twist1)) < 0:
		return {}
	var fingers: Array = []
	for digit in DIGITS:
		var group: Array = []
		for i in range(1, 4):
			var bone := skeleton.find_bone("finger_%s%d%s" % [digit, i, suffix])
			if bone < 0:
				return {}
			group.append({"bone": bone, "rest": skeleton.get_bone_rest(bone).basis.get_rotation_quaternion()})
		fingers.append(group)
	return {
		"shoulder": shoulder, "upper": upper, "fore": fore, "wrist": wrist,
		"upper_rest": skeleton.get_bone_global_rest(upper),
		"shoulder_rest": skeleton.get_bone_global_rest(shoulder),
		"upper_len": skeleton.get_bone_rest(fore).origin.length(),
		"lower_len": skeleton.get_bone_rest(wrist).origin.length(),
		"twist0": twist0, "twist1": twist1, "fingers": fingers
	}


func _separate(original: MeshInstance3D) -> Array[ArrayMesh]:
	var result: Array[ArrayMesh] = []
	var model := original.mesh as ArrayMesh
	if not model:
		return result
	var to_skeleton := skeleton.global_transform.affine_inverse() * original.global_transform
	var arrays := model.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var original_indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var skin_bindings: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
	var skin_weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
	@warning_ignore("integer_division")
	var influences := skin_bindings.size() / verts.size()
	var side_indices: Array[PackedInt32Array] = [PackedInt32Array(), PackedInt32Array()]
	var probes: Array[Array] = [[], []]
	var color := PackedColorArray()
	color.resize(verts.size())
	var wrist_r := skeleton.get_bone_global_rest(_chains[&"r"].wrist).affine_inverse()
	var wrist_l := skeleton.get_bone_global_rest(_chains[&"l"].wrist).affine_inverse()
	for i in verts.size():
		var v := to_skeleton * verts[i]
		var relative := wrist_r * v if v.x > 0. else wrist_l * v
		var a := -relative.y
		var cuff := clampf(1. - absf(a - .28) * 2.25, 0., 1.)
		var cloth := clampf((a - .08) * 1.65, 0., 1.)
		var seam := clampf(1. - absf(relative.z) * 3.4, 0., 1.)
		var side := 0 if v.x > 0. else 1
		var palmar := relative.x * (-1. if side == 0 else 1.)
		# In zones without fabric these channels mark only the wear areas:
		# an oblique palm crease and the finger tips. No baked dirty texture.
		var stripe := (1. - smoothstep(.085, .26, absf(relative.y - .44 - relative.z * .24))) * smoothstep(.01, .185, palmar)
		var nails := smoothstep(.85, 1.45, relative.y) * (1. - smoothstep(.06, .18, palmar))
		# Extra longitudinal coordinate for a real cuff edge in opt-in finishes.
		# The ordinary material does not sample vertex alpha.
		color[i] = Color(cloth, lerpf(stripe, cuff, cloth), lerpf(nails, seam, cloth), clampf((a + .10) / 2.45, 0., 1.))
		var legacy_pad := relative.y > .08 and (palmar > .075 or relative.y > 1.10)
		# Sample a little past the glass skin shader's cuff cut, so vertices
		# on either side of a triangle crossing the cuff can constrain IK.
		if relative.y > -.16:
			var binds := PackedInt32Array()
			var weights := PackedFloat32Array()
			for j in influences:
				var slot := i * influences + j
				if skin_weights[slot] > .0001:
					binds.append(skin_bindings[slot])
					weights.append(skin_weights[slot])
			probes[side].append([verts[i], binds, weights, legacy_pad and relative.y < .57, legacy_pad])
	# Authored mesh has two non-intersecting components with opposite x signs.
	# Keep original vertex order, indices, UVs, normals, and skin weights.
	for i in range(0, original_indices.size(), 3):
		var a := original_indices[i]
		var b := original_indices[i + 1]
		var c := original_indices[i + 2]
		var side := 0 if (to_skeleton * ((verts[a] + verts[b] + verts[c]) / 3.)).x > 0. else 1
		side_indices[side].append(a)
		side_indices[side].append(b)
		side_indices[side].append(c)
	for part_indices in side_indices:
		if part_indices.is_empty():
			return []
		var sub := arrays.duplicate()
		sub[Mesh.ARRAY_COLOR] = color
		sub[Mesh.ARRAY_INDEX] = part_indices
		var piece := ArrayMesh.new()
		var flags: int = model.surface_get_format(0) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
		piece.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, sub, [], {}, flags)
		result.append(piece)
	_pad_vertices = probes
	return result


func _arm_basis(along: Vector3, lateral: Vector3) -> Basis:
	var x := lateral.slide(along).normalized()
	return Basis(x, along, x.cross(along)).orthonormalized()


func _pose_twist(chain: Dictionary, fore: Basis, wrist: Basis) -> void:
	var desired := wrist.x.slide(fore.y).normalized()
	if desired.length_squared() < .5:
		return
	var twist := clampf(fore.x.signed_angle_to(desired, fore.y), -MAX_PRONATION, MAX_PRONATION)
	var twist0: int = chain.twist0
	var twist1: int = chain.twist1
	var start := skeleton.get_bone_rest(twist0).basis.orthonormalized().get_rotation_quaternion()
	var middle := skeleton.get_bone_rest(twist1).basis.orthonormalized().get_rotation_quaternion()
	skeleton.set_bone_pose_rotation(twist0, start * Quaternion(Vector3.UP, twist * .25))
	skeleton.set_bone_pose_rotation(twist1, middle * Quaternion(Vector3.UP, twist * .44))


func _set_local(bone: int, pose: Transform3D) -> void:
	skeleton.set_bone_pose_position(bone, pose.origin)
	skeleton.set_bone_pose_rotation(bone, pose.basis.orthonormalized().get_rotation_quaternion())


func _pad_offset(side: StringName) -> Vector3:
	return Vector3(-.235 if side == &"r" else .235, .375, .015) * WORLD_SCALE
