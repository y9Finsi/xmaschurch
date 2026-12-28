extends SceneTree
## Exercise the same Day 0 guard and Day 1 kitchen/water scenes used in gameplay.
## Headless: Godot --headless --path . --fixed-fps 60 --script tools/qa_articulated_cook_watchman.gd
## Native proof is opt in: pass -- --capture with the normal renderer and an isolated HOME.

const Probe := preload("res://tools/tape_mcp_probe.gd")
var _mcp := Probe.new()
var _checks := 0
var _failures := 0
var _camera: Camera3D
var _lights: Array[Light3D] = []
var _capture := OS.get_cmdline_user_args().has("--capture")


func _initialize() -> void:
	_run.call_deferred()


func _assert(check: bool, label: String) -> void:
	_checks += 1
	if check:
		print("PASS ", label)
	else:
		_failures += 1
		push_error("FAIL " + label)


func _frames(count: int) -> void:
	for _i in range(count):
		await process_frame


func _front(subject: Node3D, y: float, distance: float, yaw: float = 0.0) -> void:
	var target := subject.global_position + Vector3.UP * y
	_camera.global_position = target + Vector3(0, .04, distance).rotated(Vector3.UP, yaw)
	_camera.look_at(target)
	for lamp in _lights:
		lamp.global_position = target


func _snapshot(name: String) -> void:
	if not _capture:
		return
	await _frames(8)
	var image: Image = await _mcp.screenshot()
	_assert(image != null and not image.is_empty() and image.save_png("user://%s.png" % name) == OK, "native frame: " + name)


func _rig(actor: SpriteRig3D, count: int, expected: Vector2i) -> void:
	var mat := actor._mesh.material_override as ShaderMaterial
	_assert(mat != null and mat.shader == SpriteRig3D.LIVE_FINISH, "%s shared LIVE_FINISH" % actor.name)
	var response: Vector4 = mat.get_shader_parameter("pigment_response")
	_assert(response.x > 0. and response.z <= 1., "%s bounded pigment response" % actor.name)
	var actual := actor._viewport.size
	var active := actor._active_render_scale
	var source := actor.rig_def.canvas_size
	var aspect_ok := absf(float(actual.x)/actual.y-float(source.x)/source.y)<.007
	var budget: float = SpriteRig3D.PAINT_MAX_PIXELS if actor.adaptive_paint_resolution else expected.x*expected.y
	_assert(actual.x>=expected.x and actual.y>=expected.y and aspect_ok and active<=1.0 and actual.x*actual.y<=budget+float(actual.x+actual.y), "%s adaptive render budget %s (floor %s)" % [actor.name,str(actual),str(expected)])
	_assert(actor._layers != null and actor._layers.sync_with_source and actor.motion_profile.paint_fps == 24, "%s MovingNormals sync at 24 Hz" % actor.name)
	_assert(actor._layers.proxies.size() == count and actor.motion_profile.layer_fields.fields.size() == count, "%s %d SDF/art layers" % [actor.name, count])
	_assert(mat.get_shader_parameter("use_surface_masks") == true, "%s surface masks" % actor.name)
	_assert(mat.get_shader_parameter("use_stack") == true, "%s attached layer normal stack" % actor.name)
	_assert(is_equal_approx(actor.motion_profile.relief,1.44) and is_equal_approx(actor.motion_profile.rim,1.44) and is_equal_approx(actor.motion_profile.highlights,1.44), "%s exact unified relief rim highlight values" % actor.name)
	for layer in actor.rig_def.layers:
		if layer.texture_path.is_empty():
			continue
		var spr := actor._rig._bones[layer.key].get_node("Sprite") as Sprite2D
		var canvas := spr.texture as CanvasTexture
		var diffuse := canvas.diffuse_texture if canvas else spr.texture
		_assert(diffuse != null and not layer.packed_texture_path.is_empty() and diffuse.resource_path == layer.packed_texture_path, "%s %s uses packed art" % [actor.name,layer.key])
		_assert(layer.content_offset.x >= 0.0 and layer.content_offset.y >= 0.0 and layer.content_size.x > 0.0 and layer.content_size.y > 0.0, "%s %s registered canvas" % [actor.name,layer.key])
		var uv := layer.canvas_uv_rect(Vector2(actor.rig_def.canvas_size))
		_assert(uv.x >= 0.0 and uv.y >= 0.0 and uv.z <= 1.0 and uv.w <= 1.0 and uv.z > uv.x and uv.w > uv.y, "%s %s bounded packed UV" % [actor.name,layer.key])
		_assert(canvas and canvas.normal_texture and canvas.normal_texture.resource_path == layer.packed_normal_path, "%s %s packed normal" % [actor.name,layer.key])


func _run() -> void:
	_camera = Camera3D.new()
	root.add_child(_camera)
	_camera.current = true
	_camera.fov = 43
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.105,.11,.14)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.58,.61,.68)
	env.environment.ambient_light_energy = .66
	root.add_child(env)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-26, -28, 0)
	key.light_color = Color(1.0,.90,.76)
	key.light_energy = .86
	root.add_child(key)
	_lights.append(key)
	_assert(await _mcp.open(_camera), "authenticated this test session's Runtime MCP")

	var guard := load("res://scenes/characters/watchman/watchman.tscn").instantiate() as StaticBody3D
	root.add_child(guard)
	var figure := guard.get_node("Figure") as SpriteRig3D
	_front(figure,1.00,2.95)
	await _frames(9)
	_rig(figure,5,Vector2i(464,542))
	_assert(not (await _mcp.read_node(figure)).is_empty(), "Runtime MCP reads actual Day 0 Watchman Figure")
	var material: ShaderMaterial = guard.get_node("Figure").material_override
	_assert(material == figure._live_material and material.get_shader_parameter("articulated_accessory") == 2, "Day 0 Figure.material_override contract")
	_assert(guard.get_node("Body").shape is CapsuleShape3D, "Day 0 collision retained")
	_assert(is_equal_approx(float(material.get_shader_parameter("accessory_metallic")), .18), "guard's authored lantern metal")
	var head := figure._rig._bones["head"] as Node2D
	var arm := figure._rig._bones["arm_left"] as Node2D
	var tip := figure._rig._bones["staff"] as Node2D
	var prior := head.position.y
	var prior_arm := arm.rotation
	var prior_staff := tip.position
	var world_lamp := guard.get_node("Lantern") as OmniLight3D
	var prior_light := world_lamp.position
	_assert(is_equal_approx(world_lamp.light_energy / 1.95, float(material.get_shader_parameter("lantern_pulse"))), "3D lantern and painted emissive share flicker")
	await _snapshot("watchman_idle")
	# Same node+parameter operation used by Day 0's actual meeting tween.
	material.set_shader_parameter("nod", 1.0)
	await _frames(4)
	_assert(head.position.y > prior + 19.0, "Day 0 nod drives the real head bone")
	_assert(guard.get_node("Figure").material_override == material, "Day 0 tween retains the same material")
	await _snapshot("watchman_bowed")
	await _frames(61)
	_assert(absf(arm.rotation - prior_arm) > .001, "lantern sleeve animates independently")
	_assert(tip.position.is_equal_approx(prior_staff), "staff remains planted")
	_assert(world_lamp.position.distance_to(prior_light) > .004, "world light tracks the painted arm")
	_assert(is_equal_approx(world_lamp.light_energy / 1.95, float(material.get_shader_parameter("lantern_pulse"))), "animated lamp pulse remains in sync")
	material.set_shader_parameter("nod", 0.0)
	await _frames(4)
	_assert(absf(head.position.y - prior) < .02, "returned from scripted bow")
	_front(figure,1.0,2.95,1.14)
	await _frames(6)
	_assert(world_lamp.position.distance_to(prior_light) > .30, "lamp follows a 65 degree player orbit")
	await _snapshot("watchman_side")
	guard.hide()
	await _frames(2)
	_assert(not figure._rig.is_processing() and figure._layers.render_target_update_mode == SubViewport.UPDATE_DISABLED, "hidden guard stops both painted passes")
	guard.queue_free()
	await _frames(2)

	var art = load("res://scenes/events/day_01/art/day1_morning_art.tscn").instantiate()
	root.add_child(art)
	var rear := art.get_node("Cook/Rear") as Node3D
	var cook := art.get_node("Cook/Portrait") as SpriteRig3D
	_front(art.get_node("Cook"),.88,2.75,.28)
	await _frames(4)
	_assert(rear.is_visible_in_tree() and not cook.is_visible_in_tree(), "Day 1 starts with original rear artwork")
	_assert(rear.get_node("Sprite").texture.resource_path.ends_with("cook_rear_albedo.png"), "original painterly back is unchanged")
	var rear_rig := rear.get_node("Sprite") as SpriteRig3D
	_rig(rear_rig,7,Vector2i(346,920))
	var rear_arm := rear_rig._rig._bones["arm_right"] as Node2D
	var rear_angle := rear_arm.rotation
	await _frames(8)
	_assert(absf(rear_arm.rotation-rear_angle)>.001, "rear cooking uses a real animated arm")
	_assert(not (await _mcp.read_node(rear_rig)).is_empty(), "Runtime MCP reads actual articulated Day 1 rear")
	_assert(cook._layers.render_target_update_mode == SubViewport.UPDATE_DISABLED, "portrait has zero normal updates behind rear")
	await _snapshot("cook_rear")
	art.call("turn_cook")
	await _frames(23)
	_assert(cook.is_visible_in_tree() and not rear.is_visible_in_tree(), "Day 1 actual turn transitions rear to rig")
	_assert(rear_rig._layers.render_target_update_mode == SubViewport.UPDATE_DISABLED and not rear_rig._rig.is_processing(), "rear stops both paint passes after shoulder turn")
	var cook_mat := cook._mesh.material_override as ShaderMaterial
	_assert(cook.billboard_mode == 2 and cook_mat.shader == SpriteRig3D.LIVE_FINISH and int(cook_mat.get_shader_parameter("facing_mode")) == 2, "shared paint remains active during fixed shoulder turn")
	await _frames(25)
	_assert(cook.billboard_mode == 0, "Day 1 turn finishes back in fixed-Y face")
	_rig(cook,7,Vector2i(352,838))
	_assert(not (await _mcp.read_node(cook)).is_empty(), "Runtime MCP reads active Day 1 kitchen portrait")
	_assert(int(cook_mat.get_shader_parameter("articulated_accessory")) == 1 and is_equal_approx(float(cook_mat.get_shader_parameter("accessory_metallic")), .23), "original cross metal")
	await _snapshot("cook_front")
	var hands := cook._rig._bones["hands"] as Node2D
	var feet := cook._rig._bones["legs"] as Node2D
	var base_hands := hands.position
	var planted := feet.global_position
	await _frames(91)
	_assert(hands.position.distance_to(base_hands) > 5.0, "actual greeting shifts clasped hand group")
	_assert(feet.global_position.is_equal_approx(planted), "both shoes remain planted")
	var cross_inverse: Vector3 = cook_mat.get_shader_parameter("accessory_inverse_x")
	_assert(cross_inverse.is_finite() and absf(cross_inverse.z) < .04, "cross mask tracks torso transform")
	await _snapshot("cook_greeting")
	art.queue_free()
	await _frames(2)

	var water := load("res://scenes/events/day_01/art/day1_water_art.tscn").instantiate() as Node3D
	root.add_child(water)
	var water_cook := water.get_node("Cook/Portrait") as SpriteRig3D
	_assert(not water_cook.is_visible_in_tree() and not water_cook._rig.is_processing(), "Day 1 water variant starts hidden")
	water.show()
	water.get_node("Cook").show()
	_front(water.get_node("Cook"),.87,2.65)
	await _frames(5)
	_assert(water_cook.is_visible_in_tree() and water_cook._rig.is_processing() and water_cook._mesh.material_override.shader == SpriteRig3D.LIVE_FINISH, "Day 1 water variant reuses articulated finish")
	_assert(water_cook._layers.proxies.size()==7, "Day 1 water variant gets all seven layers")
	_assert(not (await _mcp.read_node(water_cook)).is_empty(), "Runtime MCP reads actual Day 1 water portrait")
	water.queue_free()
	await _frames(3)
	print("COOK_WATCHMAN_RESULT ", JSON.stringify({"passed":_checks-_failures,"failed":_failures,"checks":_checks,"renderer":RenderingServer.get_current_rendering_method(),"video_memory":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)}))
	quit(0 if _failures == 0 else 1)
