extends RefCounted
## Offline version of the original Day 2 aperture: exact CSG subtraction and
## triangle clipping. Bake the output; do not run CSG mutation in normal play.


static func rect(pane: CSGBox3D) -> Rect2:
	var half := Vector2(pane.size.x, pane.size.y) * 0.5
	return Rect2(Vector2(pane.position.x, pane.position.y) - half, half * 2.0)


static func cut_wall(shell: Node3D, rear: CSGBox3D, pane: CSGBox3D) -> void:
	var cut := CSGBox3D.new()
	cut.name = "Проём в венцах"
	cut.operation = CSGShape3D.OPERATION_SUBTRACTION
	rear.add_child(cut)
	cut.global_position = shell.to_global(Vector3(pane.position.x, pane.position.y, rear.position.z))
	cut.size = Vector3(pane.size.x, pane.size.y, rear.size.z + 0.3)


static func clip_tile(shell: Node3D, view: MeshInstance3D, region: Rect2) -> ArrayMesh:
	# Propagate UV and normals across clipped edges instead of painting a
	# replacement surface. Triangles keep the source mesh's local coordinates.
	var src := view.mesh
	var out := ArrayMesh.new()
	for si in src.get_surface_count():
		if src.surface_get_primitive_type(si) != Mesh.PRIMITIVE_TRIANGLES:
			return null
		var arrays := src.surface_get_arrays(si)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL] if arrays[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] if arrays[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if indices.is_empty():
			for idx in verts.size():
				indices.append(idx)
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		surface.set_material(view.get_active_material(si))
		var count := 0
		for ti in range(0, indices.size(), 3):
			var triangle: Array = []
			for j in 3:
				var k := indices[ti + j]
				triangle.append([
					shell.to_local(view.to_global(verts[k])), verts[k],
					uvs[k] if not uvs.is_empty() else Vector2.ZERO,
					normals[k] if not normals.is_empty() else Vector3.BACK,
				])
			var mid := _clip(_clip(triangle, 0, region.position.x, true), 0, region.end.x, false)
			var remaining := [
				_clip(triangle, 0, region.position.x, false),
				_clip(triangle, 0, region.end.x, true),
				_clip(mid, 1, region.position.y, false),
				_clip(mid, 1, region.end.y, true),
			]
			for polygon: Array in remaining:
				for q in range(1, polygon.size() - 1):
					for vertex: Array in [polygon[0], polygon[q], polygon[q + 1]]:
						surface.set_uv(vertex[2])
						surface.set_normal(vertex[3].normalized())
						surface.add_vertex(vertex[1])
						count += 1
		if count > 0:
			surface.generate_tangents()
			surface.commit(out)
	return out if out.get_surface_count() > 0 else null


static func _clip(vertices: Array, axis: int, limit: float, greater: bool) -> Array:
	if vertices.is_empty():
		return []
	var out: Array = []
	var last: Array = vertices.back()
	for here: Array in vertices:
		var x: float = last[0][axis] - limit
		var y: float = here[0][axis] - limit
		var was_in := x >= 0.0 if greater else x <= 0.0
		var is_in := y >= 0.0 if greater else y <= 0.0
		if was_in != is_in:
			var t := clampf(x / (x - y), 0.0, 1.0)
			out.append([last[0].lerp(here[0], t), last[1].lerp(here[1], t), last[2].lerp(here[2], t), last[3].lerp(here[3], t)])
		if is_in:
			out.append(here)
		last = here
	return out
