@tool
extends Node
## Correct only known coplanar UV corner collapse on static art. Positions,
## normals, collider meshes, material slots and all healthy triangle data stay unchanged.
@export var surface_slot := 2
@export var target_path: NodePath = NodePath("..")

func _ready() -> void:
	var parent := get_node_or_null(target_path)
	if not parent:
		return
	var views := parent.find_children("*","MeshInstance3D",true,false)
	if parent is MeshInstance3D:
		views.push_front(parent)
	for child in views:
		var view := child as MeshInstance3D
		var original := view.mesh as ArrayMesh
		if not original or surface_slot >= original.get_surface_count() or original.get_blend_shape_count():
			continue
		var patched := _patch(original)
		if not patched:
			continue
		var overrides: Array[Material] = []
		for i in original.get_surface_count():
			overrides.push_back(view.get_surface_override_material(i))
		view.mesh = patched
		for i in overrides.size():
			if overrides[i]:
				view.set_surface_override_material(i,overrides[i])


func _patch(original: ArrayMesh) -> ArrayMesh:
	var arrays := original.surface_get_arrays(surface_slot)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] else PackedVector2Array()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] else PackedVector3Array()
	var tangents: PackedFloat32Array = arrays[Mesh.ARRAY_TANGENT] if arrays[Mesh.ARRAY_TANGENT] else PackedFloat32Array()
	if original.surface_get_primitive_type(surface_slot) != Mesh.PRIMITIVE_TRIANGLES or uv.size() != vertices.size() or normals.size() != vertices.size() or tangents.size() != vertices.size()*4:
		return null
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] else PackedInt32Array()
	var indexed := not indices.is_empty()
	for attr in [Mesh.ARRAY_CUSTOM0,Mesh.ARRAY_CUSTOM1,Mesh.ARRAY_CUSTOM2,Mesh.ARRAY_CUSTOM3,Mesh.ARRAY_BONES,Mesh.ARRAY_WEIGHTS]:
		if arrays[attr] != null:
			return null
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays[Mesh.ARRAY_COLOR] else PackedColorArray()
	var uv2: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2] if arrays[Mesh.ARRAY_TEX_UV2] else PackedVector2Array()
	var repaired := 0
	var entries := indices.size() if indexed else vertices.size()
	for k in range(0,entries,3):
		var a := indices[k] if indexed else k
		var b := indices[k+1] if indexed else k+1
		var c := indices[k+2] if indexed else k+2
		var x := uv[b]-uv[a]
		var y := uv[c]-uv[a]
		if absf(x.cross(y)) >= .00000001 or (vertices[b]-vertices[a]).cross(vertices[c]-vertices[a]).length_squared() <= .000000000001:
			continue
		var ids := [a,b,c]
		var corrected := [uv[a],uv[b],uv[c]]
		# Keep the longest UV edge intact. Lift the third UV by at most one texel
		# in the interior of the existing atlas, not into another island.
		var u := 0
		var v := 1
		var w := 2
		for pair_xy: Vector3i in [Vector3i(1,2,0),Vector3i(2,0,1)]:
			if corrected[pair_xy.x].distance_squared_to(corrected[pair_xy.y]) > corrected[u].distance_squared_to(corrected[v]):
				u = pair_xy.x
				v = pair_xy.y
				w = pair_xy.z
		var side: Vector2 = corrected[v]-corrected[u]
		if side.length_squared() < .00000001:
			corrected[v] += Vector2(.00050,0.0)
			side = corrected[v]-corrected[u]
		var off := side.orthogonal().normalized() * .00065
		var new_uv: Vector2 = corrected[w]+off
		if new_uv.x<0.0 or new_uv.x>1.0 or new_uv.y<0.0 or new_uv.y>1.0:
			new_uv = corrected[w]-off
		corrected[w] = new_uv
		var d := _basis(vertices[a],vertices[b],vertices[c],corrected[0],corrected[1],corrected[2])
		if d.is_empty():
			continue
		for i in 3:
			var old: int = ids[i]
			var j := vertices.size() if indexed else old
			if indexed:
				indices[k+i] = j
				vertices.append(vertices[old])
				normals.append(normals[old])
				uv.append(corrected[i])
				if not colors.is_empty():
					colors.append(colors[old])
				if not uv2.is_empty():
					uv2.append(uv2[old])
			else:
				uv[j] = corrected[i]
			var n := normals[j]
			var tangent: Vector3 = ((d[0] as Vector3)-n*n.dot(d[0])).normalized()
			if tangent.length_squared()<.5:
				tangent = n.cross(Vector3.RIGHT if absf(n.x)<.85 else Vector3.UP).normalized()
			var hand := -1.0 if n.cross(tangent).dot(d[1])<0.0 else 1.0
			var basis := [tangent.x,tangent.y,tangent.z,hand]
			for attr in 4:
				if indexed:
					tangents.append(basis[attr])
				else:
					tangents[j*4+attr] = basis[attr]
		repaired += 1
	if repaired == 0:
		return null
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	if indexed:
		arrays[Mesh.ARRAY_INDEX] = indices
	if not colors.is_empty():
		arrays[Mesh.ARRAY_COLOR] = colors
	if not uv2.is_empty():
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
	var mesh := ArrayMesh.new()
	for i in original.get_surface_count():
		mesh.add_surface_from_arrays(original.surface_get_primitive_type(i),
			arrays if i==surface_slot else original.surface_get_arrays(i))
		mesh.surface_set_material(i,original.surface_get_material(i))
		mesh.surface_set_name(i,original.surface_get_name(i))
	mesh.resource_name = original.resource_name + " (corrected UV)"
	return mesh


func _basis(a: Vector3,b: Vector3,c: Vector3,u: Vector2,v: Vector2,w: Vector2) -> Array[Vector3]:
	var dx := v-u
	var dy := w-u
	var den := dx.cross(dy)
	if absf(den)<.00000001:
		return []
	return [((b-a)*dy.y-(c-a)*dx.y)/den, ((c-a)*dx.x-(b-a)*dy.x)/den]
