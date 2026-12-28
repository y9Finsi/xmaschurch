extends SceneTree
## Native or headless validation of the real Angel and Angelessa production
## scenes and their identical-in-flight color/normal pose swap.
const MCP := preload("res://tools/tape_mcp_probe.gd")
const ANGEL := preload("res://scenes/characters/angel/angel_3d.tscn")
const SEATED := preload("res://scenes/characters/angelessa/angelessa_3d.tscn")
const DEMON := preload("res://scenes/characters/demon_girl_3d.tscn")
var _stage: Node3D
var _camera: Camera3D
var _key: DirectionalLight3D
var _mcp := MCP.new()
var _checks := 0
var _fails := 0
var _finished := 0
var _capture := OS.get_cmdline_user_args().has("capture")
var _output := OS.get_environment("GODOT_QA_OUTPUT")
var _scripted_story := OS.get_cmdline_user_args().has("story-after")


func _initialize() -> void:
	_run.call_deferred()


func _ok(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("ANGEL_QA PASS ",label)
	else:
		_fails += 1
		push_error("ANGEL_QA FAIL "+label)


func _frames(n: int) -> void:
	for _i in range(n):
		await process_frame


func _front(subject: Node3D, y: float, distance: float, angle: float = 0.0, eye: float = .15) -> void:
	var target := subject.global_position + Vector3.UP * y
	_camera.global_position = target + Vector3(0,eye,distance).rotated(Vector3.UP,angle)
	_camera.look_at(target)


func _capture_frame(tag: String) -> void:
	if not _capture:
		return
	await _frames(8)
	var shot := await _mcp.screenshot()
	if shot == null:
		await RenderingServer.frame_post_draw
		shot = root.get_texture().get_image()
	var dest := ("user://" if _output.is_empty() else _output+"/")+tag+".png"
	_ok(shot != null and not shot.is_empty() and shot.save_png(dest) == OK, "native frame: "+tag)


func _check_surface(actor: SpriteRig3D, pose: String) -> void:
	var folder := "res://assets/characters/angelessa_direct/optics/"
	for key in actor._layers._proxy_by_key:
		var proxy := actor._layers._proxy_by_key[key] as Sprite2D
		var normal := proxy.material as ShaderMaterial
		if key in ["hair", "hair_back", "hair_far", "head"]:
			var field := normal.get_shader_parameter("registered_normal") as Texture2D
			var expected := folder + pose + "-locks.res"
			if key == "head":
				expected = folder + "cheek-head.res" if pose == "cheek" else actor.rig_def.composite_normal
			_ok(field != null and field.resource_path == expected, "moving form " + pose + "/" + key)
		if key not in ["torso", "shoulder_collar"]:
			continue
		var paint := actor._rig._bones[key].get_node("Sprite").material as ShaderMaterial
		var masked := pose == "hair_touch"
		var paired := normal.shader.resource_path.ends_with("/jaw.gdshader") == masked
		paired = paired and (paint != null and paint.shader.resource_path.ends_with("/jaw.gdshader")) == masked
		if paired and masked:
			paired = normal.get_shader_parameter("write_normal") and paint.get_shader_parameter("jaw_mask") != null
			for param in ["jaw_mask", "jaw_origin", "jaw_x", "jaw_y"]:
				paired = paired and paint.get_shader_parameter(param) == normal.get_shader_parameter(param)
		_ok(paired, "paired jaw coverage " + pose + "/" + key)


func _check_rig(actor: SpriteRig3D, layer_count: int) -> void:
	var material := actor._mesh.material_override as ShaderMaterial
	_ok(material == actor._live_material and material.shader.resource_path.ends_with("/angel_pilot_finish.gdshader"),
		"dedicated Angelessa finish")
	_ok(actor._viewport.size==actor.rig_def.canvas_size and actor.rig_def.layers.filter(func(layer: SpriteRigLayer)->bool: return not layer.texture_path.is_empty()).size() == layer_count,"expected packed pose "+actor.rig_def.id)
	_ok(actor._layers != null and actor._layers.sync_with_source and actor._layers.proxies.size() == layer_count,"MovingNormals proxy stack in sync")
	_ok(is_equal_approx(float(material.get_shader_parameter("relief_depth")),1.44) and is_equal_approx((material.get_shader_parameter("live_style") as Vector4).x,1.44) and is_equal_approx((material.get_shader_parameter("live_style") as Vector4).z,1.44),"equal 1.44 live finish gains")
	_ok(material.get_shader_parameter("use_surface_masks") and material.get_shader_parameter("use_stack"),"materials + moving stack bound")
	var form := material.get_shader_parameter("relief_map") as Texture2D
	_ok(form != null and form.resource_path == actor.rig_def.composite_normal and form.resource_path.contains("/angelessa_direct/") and form.get_size() == Vector2(actor.rig_def.canvas_size)*2., "direct technical form bound at exact two-density canvas")
	_ok(actor.motion_profile.paint_fps == 24 and actor.motion_profile.lod,"24 Hz common LOD")
	for layer in actor.rig_def.layers:
		if layer.texture_path.is_empty():
			continue
		var spr := actor._rig._bones[layer.key].get_node("Sprite") as Sprite2D
		var actual := spr.texture
		if actual is CanvasTexture:
			actual = actual.diffuse_texture
		var rect := layer.canvas_uv_rect(Vector2(actor.rig_def.canvas_size))
		_ok(actual != null and actual.resource_path == layer.packed_texture_path and rect.x>=0.0 and rect.y>=0.0 and rect.z<=1.0 and rect.w<=1.0,
			"packed registered "+actor.rig_def.id+"/"+layer.key)
		_ok(actual is PortableCompressedTexture2D and (actual.get_size()*spr.scale).is_equal_approx(layer.content_size)
			and (spr.offset*spr.scale).is_equal_approx(layer.content_offset-layer.pivot), "native source pigment registered "+layer.key)
		_ok(layer.key == "mouth" or actor.motion_profile.layer_fields.fields.has(layer.texture_path),"preserved SDF fallback "+layer.key)
	if actor.rig_def.id.begins_with("angelessa_"):
		var far := actor._rig._bones["hair_far"] as Node2D
		var head := actor._rig._bones["head"] as Node2D
		_ok(far.get_parent() == head and far.rotation == 0.0 and far.scale == Vector2.ONE, "complete hair crown shares head registration")
	else:
		var back := actor._rig._bones["hair_back"] as Node2D
		var front := actor._rig._bones["hair"] as Node2D
		_ok(back.get_parent() == front and back.global_transform.is_equal_approx(front.global_transform), "overlapping whole hair cels share one exact transform")
		if actor.rig_def.id == "angel_crossed":
			var arm := actor._rig._bones["arm_left"] as Node2D
			_ok(arm.get_parent() == actor._rig._bones["arm_right"] and arm.rotation == 0.0, "source crossed hands share their carrier")
		var sleeve := actor._rig._bones["arm_left"] as Node2D
		var sleeve_sprite := sleeve.get_node("Sprite") as Sprite2D
		var should_warp := actor.rig_def.id in ["angel_thinking","angel_hair_touch"]
		_ok(sleeve_sprite.has_meta(&"sleeve_warp")==should_warp,"warp scoped to moving sleeve "+actor.rig_def.id)
		if actor.rig_def.get_layer("shoulder_collar") != null:
			var collar := actor._rig._bones["shoulder_collar"] as Node2D
			var torso := actor._rig._bones["torso"] as Node2D
			_ok(collar.get_parent()==torso and collar.global_transform.is_equal_approx(torso.global_transform),"source join shares exact torso affine "+actor.rig_def.id)
		if should_warp:
			actor._layers.sync()
			var i := actor._layers.originals.find(sleeve_sprite)
			var paired := i>=0 and bool((actor._layers.proxies[i].material as ShaderMaterial).get_shader_parameter("sleeve_warp_enabled"))
			var data: Dictionary=sleeve_sprite.get_meta(&"sleeve_warp")
			if paired:
				for key in ["delta","translation","rect","band"]:
					paired=paired and (actor._layers.proxies[i].material as ShaderMaterial).get_shader_parameter("sleeve_warp_"+key)==data[key]
			_ok(paired and sleeve.position.is_equal_approx(actor._rig._base_pos["arm_left"]),"fixed sleeve root, paired visible/normal warp "+actor.rig_def.id)


func _run() -> void:
	_stage = Node3D.new()
	_stage.name = "RebuiltAngelQA"
	root.add_child(_stage)
	_camera=Camera3D.new()
	_camera.fov = 43.0
	_stage.add_child(_camera)
	_camera.make_current()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.075,.082,.10)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.62,.67,.76)
	env.environment.ambient_light_energy = .66
	_stage.add_child(env)
	_key=DirectionalLight3D.new()
	_key.rotation_degrees = Vector3(-26,-15,0)
	_key.light_color = Color(1.0,.91,.80)
	_key.light_energy = 1.15
	_stage.add_child(_key)
	_ok(await _mcp.open(_stage),"authenticated local Runtime MCP")
	RenderingServer.global_shader_parameter_set(&"xmas_character_lite",false)
	var angel := ANGEL.instantiate() as SpriteRig3D
	angel.adaptive_paint_resolution = false
	_stage.add_child(angel)
	_front(angel,angel.world_height*.50,2.95)
	await _frames(12)
	var av := angel._viewport
	var ar := angel._rig
	var normals := angel._layers
	var old_wing := (ar._bones["wing_l"] as Node2D).rotation
	await _frames(18)
	_ok(not is_equal_approx((ar._bones["wing_l"] as Node2D).rotation,old_wing),"standing wing real hinge")
	for pose in ["idle","crossed","thinking","hair_touch"]:
		angel.call("set_pose",pose)
		await _frames(7)
		_check_rig(angel,{"idle":10,"crossed":9,"thinking":11,"hair_touch":11}[pose])
		_check_surface(angel, "provided" if pose == "idle" else pose)
		_ok(angel._viewport==av and angel._rig==ar and angel._layers==normals,"standing reused color/normal/rig "+pose)
		_ok(angel._rig.rig_def == angel.rig_def,"standing target pose registered "+pose)
		var proof := await _mcp.read_node(angel)
		_ok(not proof.is_empty(),"MCP read actual standing scene "+pose)
		angel.call("set_mouth_open",1.0)
		await _frames(18)
		var role := "head" if angel.rig_def.get_layer("mouth").texture_path.is_empty() else "mouth"
		var mouth := (ar._bones[role] as Node2D).get_node("Sprite") as Sprite2D
		_ok(float((mouth.material as ShaderMaterial).get_shader_parameter("openness"))>.45,"actual standing mouth motion "+pose)
		angel.call("set_mouth_open",0.)
		await _capture_frame("standing_"+pose)
	angel.hide()
	angel.call("set_pose","crossed")
	await _frames(4)
	_ok(not ar.is_processing() and normals.render_target_update_mode == SubViewport.UPDATE_DISABLED,"hidden pose swap keeps GPU stack disabled")
	_check_surface(angel, "crossed")
	angel.show()
	if _capture:
		_key.rotation_degrees=Vector3(-19,-64,0)
		_front(angel,.92,2.3,.28,-.48)
		await _capture_frame("standing_crossed_side_crouch")
		_key.rotation_degrees=Vector3(-19,135,0)
		_front(angel,.92,2.9,-.66,.25)
		await _capture_frame("standing_crossed_backlight")
		_key.rotation_degrees=Vector3(-26,-15,0)
	angel.hide()
	var seated := SEATED.instantiate() as SpriteRig3D
	seated.set("start_with_hands_on_lap",true)
	seated.adaptive_paint_resolution = false
	_stage.add_child(seated)
	_front(seated,.67,2.45)
	await _frames(10)
	var sv := seated._viewport
	var sr := seated._rig
	var sn := seated._layers
	var sq := seated._mesh
	var seat_anchor := seated.global_transform
	var foot := sr._bones["legs"] as Node2D
	var planted := foot.transform
	var head := sr._bones["head"] as Node2D
	var lips := (head.get_node("Sprite") as Sprite2D).material as ShaderMaterial
	_check_rig(seated,8)
	_check_surface(seated, "opening")
	_ok(seated.get("is_opening_pose") and sr.visible and sv.get_child_count()==1,"only the hands-on-lap cel renders")
	_ok(lips.get_shader_parameter("lip_center")==Vector2(320,173),"packed opening lip calibration")
	seated.call("set_arrival",.57)
	_ok(is_equal_approx(seated._live_material.get_shader_parameter("seated_arrival"),.57),"scripted reveal preserved")
	seated.call("set_arrival",1.0)
	seated.call("set_mouth_open",1.0)
	await _frames(26)
	_ok(float(lips.get_shader_parameter("openness"))>0.25,"opening lip animation reaches the actual head texture")
	await _capture_frame("seated_opening")
	seated.connect("posture_shift_finished",func(): _finished+=1)
	seated.call("relax_to_cheek")
	# The real tween needs .21 seconds; 16 unpaced headless frames can finish
	# far earlier. Observe the actual swap, with a bound to still catch failures.
	var pose_deadline := Time.get_ticks_msec()+900
	while seated.get("is_opening_pose") and Time.get_ticks_msec()<pose_deadline:
		await process_frame
	await _frames(3)
	_check_rig(seated,9)
	_check_surface(seated, "cheek")
	_ok(not seated.get("is_opening_pose") and seated._rig==sr and seated._viewport==sv and seated._layers==sn and seated._mesh==sq and sr._bones["head"]==head,"seated exact single-rig single-viewport swap")
	_ok(lips.get_shader_parameter("lip_center")==Vector2(314,217),"packed cheek lip calibration re-bound")
	_ok(seated.global_transform==seat_anchor and foot.transform==planted,"seated stage anchor and planted leg unchanged")
	_ok(not (await _mcp.read_node(seated)).is_empty(),"MCP read actual seated production scene")
	seated.call("set_mouth_open",0.0)
	await create_timer(1.10).timeout
	_ok(_finished==1 and sr.get("cheek_action_progress")==1.0 and foot.transform==planted,"one completed posture signal, same planted boot")
	await _capture_frame("seated_cheek")
	seated.hide()
	await _frames(4)
	_ok(not sr.is_processing() and sn.render_target_update_mode==SubViewport.UPDATE_DISABLED,"hidden seated rig and normal GPU updates off")
	angel.show()
	angel.call("set_pose","idle")
	seated.show()
	angel.position.x=-.97
	seated.position.x=.97
	var demon := DEMON.instantiate() as SpriteRig3D
	_stage.add_child(demon)
	_front(demon,.87,3.8)
	await _capture_frame("three_simultaneous_finish_actors")
	# The reference actor keeps authored distance response even in Low.
	var dmat := demon._mesh.material_override as ShaderMaterial
	RenderingServer.global_shader_parameter_set(&"xmas_character_lite",true)
	await _frames(7)
	var near_style: Vector4 = dmat.get_shader_parameter("live_style")
	_ok(is_equal_approx(float(dmat.get_shader_parameter("relief_depth")),1.44) and is_equal_approx(near_style.x,1.44) and is_equal_approx(near_style.z,1.44),"Demoness Low retains the authored near response")
	_ok(not demon.adaptive_paint_resolution and is_equal_approx(demon._layers._source_quality,.5),"Demoness source sampling remains fixed with half-resolution normals")
	await _capture_frame("three_shared_finish_actors_low")
	_front(demon,0.,8.0,0.,0.)
	await _frames(3)
	var far_style: Vector4 = dmat.get_shader_parameter("live_style")
	_ok(is_equal_approx(far_style.x,.72) and is_equal_approx(far_style.z,.72),"Demoness historical rim and glint falloff at 8 m")
	RenderingServer.global_shader_parameter_set(&"xmas_character_lite",false)
	await _frames(4)
	angel.hide()
	seated.hide()
	demon.hide()
	var identity := preload("res://scenes/characters/demon_identity.gd")
	var cutout := Sprite3D.new()
	cutout.texture=identity.FULL_ART
	cutout.shaded=true
	cutout.pixel_size=.00175
	_stage.add_child(cutout)
	LiveCutout.attach(cutout,0.,identity.plate_profile(false))
	_front(cutout,0.,2.8)
	await _frames(8)
	var card_mat := cutout.material_override as ShaderMaterial
	_ok(card_mat!=null and bool(card_mat.get_shader_parameter("has_sheet_normal")),"canonical one-quad Demoness normal registered")
	_ok(is_equal_approx(float(card_mat.get_shader_parameter("relief")),1.44) and is_equal_approx((card_mat.get_shader_parameter("live_style") as Vector4).x,1.44) and is_equal_approx((card_mat.get_shader_parameter("live_style") as Vector4).z,1.44),"one-quad gain 1.44 triple")
	await _capture_frame("demon_one_quad")
	cutout.hide()
	var day_plate := preload("res://scenes/events/day_01/day1_stranger.gd").figure("DaytimeDemon")
	_stage.add_child(day_plate)
	day_plate.show()
	_front(day_plate,.88,2.7)
	await _frames(8)
	var day_mat := day_plate.material_override as ShaderMaterial
	_ok(day_mat!=null and bool(day_mat.get_shader_parameter("has_sheet_normal")),"daytime reduced/cropped art matched normal")
	await _capture_frame("demon_daytime_cropped")
	cutout.queue_free()
	day_plate.queue_free()
	print("ANGEL_QA_RESULT checks=",_checks," failed=",_fails)
	if _fails == 0:
		await _after_character_checks()
	_stage.queue_free()
	await _frames(4)
	if _scripted_story and _fails==0:
		var story := (load("res://tools/dream1_rework_probe.tscn") as PackedScene).instantiate()
		root.add_child(story)
		current_scene=story
		return
	quit(1 if _fails else 0)


func _after_character_checks() -> void:
	await process_frame
