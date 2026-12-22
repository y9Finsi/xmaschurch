extends SceneTree

const ACTORS := ["demon_girl_3d","cook/cook_3d","angelessa/angelessa_3d","angel/angel_3d","watchman/watchman","../yard/window_bust/bedroom_demoness"]

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	for script in ["events/day_00/parishioner", "events/day_02/day2_cemetery_story", "events/day_01/art/day1_morning_art", "events/day_01/day1_stranger", "events/day_03/night3_shadow", "dreams/dream_1/dream1_actor", "dreams/dream_2_flow", "yard/sauna_interact", "events/confession/confessional", "dreams/dream_base", "dreams/dream_3_cutscene", "events/day_03/night3_demon_final"]:
		var source := load("res://scenes/"+script+".gd") as GDScript
		if not source or not source.can_instantiate():
			quit(1)
			return
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(0, 0.9, 1.65)
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.rotation_degrees = Vector3(-20, 15, 0)
	for folder in DirAccess.get_directories_at("res://assets/characters/parishioners"):
		var path := "res://assets/characters/parishioners/%s/%s.character.tres" % [folder,folder]
		if not ResourceLoader.exists(path):
			continue
		var card := load(path) as CharacterDef
		var person := card.create_sprite()
		root.add_child(person)
		await process_frame
		await process_frame
		assert(person.material_override is ShaderMaterial)
		person.queue_free()
	for id in ["angel","demon"]:
		var card := load("res://assets/characters/%s/%s.character.tres" % [id,id]) as CharacterDef
		var paper := card.create_sprite()
		root.add_child(paper)
		await process_frame
		paper.queue_free()
	var test := SpriteRig3D.new()
	test.rig_def = preload("res://assets/characters/demon_girl/demon_girl.rig.tres")
	var marker := Marker3D.new()
	test.add_child(marker)
	test._new_profile()
	root.add_child(test)
	await process_frame
	var shared = test.motion_profile
	test._new_profile()
	assert(test.motion_profile != shared and marker.get_parent() == test)
	test.queue_free()
	print("Checked character cards and new actor creation")
	var snow_actor:=preload("res://scenes/dreams/snow_road/tableau_actor.gd")
	var finish:=preload("res://scenes/dreams/snow_road/cast_finish.gd")
	var twins:Array=[]
	for pose in finish.STUDIO_POSES:
		var a:=snow_actor.new()
		a.studio_pose=pose
		root.add_child(a)
		await process_frame
		assert(a.current and a.motion_profile and a.current.motion_profile!=a.motion_profile)
		assert(is_equal_approx(a._mat.get_shader_parameter("relief"),a.motion_profile.relief))
		assert(a.motion_profile.gaze==0. if pose in finish.CHILD else true)
		a.hide()
		assert(not a.is_processing())
		a.show()
		assert(a.is_processing())
		a.queue_free()
	for i in 2:
		var a:=snow_actor.new()
		a.studio_pose="liza_seat"
		root.add_child(a)
		twins.append(a)
	assert(twins[0]._mat!=twins[1]._mat and twins[0].motion_profile!=twins[1].motion_profile and twins[0]._motion!=twins[1]._motion)
	twins[0].scene_opacity=.26
	assert(is_equal_approx(twins[1].scene_opacity,1.))
	for a in twins:a.queue_free()
	print("Checked all Snow Road cast poses and two independent copies")
	var stranger := preload("res://scenes/events/day_01/day1_stranger.gd").figure("Check")
	root.add_child(stranger)
	stranger.show()
	await process_frame
	assert(stranger.get_node("LiveCutout").is_processing())
	stranger.hide()
	assert(not stranger.get_node("LiveCutout").is_processing())
	stranger.queue_free()
	for role in 5:
		var dream_actor := preload("res://scenes/dreams/dream_1/dream1_actor.gd").new()
		dream_actor.role = role
		root.add_child(dream_actor)
		dream_actor.set_walking(true)
		await process_frame
		dream_actor.queue_free()
	for file in ACTORS:
		var actor = load("res://scenes/characters/"+file+".tscn").instantiate()
		if actor.has_method("relax_to_cheek"):
			actor.start_with_hands_on_lap = true
		root.add_child(actor)
		await process_frame
		if actor is SpriteRig3D:
			var surface := actor._mesh.material_override as ShaderMaterial
			assert(surface and actor.motion_profile)
			for i in 4:
				if i == 1 and actor.has_method("relax_to_cheek"):
					actor.relax_to_cheek()
				if i == 0 and actor.has_method("play_greeting"):
					actor.play_greeting()
				if actor.has_method("next_emotion"):
					actor.next_emotion()
				for frame in 6:
					await process_frame
				var motion: Vector4 = surface.get_shader_parameter("live_motion")
				assert(motion.is_finite() and absf(motion.y) <= .00336)
				if OS.get_environment("LIVE_CAPTURE") != "" and i == 3:
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("user://live_%s.png" % file.get_file())
			if actor.has_method("next_emotion"):
				actor._material.albedo_color = Color(1,1,1,.45)
				for i in 12:
					var yaw := i * TAU / 12
					camera.position = Vector3(sin(yaw)*1.65, .72 if i%2 else 1.7, cos(yaw)*1.65)
					camera.look_at(Vector3.UP)
					await process_frame
					await process_frame
					var live: Vector4 = surface.get_shader_parameter("live_pose")
					assert(absf(wrapf(yaw-live.x,-PI,PI)) < .46)
					assert(is_equal_approx(surface.get_shader_parameter("tint").a,.45))
				camera.position = Vector3(0,.9,1.65)
				camera.rotation = Vector3.ZERO
			actor.hide()
			await process_frame
			assert(not actor.get_rig().is_processing())
		print("Checked ",file)
		actor.queue_free()
		await process_frame
	quit()
