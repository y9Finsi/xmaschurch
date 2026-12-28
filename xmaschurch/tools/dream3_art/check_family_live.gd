extends SceneTree
## Actual 3D actor and route QA. Optional target captures go to a temporary path
## supplied after --; no game save or change to the user's open Godot session.

const ACTOR := preload("res://scenes/dreams/snow_road/tableau_actor.gd")
const APARTMENT := preload("res://scenes/dreams/dream_0/apartment.tscn")
const FAMILY := ["liza_neutral", "liza_arms", "girl_home", "girl_glass", "father_stand"]
var checks := 0
var issues: Array[String] = []
var board: SubViewport
var camera: Camera3D
var sample: Node3D
var output := ""
var native := false
var survey_snow := false

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	survey_snow = "--actual-snow" in args
	for arg in args:
		if arg.is_absolute_path():
			output = arg
			DirAccess.make_dir_recursive_absolute(output)
			break
	native = DisplayServer.get_name() != "headless"
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		issues.append(label)
		print("FAIL family: ", label)

func step(frames := 4) -> void:
	for i in frames:
		await process_frame
		if native:
			RenderingServer.force_draw(false)

func aim(point: Vector3, distance := 2.5) -> void:
	camera.global_position = point + Vector3(.14, .075, distance)
	camera.look_at(point)
	camera.reset_physics_interpolation()

func capture(label: String) -> void:
	if not native or output.is_empty():
		return
	RenderingServer.force_sync()
	var im := board.get_texture().get_image()
	check(im != null and not im.is_empty(), "image available: " + label)
	if im and not im.is_empty():
		check(im.save_png(output.path_join(label + ".png")) == OK, "saved " + label)

func weather() -> Texture2D:
	var scratch := Image.create_empty(14, 2, false, Image.FORMAT_RGBAF)
	for i in 12:
		scratch.set_pixel(i, 0, Color(0.0, 0.0, 10000.0, 3.0))
		scratch.set_pixel(i, 1, Color(.6, 3.0, 3.0, 0.0))
	return ImageTexture.create_from_image(scratch)

func verify(look: Node3D, key: String) -> void:
	var rig = look.get_node_or_null("RegisteredFamilyRig")
	check(is_instance_valid(rig), "near stack loaded for " + key)
	if not is_instance_valid(rig):
		return
	check(not look.get_node("InkSilhouette").visible, "exactly one visible card " + key)
	check(is_equal_approx(rig.render_scale,.55) and rig.rig_def.layers.size() == 7, "seven independent layers " + key)
	check(rig.rig_def.canvas_size == look.current.canvas_size, "same canvas " + key)
	check(rig.rig_def.feet_pivot == look.current.feet_pivot, "same feet " + key)
	check(rig._mesh.position.distance_to(look.get_node("InkSilhouette").position) < 0.0001, "same world centre " + key)
	check(rig._layers and rig._layers.sync_with_source, "synchronized MovingNormals " + key)
	check(rig.motion_profile.paint_fps == 24 and rig.motion_profile.layer_fields.fields.size() == 30, "volume library " + key)
	check(bool(rig._live_material.get_shader_parameter("use_surface_masks")), "registered surface mask " + key)
	# The registered family uses the same adaptive paint buckets as SpriteRig3D.
	var canvas := Vector2(rig.rig_def.canvas_size)
	var scale_now: float = rig._active_render_scale
	var cap := minf(1.,sqrt(SpriteRig3D.PAINT_MAX_PIXELS / (canvas.x*canvas.y)))
	check(scale_now >= minf(.55,cap) and scale_now <= cap, "viewport scale budget " + key)
	check(rig.get_node("RigViewport").size == Vector2i((canvas*scale_now).round()), "viewport resolution " + key)
	for layer in rig.rig_def.layers:
		check(layer.effective_texture_path() == layer.packed_texture_path, "packed art " + key + "/" + layer.key)
		check(layer.effective_normal_path() == layer.packed_normal_path, "packed normal " + key + "/" + layer.key)
	if key.begins_with("girl_"):
		check(rig.motion_profile.gaze == 0.0 and rig._eyes == null, "child authored eyes/no gaze " + key)
		var eyes := rig._rig._bones["eyes"] as Node2D
		check(eyes.position == rig._rig._base_pos["eyes"] and eyes.scale == Vector2.ONE,
			"child eyes stay on painted head " + key)

func run() -> void:
	board = SubViewport.new()
	board.name = "FamilyQA"
	board.size = Vector2i(832, 640)
	board.own_world_3d = true
	board.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(board)
	camera = Camera3D.new()
	camera.fov = 52.0
	board.add_child(camera)
	camera.make_current()
	var ambient := WorldEnvironment.new()
	ambient.environment = Environment.new()
	ambient.environment.background_mode = Environment.BG_COLOR
	ambient.environment.background_color = Color(.049, .046, .061)
	ambient.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	ambient.environment.ambient_light_color = Color(.73, .74, .83)
	ambient.environment.ambient_light_energy = .64
	board.add_child(ambient)
	var key_light := SpotLight3D.new()
	key_light.position = Vector3(1.7, 2.4, 2.2)
	key_light.spot_range = 6.0
	key_light.spot_angle = 33.0
	key_light.light_color = Color(1.0, .89, .78)
	key_light.light_energy = 1.8
	board.add_child(key_light)
	key_light.look_at(Vector3(0., .86, 0.))
	sample = Node3D.new()
	sample.name = "FamilyFixture"
	board.add_child(sample)

	for key in FAMILY:
		var actor := ACTOR.new()
		actor.cast_pose = key
		actor.inspection_motion = false
		sample.add_child(actor)
		var center := actor._paper.global_position
		var distance := 1.8 if key == "girl_home" else 2.52
		aim(center, distance)
		await step(7)
		verify(actor, key)
		capture(key + "_rest")
		actor.inspection_motion = true
		actor.gesture_arm = .07 if not key.begins_with("girl_") else .016
		await step(10)
		capture(key + "_motion")
		actor.scene_opacity = .38
		await step()
		if actor._family_live:
			var tint: Color = actor._family_live._live_material.get_shader_parameter("tint")
			check(is_equal_approx(tint.a, .38), "source fade applies to " + key)
		actor.scene_opacity = 1.
		actor.stage_locked_facing = true
		actor.rotation.y = .28
		actor._mat.set_shader_parameter("passage_air", true)
		actor._mat.set_shader_parameter("snow_air_field", weather())
		await step(7)
		if actor._family_live:
			check(actor._family_live._mesh.material_override.shader.resource_path.ends_with("family_live_snow.gdshader"),
				"snow variant uses same light and local air " + key)
			check(actor._family_live.billboard_mode == 2, "staged facing retained " + key)
			check(actor._family_live._live_material.get_shader_parameter("snow_air_field") != null, "scene air field preserved " + key)
		capture(key + "_snow")
		aim(center, 8.)
		actor._update_family_detail(camera, .25)
		await step()
		check(actor._family_live == null and actor._paper.visible, "far card, no retained viewport " + key)
		actor.queue_free()
		await step(2)

	# Real SceneTree paths in an original game scene, not isolated preview cards.
	var apt := APARTMENT.instantiate()
	sample.add_child(apt)
	var wife: Node3D = apt.get_node("Family/Wife/Actor")
	var child: Node3D = apt.get_node("Family/Child/Actor")
	apt.get_node("Family/Wife").show()
	aim(wife.get_node("InkSilhouette").global_position, 1.8)
	await step(7)
	verify(wife, "liza_neutral")
	check(wife._family_live != null and apt.get_node("WifePath") != null, "Dream 0 original route and live actor")
	capture("dream0_wife")
	aim(child.get_node("InkSilhouette").global_position, 1.4)
	await step(7)
	verify(child, "girl_home")
	capture("dream0_child")
	apt.hide()
	await step(3)
	check(wife.get_node_or_null("RegisteredFamilyRig") == null and child.get_node_or_null("RegisteredFamilyRig") == null,
		"hidden apartment tears down both stacks")
	apt.queue_free()
	await step(2)

	var mourners := Node3D.new()
	sample.add_child(mourners)
	for i in 24:
		var figure := ACTOR.new()
		figure.name = "Mourner%02d" % i
		mourners.add_child(figure)
		check(figure.get_child_count() == 1 and figure._family_live == null, "one quad mourner %02d" % i)
		for channel in ["rest_drawing", "legs_art", "trunk_art", "head_art", "arm_art", "paper_normal", "paper_field"]:
			var tex := figure._mat.get_shader_parameter(channel) as Texture2D
			check(tex != null and "/mourner_opt/" in tex.resource_path, "compressed crowd " + str(i) + "/" + channel)
		check(figure.motion_profile.gaze == 0.0 and figure.motion_profile.paint_fps == 12,
			"neutral low-tick mourner %02d" % i)
	mourners.queue_free()
	await step(2)
	if survey_snow:
		ambient.queue_free()
		await step(2)
		await check_snow_entry()
	print("FAMILY_CHECK ", checks-issues.size(), "/", checks, " PASS; issues=", JSON.stringify(issues))
	quit(0 if issues.is_empty() else 1)


func check_snow_entry() -> void:
	# Same stage and constructed world as Dream 3; only input/story device is
	# replaced to pose the real camera reproducibly without moving user saves.
	var world := (load("res://scenes/dreams/dream_3.tscn") as PackedScene).instantiate() as Node3D
	world.set_script(null)
	world.get_node("Player").free()
	world.get_node("Dream3Story").free()
	var walker := Node3D.new()
	walker.name = "Player"
	world.add_child(walker)
	board.add_child(world)
	var stage = world.get_node("StoryStage")
	for audio in stage.find_children("*", "AudioStreamPlayer3D", true, false):
		audio.volume_db = -80
	stage.wind.volume_db = -80
	check(stage.get_node_or_null("Cemetery/Mourners") != null, "real funeral cast exists")
	var actual_mourners: Node = stage.get_node_or_null("Cemetery/Mourners")
	if actual_mourners:
		var figures := actual_mourners.get_children().filter(func(node: Node) -> bool:
			return str(node.name).begins_with("Mourner"))
		check(figures.size() == 24, "real cemetery has 24 mourners")
		for mourner in figures:
			check(mourner.get_child_count() == 1, "real single-card cemetery " + str(mourner.name))
	var dinner: Node3D = stage.points.Dinner
	var wife = dinner.get_node("Liza")
	var child = dinner.get_node("Daughter")
	check(wife._key == "liza_arms" and child._key == "girl_home", "original Dinner poses")
	walker.global_position = Vector3(.35, 0.0, -229.0)
	stage.passage.cue(&"dinner_start")
	for i in 145:
		stage.passage._process(1.0 / 60.0)
	camera.global_position = Vector3(.35, 1.55, -229.0)
	camera.look_at(wife._paper.global_position)
	camera.reset_physics_interpolation()
	await step(8)
	verify(wife, "liza_arms")
	# The child can be just outside a tight wife's closeup. Widen independently.
	camera.look_at(child._paper.global_position)
	await step(7)
	verify(child, "girl_home")
	for actor in [wife, child]:
		if actor._family_live:
			check(actor._family_live.snow_texture == stage.passage._cast_air_texture, "Dinner uses live stage air " + str(actor.name))
	capture("dream3_dinner")

	var father = stage.get_node("Temptation/Father")
	check(father._key == "father_stand", "original father's standing pose")
	var swing: Node3D = father.get_parent()
	swing.show()
	stage.childhood_light.light_energy = 1.4
	walker.global_position = Vector3(3.1, 0, -346.9)
	camera.global_position = Vector3(3.1, 1.57, -346.9)
	camera.look_at(father._paper.global_position)
	camera.reset_physics_interpolation()
	await step(8)
	check(father._family_live == null and father._paper.visible, "first father's reveal remains a far card")
	var father_centre: Vector3 = father._paper.global_position
	camera.global_position = camera.global_position.lerp(father_centre, .46)
	camera.look_at(father_centre)
	camera.reset_physics_interpolation()
	await step(8)
	verify(father, "father_stand")
	if father._family_live:
		check(father._family_live.snow_texture == stage.passage._cast_air_texture, "father uses live stage air")
	capture("dream3_father")

	var glass_wife = stage.bottle.get_node("BehindGlass/Liza")
	var glass_child = stage.bottle.get_node("BehindGlass/Daughter")
	camera.global_position = Vector3(.1, 1.54, -348.45)
	camera.look_at(glass_child.get_node("InkSilhouette").global_position)
	camera.reset_physics_interpolation()
	walker.global_position = camera.global_position
	stage.apply_story_cue(&"bottle_reveal")
	await step(8)
	check(glass_wife.scarf_mode == 2 and glass_wife._family_live != null and glass_wife._hybrid_live, "glass wife's scarf and full rig on actual card")
	check(glass_child._key == "girl_glass", "start glass daughter's standing pose")
	verify(glass_child, "girl_glass")
	var centre: Vector2 = glass_child.current.get_meta(&"star_grip_uv", Vector2(.5,.48))
	var anchored: Vector3 = glass_child.authored_pin(&"star_grip", centre)
	check(anchored.is_finite() and anchored.distance_to(glass_child.global_position) < 1.4, "glass star follows real grip joint")
	capture("dream3_glass")
	glass_child.use_authored_pose("glass_reach")
	await step(5)
	check(glass_child._key == "girl_glass_reach" and glass_child._family_live != null, "glass palm story transition retains authored pose")
	# Freeze visibility scheduler only; all actual cast/prop/fitted geometry
	# remains active and comes from the original constructed story scene.
	stage.passage.set_process(false)
	var special := {
		"Tower": ["Mother", "Father", "Boy"],
		"BusStop": ["YoungHero", "Liza"],
		"Childhood": ["Boy", "Father"],
		"NewYear": ["YoungFather", "LizaWithCamera"]
	}
	for site in special:
		var setpiece:Node3D=stage.points[site]
		setpiece.show()
		for actor_name in special[site]:
			var actor=setpiece.find_child(actor_name,true,false)
			check(actor!=null,"real "+site+"/"+actor_name)
			if not actor:continue
			var host:Node=actor
			while host!=setpiece:
				if host is Node3D:host.show()
				host=host.get_parent()
			if site=="BusStop" and actor_name=="Liza":
				actor.sip_phase=.6
			aim(actor._paper.global_position,2.0)
			await step(7)
			check(actor._family_live!=null,"real close full rig "+site+"/"+actor_name)
			if actor._family_live:
				check(actor._paper.visible == actor._hybrid_live and actor._family_live._mesh.visible != actor._hybrid_live,"one visible presentation "+site+"/"+actor_name)
				if actor._hybrid_live:
					check(bool(actor._mat.get_shader_parameter("use_live_card")) and bool(actor._mat.get_shader_parameter("live_has_surface")),"real hybrid finish "+site+"/"+actor_name)
				if actor._seat_hips.y>=0.0:
					check(actor._paper.mesh is ArrayMesh,"real seated mesh retained "+site+"/"+actor_name)
				if site=="BusStop" and actor_name=="Liza":
					check(bool(actor._mat.get_shader_parameter("sip_sleeve")),"real cup overlay enabled")
				if site=="NewYear" and actor_name=="YoungFather":
					var pin:Vector3=actor.authored_pin(&"palm",Vector2(.89,.12),&"arm")
					check(pin.is_finite(),"real held ornament pin")
			capture("dream3_"+site+"_"+actor_name)
	world.queue_free()
	await step(3)
