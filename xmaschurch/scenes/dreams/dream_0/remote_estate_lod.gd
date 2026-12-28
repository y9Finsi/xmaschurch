extends RefCounted
## Only permanently remote source geometry. The original meshes and materials
## stay shared and immutable. No camera range hide, no gameplay state change.
## Full geometry retained in memory for a controlled in-session A/B.
const FIXED_FAR: Array[String] = [
	"FarSouthWestTower", "FarSouthEastTower", "SouthMoonWest", "SouthMoonEast"
]
const ADAPTIVE_FAR: Array[String] = [
	"FarCrossStreet", "NorthWestDepthTower", "EastGateDepth", "EastHorizonTower",
	"WestWalkBlock", "WestServiceTower", "ServiceBackSkyline", "V10EastHorizonInfill", "V10ShopRightHorizonInfill"
]
const ADAPTIVE_BIAS := .68
const FIXED_INDEX_FALLBACK := preload("res://scenes/dreams/dream_0/remote_tower_lod_indices.gd")

var _mesh_cache: Dictionary = {}
var _records: Array[Dictionary] = []
var _pane_records: Array[Dictionary] = []
var _statistics := {}
var _initialized := false
var _optimized := false


func configure(estate: Node3D) -> void:
	if _initialized or not is_instance_valid(estate):
		return
	_initialized = true
	var fixed_before := 0
	var fixed_after := 0
	var fixed_nodes := 0
	var adaptive_nodes := 0
	var pane_before := 0
	var pane_after := 0
	for name: String in FIXED_FAR + ADAPTIVE_FAR:
		var building := estate.get_node_or_null(NodePath(name)) as Node3D
		if not building:
			push_warning("Remote skyline: missing authored building " + name)
			continue
		var fixed := name in FIXED_FAR
		var panes := building.get_node_or_null("InhabitedWindows") as Node3D
		for raw in building.find_children("*", "MeshInstance3D", true, false):
			var visual := raw as MeshInstance3D
			if not visual or not visual.mesh:
				continue
			# Do not replace backing/extra local facade repair or original panes.
			if "V10UpperWindowBacking" in str(building.get_path_to(visual)):
				continue
			if panes and panes.is_ancestor_of(visual):
				continue
			if not visual.mesh is ArrayMesh:
				continue
			var source := visual.mesh as ArrayMesh
			var original_overrides: Array[Material] = []
			for surface in range(source.get_surface_count()):
				original_overrides.append(visual.get_surface_override_material(surface))
			var replacement: ArrayMesh = null
			if fixed:
				var count := _index_triangles(source)
				fixed_before += count
				replacement = _fixed_imported_lod(source)
				fixed_after += _index_triangles(replacement) if replacement else count
				if replacement:
					fixed_nodes += 1
			else:
				adaptive_nodes += 1
			_records.append({
				"node": visual, "mesh": source, "replacement": replacement,
				"overrides": original_overrides, "bias": visual.lod_bias,
				"shadow": visual.cast_shadow, "fixed": fixed
			})
		if panes and panes.visible:
			var counts := _build_pane_batches(panes)
			pane_before += counts.x
			pane_after += counts.y
	_statistics = {
		"fixed_far_buildings": FIXED_FAR.duplicate(),
		"adaptive_far_buildings": ADAPTIVE_FAR.duplicate(),
		"fixed_source_triangles": fixed_before,
		"fixed_prepared_triangles": fixed_after,
		"fixed_replaced_mesh_nodes": fixed_nodes,
		"adaptive_mesh_nodes": adaptive_nodes,
		"pane_draw_nodes_before": pane_before,
		"pane_draw_nodes_after": pane_after,
		"adaptive_bias": ADAPTIVE_BIAS
	}
	set_optimized(true)


func _index_triangles(mesh: ArrayMesh) -> int:
	var total := 0
	for i in range(mesh.get_surface_count()):
		if mesh.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			continue
		var indices := mesh.surface_get_array_index_len(i)
		var count := indices if indices > 0 else mesh.surface_get_array_len(i)
		total += int(count / 3)
	return total


func _surface_lods(mesh: ArrayMesh, surface: int) -> Dictionary:
	if mesh.has_method("surface_get_lods"):
		var lods: Variant = mesh.call("surface_get_lods", surface)
		if lods is Dictionary:
			return lods
	# Some Godot builds expose this only at the RenderingServer layer.
	if RenderingServer.has_method("mesh_surface_get_lods"):
		var server_lods: Variant = RenderingServer.call("mesh_surface_get_lods", mesh.get_rid(), surface)
		if server_lods is Dictionary:
			return server_lods
	return {}


func _fixed_imported_lod(source: ArrayMesh) -> ArrayMesh:
	var id := source.get_instance_id()
	if _mesh_cache.has(id):
		return _mesh_cache[id]
	# A fixed LOD copy is made only for static unrigged triangle surfaces
	# with a genuine smaller importer-generated index buffer. No UV rewrite.
	if source.get_blend_shape_count() != 0:
		_mesh_cache[id] = null
		return null
	var surfaces: Array[Array] = []
	var reduced := false
	for i in range(source.get_surface_count()):
		if source.surface_get_primitive_type(i) != Mesh.PRIMITIVE_TRIANGLES:
			_mesh_cache[id] = null
			return null
		var arrays := source.surface_get_arrays(i)
		if arrays.size() != Mesh.ARRAY_MAX:
			_mesh_cache[id] = null
			return null
		# Custom vertex channels would need matching format flags; preserve them
		# by not creating a replacement for an unfamiliar source.
		for attr in [Mesh.ARRAY_CUSTOM0, Mesh.ARRAY_CUSTOM1, Mesh.ARRAY_CUSTOM2, Mesh.ARRAY_CUSTOM3,
				Mesh.ARRAY_BONES, Mesh.ARRAY_WEIGHTS]:
			if arrays[attr] != null and not arrays[attr].is_empty():
				_mesh_cache[id] = null
				return null
		if arrays[Mesh.ARRAY_INDEX] is PackedInt32Array and arrays[Mesh.ARRAY_VERTEX] is PackedVector3Array:
			var original: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
			var selected := original
			var vertex_count: int = arrays[Mesh.ARRAY_VERTEX].size()
			for raw_lod: Variant in _surface_lods(source, i).values():
				if not raw_lod is PackedInt32Array:
					continue
				var test: PackedInt32Array = raw_lod
				if test.is_empty() or test.size() >= selected.size() or test.size() % 3 != 0:
					continue
				var valid := true
				for index in test:
					if index < 0 or index >= vertex_count:
						valid = false
						break
				if valid:
					selected = test
			# Fallback for builds that do not bind surface_get_lods to scripts:
			# exact importer-produced indices, only for matching actual source order.
			if selected.size() == original.size():
				var fallback := FIXED_INDEX_FALLBACK.choose(original, vertex_count)
				if not fallback.is_empty():
					selected = fallback
			if selected.size() < original.size():
				arrays[Mesh.ARRAY_INDEX] = selected
				reduced = true
		surfaces.append(arrays)
	if not reduced:
		_mesh_cache[id] = null
		return null
	var result := ArrayMesh.new()
	result.resource_name = source.resource_name + "_RemoteImportedLOD"
	for i in range(surfaces.size()):
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfaces[i])
		result.surface_set_material(i, source.surface_get_material(i))
		result.surface_set_name(i, source.surface_get_name(i))
	# Preserve original conservative bounds and exact optional shadow resource.
	# On the southern-only reduced meshes shadow casting is disabled as the
	# Moon's directional shadow vector carries them away from the playable yard.
	result.custom_aabb = source.get_aabb()
	if source.shadow_mesh:
		result.shadow_mesh = source.shadow_mesh
	if result.get_surface_count() != source.get_surface_count() or _index_triangles(result) >= _index_triangles(source):
		_mesh_cache[id] = null
		return null
	_mesh_cache[id] = result
	return result


func _build_pane_batches(panes: Node3D) -> Vector2i:
	# Batch existing *pairs* with identical QuadMesh and material. Source
	# authored on/off pattern, every transform, layers and emission preserved.
	var groups: Dictionary = {}
	for raw in panes.get_children():
		var pane := raw as MeshInstance3D
		if not pane or not pane.visible or not pane.mesh is QuadMesh:
			continue
		if pane.get_surface_override_material_count() > 0 and pane.get_surface_override_material(0) != null:
			continue
		if pane.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			continue
		# Keep unusual overrides separate; no shader/texture atlas creation.
		var key := str(pane.mesh.get_instance_id()) + ":" + str(pane.layers) + ":" + str(pane.material_override)
		if not groups.has(key):
			groups[key] = []
		groups[key].append(pane)
	var before := 0
	var after := 0
	var group_number := 0
	for items: Array in groups.values():
		if items.size() < 2:
			continue
		var first := items[0] as MeshInstance3D
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = first.mesh
		batch.instance_count = items.size()
		for i in range(items.size()):
			var original := items[i] as MeshInstance3D
			batch.set_instance_transform(i, original.transform)
		var view := MultiMeshInstance3D.new()
		view.name = "RemoteExistingPanePair%d" % group_number
		group_number += 1
		view.multimesh = batch
		view.layers = first.layers
		view.cast_shadow = first.cast_shadow
		view.gi_mode = first.gi_mode
		view.material_override = first.material_override
		view.visible = false
		panes.add_child(view)
		_pane_records.append({"view": view, "panes": items.duplicate()})
		before += items.size()
		after += 1
	return Vector2i(before, after)


func set_optimized(active: bool) -> void:
	if not _initialized or active == _optimized:
		return
	_optimized = active
	for record in _records:
		var visual := record["node"] as MeshInstance3D
		if not is_instance_valid(visual):
			continue
		var replacement := record["replacement"] as ArrayMesh
		var original := record["mesh"] as ArrayMesh
		var wanted := replacement if active and replacement else original
		if visual.mesh != wanted:
			visual.mesh = wanted
			for i in range(record["overrides"].size()):
				visual.set_surface_override_material(i, record["overrides"][i])
		# A constant policy, never a scripted visibility toggle. The four
		# Southern towers are >59m from the entire playable support union;
		# the existing moon's shadow ray points to -Z, away from players.
		visual.lod_bias = minf(float(record["bias"]), ADAPTIVE_BIAS) if active else float(record["bias"])
		visual.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if active and record["fixed"] else record["shadow"]
	for entry in _pane_records:
		var view := entry["view"] as MultiMeshInstance3D
		if not is_instance_valid(view):
			continue
		view.visible = active
		for node: Node3D in entry["panes"]:
			if is_instance_valid(node):
				node.visible = not active


func report() -> Dictionary:
	var result := _statistics.duplicate(true)
	result["optimized"] = _optimized
	return result
