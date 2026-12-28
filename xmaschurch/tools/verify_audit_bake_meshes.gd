extends SceneTree
## Compare the staged PR17/18 binary meshes and collision against the
## live resources. Material values are data, not a rendered image.
const ROOF := "scenes/church/roof_timber_baked/"
const SAUNA := "scenes/yard/sauna_window_baked/"
const MESH_PATHS := [
	ROOF + "roof_ladder.res", ROOF + "roof_gate_bar.res",
	ROOF + "roof_beam_a.res", ROOF + "roof_beam_b.res",
	ROOF + "roof_cross_footing.res", ROOF + "roof_supports.res",
	SAUNA + "sauna_window_rear_wall.res", SAUNA + "sauna_window_tile0.res",
]
const COLLISION := SAUNA + "sauna_window_rear_collision.res"

var _failed := 0


func _initialize() -> void:
	call_deferred("_run")


func _require(condition: bool, label: String) -> void:
	if not condition:
		push_error(label)
		_failed += 1


func _equivalent(left: Variant, right: Variant) -> bool:
	if typeof(left) != typeof(right):
		return false
	if left is Resource and right is Resource:
		if is_same(left, right):
			return true
		if left.get_class() != right.get_class():
			return false
		# External textures/materials keep their identity after reloading.
		if left.resource_path.begins_with("res://") and not left.resource_path.contains("::"):
			return left.resource_path == right.resource_path
		var right_properties: Dictionary = {}
		for property in right.get_property_list():
			if property.usage & PROPERTY_USAGE_STORAGE:
				right_properties[property.name] = true
		for property in left.get_property_list():
			if (property.usage & PROPERTY_USAGE_STORAGE) == 0 or property.name in [&"resource_path", &"resource_scene_unique_id", &"script"]:
				continue
			if not right_properties.has(property.name) or not _equivalent(left.get(property.name), right.get(property.name)):
				return false
		return true
	if left is Array and right is Array:
		if left.size() != right.size():
			return false
		for i in left.size():
			if not _equivalent(left[i], right[i]):
				return false
		return true
	if left is Dictionary and right is Dictionary:
		if left.size() != right.size():
			return false
		for key in left:
			if not right.has(key) or not _equivalent(left[key], right[key]):
				return false
		return true
	return left == right


func _compare_bearings() -> void:
	var route: Node3D = load("res://scenes/church/roof_route.tscn").instantiate()
	var live := route.get_node(^"RoofTimberArt")
	var regenerated: Node3D = load("res://scenes/church/roof_timber_art.gd").new()
	regenerated.call("_draw_ladder_feet")
	_require(live.get_child_count() == regenerated.get_child_count(), "Roof bearing count changed")
	for source: StaticBody3D in regenerated.get_children():
		var stored := live.get_node_or_null(NodePath(source.name)) as StaticBody3D
		if stored == null:
			_require(false, "Missing roof bearing: " + String(source.name))
			continue
		var shape := (source.get_child(0) as CollisionShape3D).shape as BoxShape3D
		var stored_shape := (stored.get_child(0) as CollisionShape3D).shape as BoxShape3D
		var mesh := (source.get_child(1) as MeshInstance3D).mesh as BoxMesh
		var stored_mesh := (stored.get_child(1) as MeshInstance3D).mesh as BoxMesh
		_require(source.transform.is_equal_approx(stored.transform), "Roof bearing transform changed: " + String(source.name))
		_require(shape.size == stored_shape.size, "Roof bearing collision size changed: " + String(source.name))
		_require(mesh.size == stored_mesh.size and _equivalent(mesh.material, stored_mesh.material), "Roof bearing mesh/material changed: " + String(source.name))
	_require(route.get_node(^"Gate/BarLow").mesh == route.get_node(^"Gate/BarHigh").mesh, "Gate no longer reuses identical bars")
	print("ROOF_BEARING_COMPARE count=", regenerated.get_child_count())
	regenerated.free()
	route.free()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].begins_with("/"):
		push_error("Pass the absolute staging directory after --")
		quit(2)
		return
	var staging := args[0]
	var surfaces := 0
	var face_vertices := 0
	for path: String in MESH_PATHS:
		var live := load("res://" + path) as ArrayMesh
		var staged := load(staging.path_join(path)) as ArrayMesh
		if live == null or staged == null:
			_require(false, "Missing mesh: " + path)
			continue
		_require(live.get_aabb() == staged.get_aabb(), "AABB changed: " + path)
		_require(live.get_faces() == staged.get_faces(), "Ordered faces changed: " + path)
		_require(live.get_surface_count() == staged.get_surface_count(), "Surface count changed: " + path)
		for index in mini(live.get_surface_count(), staged.get_surface_count()):
			surfaces += 1
			var label := "%s surface %s" % [path, index]
			_require(live.surface_get_primitive_type(index) == staged.surface_get_primitive_type(index), "Primitive changed: " + label)
			_require(live.surface_get_arrays(index) == staged.surface_get_arrays(index), "Vertices/normals/tangents/UVs/indices changed: " + label)
			_require(_equivalent(live.surface_get_material(index), staged.surface_get_material(index)), "Material changed: " + label)
		var count := live.get_faces().size()
		face_vertices += count
		print("MESH_COMPARE ", path.get_file(), " exact_face_vertices=", count)
	var live_collision := load("res://" + COLLISION) as ConcavePolygonShape3D
	var staged_collision := load(staging.path_join(COLLISION)) as ConcavePolygonShape3D
	if live_collision == null or staged_collision == null:
		_require(false, "Sauna collision missing")
	else:
		_require(live_collision.get_faces() == staged_collision.get_faces(), "Sauna ordered collision faces changed")
		_require(live_collision.backface_collision == staged_collision.backface_collision, "Sauna collision backface rule changed")
	_compare_bearings()
	print("MESH_BAKE_COMPARE meshes=", MESH_PATHS.size(), " surfaces=", surfaces, " face_vertices=", face_vertices, " failures=", _failed)
	quit(int(_failed > 0))
