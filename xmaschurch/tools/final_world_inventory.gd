extends "res://tools/material_basis_audit.gd"
## Emits the existing engine inventory plus explicit projection, import and texture channel metadata.

var emitted_material_spec := {}
var emitted_texture_spec := {}


func _mat(mat: Material) -> String:
	var id := super._mat(mat)
	if id.is_empty() or emitted_material_spec.has(id):
		return id
	emitted_material_spec[id] = true
	var extra := {"t": "mat_spec", "id": id, "projection": "uv", "roughness": -1.0, "metallic": -1.0}
	if mat is BaseMaterial3D:
		extra["projection"] = "triplanar" if mat.uv1_triplanar else "uv"
		extra["roughness"] = mat.roughness
		extra["metallic"] = mat.metallic
		extra["emissive"] = mat.emission_enabled
		extra["occlusion"] = mat.ao_enabled
		extra["detail_uses_uv2"] = mat.detail_uv_layer == BaseMaterial3D.DETAIL_UV_2
	if mat is ShaderMaterial and mat.shader:
		match mat.shader.resource_path.get_file():
			"metric_finish_relief.gdshader":
				extra["projection"] = "metric_triplanar"
				extra["direct_normal_samplers"] = ["relief_map"]
			"yard_surface_finish.gdshader":
				extra["projection"] = "world_metric_triplanar"
				extra["direct_normal_samplers"] = ["relief_map"]
			"yard_atlas_finish.gdshader":
				extra["projection"] = "uv"
				extra["direct_normal_samplers"] = ["relief_map"]
			"yard_paths.gdshader":
				extra["projection"] = "world_ground_plane"
				extra["direct_normal_samplers"] = ["relief"]
			"porch_slush.gdshader":
				extra["projection"] = "planar_top"
				extra["direct_normal_samplers"] = ["relief_map"]
			"cabin_opaque_relief.gdshader":
				extra["projection"] = "uv_derivative_with_degenerate_guard"
				extra["direct_normal_samplers"] = ["cabin_normal"]
			"cabin_door_relief.gdshader":
				extra["projection"] = "uv_atlas_and_local_plane"
				extra["direct_normal_samplers"] = ["authored_relief", "wood_relief"]
	_write(extra)
	return id


func _tex(tex: Texture2D) -> String:
	var id := super._tex(tex)
	if id.is_empty() or emitted_texture_spec.has(id):
		return id
	emitted_texture_spec[id] = true
	var path := tex.resource_path
	var row := {"t": "texture_spec", "id": id, "import_is_normal": false, "mips": false, "flipped_green": false}
	if path.begins_with("res://") and not path.contains("::"):
		var cfg := ConfigFile.new()
		if cfg.load(path + ".import") == OK:
			row["import_is_normal"] = cfg.get_value("params", "compress/normal_map", 0) == 1
			row["mips"] = cfg.get_value("params", "mipmaps/generate", false)
			row["flipped_green"] = cfg.get_value("params", "process/normal_map_invert_y", false)
	_write(row)
	return id


func _start(args: PackedStringArray) -> void:
	GameState.reset_game()
	GameState.day = args[1].to_int()
	GameState.phase = args[2].to_int()
	GameState.has_entered_church = GameState.day > 0
	GameState.skip_day_spawn = true
	# Real pending tasks, not the default reset_game() dictionary from day 0.
	GameState._load_tasks_for_day(GameState.day)
	world = load("res://main.tscn").instantiate()
	add_child(world)
	for i in 8:
		await get_tree().process_frame
	var roots := ["res://main.tscn"]
	if args.size() >= 4 and args[3] != "-":
		roots.append(args[3])
		var extra: PackedScene = load(args[3])
		var stage := extra.instantiate()
		stage.name = "QAExtraScene"
		add_child(stage)
		for i in 8:
			await get_tree().process_frame
		_walk(stage)
	_walk(world)
	for from_res: String in roots:
		_scan_resources(from_res)
	_write({"t": "environment", "godot": Engine.get_version_info().string,
		"display": DisplayServer.get_name(), "day": GameState.day, "phase": GameState.phase})
	out.close()
	get_tree().quit()
