extends "res://tools/final_world_inventory.gd"

func _start(args: PackedStringArray) -> void:
	GameState.reset_game()
	GameState.day = args[1].to_int()
	GameState.phase = args[2].to_int()
	GameState.has_entered_church = GameState.day > 0
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(GameState.day)
	var path := args[3] if args.size() > 3 else "res://main.tscn"
	var packed := load(path) as PackedScene
	if not packed:
		_write({"t":"failure","p":path})
		get_tree().quit(4)
		return
	world = packed.instantiate()
	if args.size() > 4 and "debug_start" in world:
		world.debug_start = args[4].to_int()
	add_child(world)
	for i in range(25):
		await get_tree().process_frame
	await get_tree().create_timer(.48).timeout
	_walk(world)
	_scan_resources(path)
	_write({"t":"environment","version":Engine.get_version_info().string,"display":DisplayServer.get_name(),"day":GameState.day,"phase":GameState.phase,"scene":path,"debug_start":args[4] if args.size()>4 else ""})
	out.close()
	get_tree().quit()

func _walk(node: Node) -> void:
	if node is Light3D:
		var light := node as Light3D
		var range_m := -1.0
		var cone_angle := -1.0
		var attenuation := -1.0
		if light is SpotLight3D:
			range_m = light.spot_range
			cone_angle = light.spot_angle
			attenuation = light.spot_attenuation
		elif light is OmniLight3D:
			range_m = light.omni_range
			attenuation = light.omni_attenuation
		_write({"t":"light","p":str(light.get_path()),"class":light.get_class(),"vis":light.is_visible_in_tree() and light.light_energy>.00001,
			"xyz":_xyz(light.global_position),"aim":_xyz(-light.global_basis.z.normalized()),"srgb":light.light_color.to_html(false),
			"energy":light.light_energy,"size":light.light_size,"range_m":range_m,"cone_angle":cone_angle,"attenuation":attenuation,
			"shadow":light.shadow_enabled,"mask":light.light_cull_mask,"volumetric_fog_energy":light.light_volumetric_fog_energy,
			"projector":_rid(light.light_projector) if light.light_projector else "","groups":light.get_groups()})
	elif node is Camera3D and node.environment:
		_env(node, node.environment)
	elif node is WorldEnvironment and node.environment:
		_env(node, node.environment)
	elif node is FogVolume:
		_write({"t":"fog_volume","p":str(node.get_path()),"xyz":_xyz(node.global_position),"size":_xyz(node.size),"vis":node.is_visible_in_tree(),"shape":node.shape})
	super._walk(node)

func _xyz(v: Vector3) -> Array:
	return [snappedf(v.x,.001),snappedf(v.y,.001),snappedf(v.z,.001)]

func _env(node: Node, e: Environment) -> void:
	_write({"t":"grade","p":str(node.get_path()),"resource":_rid(e),"exposure":e.tonemap_exposure,
		"tonemapper":e.tonemap_mode,"adjustment":e.adjustment_enabled,"lut":_rid(e.adjustment_color_correction) if e.adjustment_color_correction else "",
		"fog":e.fog_enabled,"fog_density":e.fog_density,"fog_color":e.fog_light_color.to_html(false),"volumetric":e.volumetric_fog_enabled,
		"volumetric_density":e.volumetric_fog_density,"glow":e.glow_enabled,"glow_intensity":e.glow_intensity,
		"ambient_energy":e.ambient_light_energy,"ambient_color":e.ambient_light_color.to_html(false),"ssr":e.ssr_enabled})
