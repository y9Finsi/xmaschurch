extends "res://tools/qa_rebuilt_angels.gd"
## One guarded native session. Uses the real actor scenes, the main church
## queue and authored route APIs, no project replicas and no visible window.
const WATCHMAN := preload("res://scenes/characters/watchman/watchman.tscn")
const TABLEAU := preload("res://scenes/dreams/snow_road/tableau_actor.gd")
const CONFESSIONS := ["night0_test","day1_01_oldwoman","day1_02_man","day1_03_boy",
	"day1_04_woman","day1_05_knows","day1_06_silent"]
const FAMILY := ["liza_neutral","liza_arms","girl_home","girl_glass","father_stand"]


func _after_character_checks() -> void:
	var tally := _checks
	var initial := _fails
	# Release first-wave art before loading the actual game fixtures.
	for n in _stage.get_children():
		if n is SpriteRig3D:
			n.queue_free()
	await _frames(3)
	var guard := WATCHMAN.instantiate() as Node3D
	_stage.add_child(guard)
	var figure := guard.get_node("Figure") as SpriteRig3D
	_front(figure,1.0,2.95)
	_check_rig(figure,5,Vector2i(464,542))
	var lantern := figure._mesh.material_override as ShaderMaterial
	_ok(lantern.get_shader_parameter("articulated_accessory")==2,"Guard shared live lantern channel")
	await _capture_frame("guard_real_idle")
	lantern.set_shader_parameter("nod",1.0)
	await _capture_frame("guard_real_nod")
	guard.queue_free()
	await _frames(3)
	var kitchen := (load("res://scenes/events/day_01/art/day1_morning_art.tscn") as PackedScene).instantiate()
	_stage.add_child(kitchen)
	var cooker := kitchen.get_node("Cook") as Node3D
	var cook := cooker.get_node("Portrait") as SpriteRig3D
	_front(cooker,.88,2.75,.28)
	await _frames(6)
	_ok(cooker.get_node("Rear").is_visible_in_tree() and not cook.is_visible_in_tree(),"Actual Day 1 rear view")
	await _capture_frame("cook_real_rear")
	kitchen.call("turn_cook")
	await _frames(29)
	_ok(cook._layers != null and cook._layers.proxies.size()==7,"Cook seven registered art layers")
	await _capture_frame("cook_real_turn")
	await _frames(33)
	_ok(cook.is_visible_in_tree() and cook.billboard_mode==0,"Actual Day 1 front view after turn")
	await _capture_frame("cook_real_forward")
	kitchen.queue_free()
	await _frames(4)

	for pose in FAMILY:
		var relative := TABLEAU.new()
		relative.name = "Family_"+pose
		relative.cast_pose = pose
		_stage.add_child(relative)
		var pin := relative._paper.global_position
		var distance := 1.77 if pose=="girl_home" else 2.45
		_camera.global_position=pin+Vector3(.06,.10,distance)
		_camera.look_at(pin)
		await _frames(12)
		var family_rig:=relative.get_node_or_null("RegisteredFamilyRig") as SpriteRig3D
		_ok(family_rig!=null and family_rig.rig_def.layers.size()==7,"Actual story registered family pose "+pose)
		if family_rig:
			_ok(not (await _mcp.read_node(family_rig)).is_empty(),"Runtime MCP reads family "+pose)
		await _capture_frame("family_"+pose)
		if pose=="girl_glass" or pose=="father_stand":
			var fog:=Image.create_empty(14,2,false,Image.FORMAT_RGBAF)
			for i in range(12):
				fog.set_pixel(i,0,Color(0,0,10000,3))
				fog.set_pixel(i,1,Color(.6,3,3,0))
			relative.stage_locked_facing=true
			relative._mat.set_shader_parameter("passage_air",true)
			relative._mat.set_shader_parameter("snow_air_field",ImageTexture.create_from_image(fog))
			await _frames(14)
			_ok(relative._family_live!=null and relative._family_live._live_material.shader.resource_path.ends_with("family_live_snow.gdshader"),"Snow Road shared finish with actual local air "+pose)
			await _capture_frame("family_snow_"+pose)
		relative.queue_free()
		await _frames(3)

	# Special story geometry uses the live compositor on the original sheet;
	# these are not studio-only posing and keep the calibrated prop anchors.
	for pose in ["liza_neutral","young_stand","mother","swing_boy"]:
		var hybrid:=TABLEAU.new()
		hybrid.cast_pose=pose
		hybrid.name="Hybrid_"+pose
		_stage.add_child(hybrid)
		if pose=="liza_neutral": hybrid.set_scarf(2)
		if pose=="mother": hybrid.set_pose_mirrored(true)
		hybrid.studio_detail=false
		var point:=hybrid._paper.global_position
		_camera.global_position=point+Vector3(.1,.04,2.4)
		_camera.look_at(point)
		await _frames(18)
		_ok(hybrid._family_live!=null and bool(hybrid._mat.get_shader_parameter("use_live_card")) and not hybrid._family_live._mesh.visible and hybrid._paper.visible,"single actual hybrid presentation "+pose)
		if hybrid._family_live:
			_ok(not (await _mcp.read_node(hybrid._family_live)).is_empty(),"Runtime MCP hybrid "+pose)
		await _capture_frame("hybrid_"+pose)
		hybrid.queue_free()
		await _frames(3)

	var mourners := Node3D.new()
	mourners.name="ActualSnowRoadCrowdShapes"
	_stage.add_child(mourners)
	for i in range(24):
		var man:=TABLEAU.new()
		man.name="Mourner%02d"%i
		man.role=i
		mourners.add_child(man)
		man.position=Vector3((i%8-3.5)*.81,0,-floorf(i/8.)*2.35)
		_ok(man.get_child_count()==1 and man._family_live==null,"Crowd one quad %02d"%i)
	_front(mourners,.94,6.6,.15)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(),true)
	await _frames(14)
	await _capture_frame("snowroad_24_one_quad")
	await _sample("snowroad_24_quads_fixture")
	mourners.queue_free()
	_stage.hide()
	# The preceding were original actor scenes within an isolated lighting
	# harness. This is the actual church, its queue and released LOD.
	var state := root.get_node("GameState")
	state.call("reset_game")
	state.set("day",1)
	state.set("phase",1) # Phase.EVENING
	state.set("skip_day_spawn",true)
	state.set("has_entered_church",true)
	var routine: Dictionary=state.get("day1_routine")
	routine.merge({"schedule_read":true,"morning_step":"ready"},true)
	var church := (load("res://main.tscn") as PackedScene).instantiate()
	church.name="ChurchQA"
	root.add_child(church)
	current_scene=church
	await _frames(10)
	var queue:=church.get_node_or_null("%Аналой")
	_ok(queue!=null,"Actual main church queue loaded")
	if queue:
		var stop: Vector3=queue._point("Stop")
		var cam:=Camera3D.new()
		cam.fov=52.0
		church.add_child(cam)
		cam.global_position=stop+Vector3(0,1.38,2.15)
		cam.look_at(stop+Vector3.UP*.90)
		cam.make_current()
		var person: CharacterSprite=queue.silhouette_sprite
		for i in CONFESSIONS.size():
			var id: String=CONFESSIONS[i]
			var data:=load("res://data/confessions/%s.tres"%id) as ConfessionData
			queue._pose(person,data,stop)
			person.visible_part=1.0
			person.emotion="none"
			await _frames(14)
			var near:=person.get_node_or_null("ParishDrawing/CloseParishRig") as SpriteRig3D
			_ok(near!=null,"actual church close puppet "+id)
			await _capture_frame("church_"+id)
		await _sample("church_near_joint_rig")
		var drawing:=person.get_node_or_null("ParishDrawing")
		if drawing:
			drawing.hide()
			await _frames(12)
			await _sample("church_actor_hidden_reference")
		print("UNIFIED_QA subtotal checks=",_checks-tally," failed=",_fails-initial)
	current_scene=null
	church.queue_free()
	await _frames(12)


func _sample(label: String) -> void:
	if not _capture:
		return
	var samples: Array[float]=[]
	var cpu: Array[float]=[]
	for i in range(36):
		await RenderingServer.frame_post_draw
		var gpu:=RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
		if gpu>0.0:
			samples.append(gpu)
		var c:=RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid())
		if c>0.0:
			cpu.append(c)
	samples.sort()
	cpu.sort()
	if not samples.is_empty():
		print("UNIFIED_QA_METAL label=",label," samples=",samples.size()," gpu_p50_ms=",samples[samples.size()/2],
			" gpu_p95_ms=",samples[mini(samples.size()-1,floori(samples.size()*.95))],
			" cpu_p50_ms=",cpu[cpu.size()/2] if not cpu.is_empty() else 0.0,
			" video_memory_mib=",Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)/1048576.0)
