extends RefCounted
## Keep the exact original torso and leg binds for the intro's animated body.
## Remove only the original arm surfaces where WRAD now supplies the silhouette.

static var _cached: ArrayMesh


static func without_arms(original: MeshInstance3D, skeleton: Skeleton3D) -> ArrayMesh:
	if _cached:
		return _cached
	var mesh := original.mesh as ArrayMesh
	if not mesh or not original.skin:
		return null
	var skin := original.skin
	var excluded: Dictionary = {}
	for bind in skin.get_bind_count():
		var bone_name := String(skin.get_bind_name(bind))
		var index := skin.get_bind_bone(bind)
		if bone_name.is_empty() and index >= 0 and index < skeleton.get_bone_count():
			bone_name = skeleton.get_bone_name(index)
		var lower := bone_name.to_lower()
		if lower.begins_with("upperarm_") or lower.begins_with("lowerarm_") or lower.begins_with("hand_"):
			excluded[bind] = true
		elif lower.begins_with("thumb_") or lower.begins_with("index_") or lower.begins_with("middle_") or lower.begins_with("ring_") or lower.begins_with("pinky_"):
			excluded[bind] = true
	if excluded.is_empty():
		return null

	var trimmed_all := ArrayMesh.new()
	var cut := 0
	for i in mesh.get_surface_count():
		var data := mesh.surface_get_arrays(i)
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
		var wk: PackedFloat32Array = data[Mesh.ARRAY_WEIGHTS]
		var bi: PackedInt32Array = data[Mesh.ARRAY_BONES]
		var v: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		if v.is_empty() or indices.is_empty() or wk.is_empty() or bi.size() != wk.size():
			continue
		var influences := wk.size() / v.size()
		var arm := PackedFloat32Array()
		arm.resize(v.size())
		for vertex in v.size():
			var weight := 0.
			for a in influences:
				var j := vertex * influences + a
				if excluded.has(bi[j]):
					weight += wk[j]
			arm[vertex] = weight
		var kept := PackedInt32Array()
		for t in range(0, indices.size(), 3):
			var a := indices[t]
			var b := indices[t + 1]
			var c := indices[t + 2]
			var combined := (arm[a] + arm[b] + arm[c]) / 3.
			if combined > .61:
				cut += 1
				continue
			kept.append(a)
			kept.append(b)
			kept.append(c)
		if not kept.is_empty():
			data[Mesh.ARRAY_INDEX] = kept
			var flags := mesh.surface_get_format(i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS
			trimmed_all.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data, [], {}, flags)
			trimmed_all.surface_set_material(trimmed_all.get_surface_count() - 1, mesh.surface_get_material(i))
	if trimmed_all.get_surface_count() > 0 and cut > 0:
		_cached = trimmed_all
	return _cached
