extends SceneTree
## Offline source-to-bake pipeline for the static chapel, yard, roof and sauna.
## No production output is ever overwritten. See docs/AUDIT_BAKE_EXPORT.md.

const YARD_SOURCE := "res://scenes/environment/outdoor_environment.gd"
const CHAPEL_SOURCE := "res://scenes/environment/world_dressing.gd"
const ROOF_SOURCE := "res://scenes/church/roof_timber_art.gd"
const SAUNA_SOURCE := "res://scenes/yard/sauna.tscn"
const APERTURE := preload("res://tools/sauna_aperture_bake.gd")
const STATIC_PREFIX := "scenes/environment/static_world/"
const ROOF_PREFIX := "scenes/church/roof_timber_baked/"
const SAUNA_PREFIX := "scenes/yard/sauna_window_baked/"
const YARD_NAME := "Winter yard and forest"
const ROOF_OUTPUTS := {
	"Ladder/Timber": "roof_ladder",
	"Gate/BarLow": "roof_gate_bar",
	"Walk/BeamA/Mesh": "roof_beam_a",
	"Walk/BeamB/Mesh": "roof_beam_b",
	"Walk/CrossFooting/Mesh": "roof_cross_footing",
	"Walk/Supports": "roof_supports",
}

var _out: String
var _failures := 0
var _written := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	# Refuse to write to the checkout. The specified empty staging directory
	# is on the filesystem, not a res:// or user:// game location.
	if args.size() != 1 or not args[0].begins_with("/") or args[0].contains("://"):
		push_error("Pass one absolute, empty staging directory after --.")
		quit(2)
		return
	_out = args[0].simplify_path().trim_suffix("/")
	var project := ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/")
	if _out.is_empty() or _out == project or _out.begins_with(project + "/"):
		push_error("Use an external staging directory, not the project.")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(_out) != OK or not DirAccess.get_files_at(_out).is_empty() or not DirAccess.get_directories_at(_out).is_empty():
		push_error("Staging directory must be writable and empty: " + _out)
		quit(2)
		return
	for prefix in [STATIC_PREFIX, ROOF_PREFIX, SAUNA_PREFIX]:
		if DirAccess.make_dir_recursive_absolute(_out.path_join(prefix)) != OK:
			push_error("Can't create staging subdirectory: " + prefix)
			quit(2)
			return
	_bake_dressing()
	_bake_roof()
	await _bake_sauna()
	_check(_written == 11, "Incomplete bake: %s of 11 expected outputs" % _written)
	print("AUDIT_BAKE_RESULT written=", _written, " failures=", _failures, " output=", _out)
	quit(int(_failures > 0))


func _check(condition: bool, message: String) -> bool:
	if not condition:
		_failures += 1
		push_error(message)
	return condition


func _save(resource: Resource, relative_path: String) -> void:
	if not _check(resource != null, "Missing bake: " + relative_path):
		return
	var result := ResourceSaver.save(resource, _out.path_join(relative_path), ResourceSaver.FLAG_COMPRESS)
	if _check(result == OK, "Save error %s: %s" % [result, relative_path]):
		_written += 1


func _bake_dressing() -> void:
	var yard: Node3D = load(YARD_SOURCE).new()
	yard.name = YARD_NAME
	yard.capture_bake_transforms = true
	root.add_child(yard)
	root.remove_child(yard)
	_pack_dressing(yard, "winter_yard_baked", false)
	yard.free()

	var chapel: Node3D = load(CHAPEL_SOURCE).new()
	chapel.name = "Dressing"
	chapel.capture_bake_transforms = true
	chapel._materials()
	for section in [["Exterior stone", &"_walls"], ["Sanctuary", &"_sanctuary"], ["Grounded nave details", &"_nave"], ["Well", &"_well"], ["Garden", &"_garden"]]:
		chapel._section(section[0])
		chapel.call(section[1])
	chapel._flush()
	var collider := chapel.get_node_or_null(^"Well/Well collider")
	if _check(collider != null and collider.is_in_group(&"finale_well"), "Missing authored well collider"):
		collider.remove_from_group(&"finale_well")
		collider.add_to_group(&"finale_well", true)
	_pack_dressing(chapel, "chapel_dressing_baked", true)
	chapel.free()


func _pack_dressing(asset: Node3D, label: String, includes_yard: bool) -> void:
	var buffers: Dictionary = {}
	var instance_count := 0
	for batch: MultiMeshInstance3D in asset.find_children("*", "MultiMeshInstance3D", true, false):
		var mm := batch.multimesh
		var transforms: Array = mm.get_meta(&"bake_transforms", [])
		if not _check(transforms.size() == mm.instance_count and not transforms.is_empty(), "Missing exact instance transforms in " + String(asset.get_path_to(batch))):
			return
		var key := "bake_%03d" % buffers.size()
		var data := PackedFloat32Array()
		for tf: Transform3D in transforms:
			# Godot's MultiMesh layout is three rows of basis + translation.
			data.append_array(PackedFloat32Array([
				tf.basis.x.x, tf.basis.y.x, tf.basis.z.x, tf.origin.x,
				tf.basis.x.y, tf.basis.y.y, tf.basis.z.y, tf.origin.y,
				tf.basis.x.z, tf.basis.y.z, tf.basis.z.z, tf.origin.z,
			]))
		buffers[key] = "buffer = " + var_to_str(data)
		mm.remove_meta(&"bake_transforms")
		mm.resource_name = key
		instance_count += mm.instance_count
	asset.set_script(null)
	_flatten_and_own(asset, asset)
	var packed := PackedScene.new()
	var path := _out.path_join(STATIC_PREFIX + label + ".tscn")
	if not _check(packed.pack(asset) == OK and ResourceSaver.save(packed, path) == OK, "Could not pack " + label):
		return
	if _inject_dressing_fields(path, label, buffers, includes_yard):
		_written += 1
		print("DRESSING_BAKE ", label, " batches=", buffers.size(), " instances=", instance_count)


func _flatten_and_own(container: Node, node: Node) -> void:
	for child: Node in node.get_children():
		# The generated chapel uses flattened GLB descendants. Saving an
		# instance as well would reinstantiate those same descendants in game.
		child.scene_file_path = ""
		child.owner = container
		_flatten_and_own(container, child)


func _inject_dressing_fields(path: String, label: String, buffers: Dictionary, includes_yard: bool) -> bool:
	# The dummy backend can't return multimesh.buffer for ResourceSaver, so
	# fill the normal scene property from the actual source transforms.
	var source := FileAccess.get_file_as_string(path)
	var lines := source.split("\n")
	var output := PackedStringArray()
	var pending := ""
	var seen: Dictionary = {}
	var have_root := false
	var marker_prefix := 'resource_name = "bake_'
	for i in lines.size():
		var line := lines[i]
		if i == 0:
			output.append(line)
			output.append("")
			output.append('[ext_resource type="Script" path="res://' + STATIC_PREFIX + label + '.gd" id="baked_controller"]')
			if includes_yard:
				output.append('[ext_resource type="PackedScene" path="res://' + STATIC_PREFIX + 'winter_yard_baked.tscn" id="baked_outdoor"]')
			continue
		if line.begins_with(marker_prefix):
			pending = line.get_slice('"', 1)
			if not _check(buffers.has(pending) and not seen.has(pending), "Invalid buffer marker in " + label + ": " + pending):
				return false
			seen[pending] = true
			continue
		if not pending.is_empty():
			if line.begins_with("buffer = "):
				continue
			if line.is_empty() or line.begins_with("["):
				output.append(buffers[pending])
				pending = ""
		output.append(line)
		if not have_root and line.begins_with("[node "):
			output.append('script = ExtResource("baked_controller")')
			have_root = true
	if not _check(have_root and seen.size() == buffers.size() and pending.is_empty(), "Scene structure changed for " + label):
		return false
	if includes_yard:
		output.append('[node name="' + YARD_NAME + '" parent="." instance=ExtResource("baked_outdoor")]')
		output.append("")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "Can't update staging scene " + label):
		return false
	file.store_string("\n".join(output))
	return _check(file.get_error() == OK, "Write error for " + label)


func _bake_roof() -> void:
	# The timber authoring script consumes these relative mesh paths. A
	# minimal fixture lets us build even if the previous output is absent.
	var fixture := Node3D.new()
	for path: String in ROOF_OUTPUTS:
		_mesh_slot(fixture, path)
	_mesh_slot(fixture, "Gate/BarHigh")
	var art: Node3D = load(ROOF_SOURCE).new()
	fixture.add_child(art)
	art._ready()
	for path: String in ROOF_OUTPUTS:
		var mesh := (fixture.get_node(path) as MeshInstance3D).mesh as ArrayMesh
		_save(mesh, ROOF_PREFIX + ROOF_OUTPUTS[path] + ".res")
		if mesh != null:
			print("ROOF_BAKE ", path, " surfaces=", mesh.get_surface_count(), " face_vertices=", mesh.get_faces().size())
	var authored_bearings := []
	for bearing: StaticBody3D in art.get_children():
		var box := (bearing.get_child(0) as CollisionShape3D).shape as BoxShape3D
		var mesh := (bearing.get_child(1) as MeshInstance3D).mesh as BoxMesh
		authored_bearings.append({
			"name": String(bearing.name), "position": var_to_str(bearing.position),
			"size": var_to_str(box.size), "material": mesh.material.resource_path
		})
	print("ROOF_BEARINGS ", JSON.stringify(authored_bearings))
	fixture.free()


func _mesh_slot(fixture: Node3D, path: String) -> void:
	var parts := path.split("/")
	var parent := fixture
	for i in parts.size() - 1:
		var child := parent.get_node_or_null(NodePath(parts[i])) as Node3D
		if child == null:
			child = Node3D.new()
			child.name = parts[i]
			parent.add_child(child)
		parent = child
	var mesh := MeshInstance3D.new()
	mesh.name = parts[-1]
	parent.add_child(mesh)


func _bake_sauna() -> void:
	# Clone only authoring geometry, not gameplay actors, triggers or audio.
	var source: Node = load(SAUNA_SOURCE).instantiate()
	var shell := Node3D.new()
	var interior := Node3D.new()
	interior.name = "Interior"
	shell.add_child(interior)
	for path in [^"WallBack", ^"FrostedPane", ^"Interior/WashWallRear"]:
		var original := source.get_node(path)
		var parent := interior if path.get_name_count() == 2 else shell
		parent.add_child(original.duplicate())
	source.free()
	root.add_child(shell)
	var wall := shell.get_node(^"WallBack") as CSGBox3D
	var pane := shell.get_node(^"FrostedPane") as CSGBox3D
	var tile := shell.get_node(^"Interior/WashWallRear/wall_grime") as MeshInstance3D
	APERTURE.cut_wall(shell, wall, pane)
	await process_frame
	await process_frame
	var baked := wall.bake_static_mesh()
	var collision := wall.bake_collision_shape()
	var clipped_tile := APERTURE.clip_tile(shell, tile, APERTURE.rect(pane))
	if _check(baked != null and collision != null and clipped_tile != null, "Sauna mesh, collision or tiled aperture is missing"):
		for surface in baked.get_surface_count():
			# In game, restore current wall material + its instance uniform.
			baked.surface_set_material(surface, null)
		_save(baked, SAUNA_PREFIX + "sauna_window_rear_wall.res")
		_save(collision, SAUNA_PREFIX + "sauna_window_rear_collision.res")
		_save(clipped_tile, SAUNA_PREFIX + "sauna_window_tile0.res")
		print("SAUNA_BAKE plank_vertices=", baked.get_faces().size(), " collision_vertices=", collision.get_faces().size(), " tile_vertices=", clipped_tile.get_faces().size())
	shell.free()
