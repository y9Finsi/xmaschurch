extends SceneTree

## Build a ReliefLibrary (*.res) from a pack_character_rig.py manifest.json.
## Usage: godot --headless --path . --script tools/build_relief_library.gd -- res://assets/.../manifest.json
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Pass manifest.json res:// path after --")
		quit(1)
		return
	var manifest_path := args[0]
	var raw := FileAccess.get_file_as_string(manifest_path)
	var data = JSON.parse_string(raw)
	if not data is Dictionary:
		push_error("Invalid manifest: " + manifest_path)
		quit(1)
		return
	var library := preload("res://addons/sprite_rig/live/relief_library.gd").new()
	var fields: Dictionary = data.get("fields", {})
	for key in fields:
		var entry: Dictionary = fields[key]
		var fpath: String = entry["field_path"]
		var abs_path := ProjectSettings.globalize_path(fpath)
		var img := Image.load_from_file(abs_path)
		if img == null or img.is_empty():
			push_warning("Could not load field image: " + fpath)
			continue
		var tex := ImageTexture.create_from_image(img)
		var b: Array = entry["bounds"]
		library.fields[key] = tex
		library.bounds[key] = Vector4(float(b[0]), float(b[1]), float(b[2]), float(b[3]))
	var out_res: String = data["fields_out"]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_res.get_base_dir()))
	var err := ResourceSaver.save(library, out_res, ResourceSaver.FLAG_COMPRESS)
	print("Saved ReliefLibrary %s (%d fields) err=%d" % [out_res, library.fields.size(), err])
	quit(err)
