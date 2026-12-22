extends Node
## Runs only as a review fixture, not in the campaign. Takes an output folder.
## A dedicated 3D viewport excludes UI and scene fades. No game save writes.
var v:SubViewport
var cam:Camera3D
var s:Node3D
var walk:Node3D
var out:String

func _ready()->void:
	if DisplayServer.get_name()=="headless": get_tree().quit(2);return
	var args:=OS.get_cmdline_user_args()
	if args.is_empty():get_tree().quit(2);return
	out=args[0]
	DirAccess.make_dir_recursive_absolute(out)
	run.call_deferred()

func run()->void:
	print("DREAM3_CAPTURE_START")
	v=SubViewport.new()
	v.size=Vector2i(880,560)
	v.own_world_3d=true
	RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(),true)
	v.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	add_child(v)
	var world:=preload("res://scenes/dreams/dream_4.tscn").instantiate()
	world.set_script(null)
	var player:=world.get_node("Player")
	player.free()
	world.get_node("Dream3Story").free()
	walk=Node3D.new()
	walk.name="Player"
	world.add_child(walk)
	v.add_child(world)
	print("DREAM3_STAGE_READY")
	s=world.get_node("StoryStage")
	cam=Camera3D.new()
	cam.fov=65.
	v.add_child(cam)
	cam.make_current()
	for p in s.find_children("*","AudioStreamPlayer3D",true,false):p.volume_db=-80
	s.wind.volume_db=-80
	s.apply_story_cue(&"new_year_start")
	s.apply_story_cue(&"new_year_flash")
	s.flash.light_energy=0
	var holiday:Node3D=s.points.NewYear
	walk.position=holiday.position
	for k in 135:s.passage._process(1./60.)
	cam.global_transform=s.family_photo_camera.global_transform
	v.size=Vector2i(512,588)
	holiday.get_node("LizaWithCamera").hide()
	cam.fov=63.
	await capture("family_photo")
	holiday.get_node("LizaWithCamera").show()
	v.size=Vector2i(880,560)
	cam.fov=65.
	await shot("tower",Vector3(.7,1.58,-10),Vector3(1.18,1.0,-16.))
	await shot("swing",Vector3(-.9,1.57,-43),Vector3(-1.75,1.0,-48.))
	await shot("stop",Vector3(.48,1.57,-75.2),Vector3(-1.30,1.13,-80.))
	await shot("holiday",Vector3(-.15,1.57,-107.4),Vector3(1.30,1.06,-112.))
	s.apply_story_cue(&"cemetery_reveal")
	await shot("funeral",Vector3(-.4,1.57,-173.),Vector3(-3.6,1.05,-178.))
	await shot("garage",Vector3(-.2,1.57,-200.),Vector3(1.66,1.1,-206.))
	await shot("dinner",Vector3(.35,1.55,-229.0),Vector3(5.40,1.,-232.0))
	await shot("empty_room",Vector3(.35,1.55,-251.),Vector3(5.76,.92,-254.0))
	await shot("garage_rows",Vector3(.18,1.57,-288.),Vector3(-1.,1.2,-312.))
	await measure_sweep("garages",Vector3(.65,1.56,-288.),Vector3(-.65,1.56,-291.),Vector3(0,1.25,-312.))
	s.apply_story_cue(&"bottle_distant")
	s.fog.fog_density=.016
	await shot("outline",Vector3(0,1.57,-203.),Vector3(0,9.,-357.))
	s.apply_story_cue(&"bottle_reveal")
	s.fog.fog_density=.009
	await shot("reveal",Vector3(0,1.58,-319.),Vector3(-3.,15.,-357.))
	s.apply_story_cue(&"glass_touch")
	await shot("glass",Vector3(.1,1.54,-348.45),Vector3(-.15,.95,-350.9))
	await measure_sweep("glass",Vector3(-1.08,1.55,-348.12),Vector3(1.08,1.55,-348.65),Vector3(-.2,.94,-350.50))
	s.apply_story_cue(&"demon_start_angel")
	await shot("demon_looks_up",Vector3(.20,1.56,-347.96),Vector3(2.8,1.13,-349.))
	s.apply_story_cue(&"demon_turn")
	await get_tree().create_timer(.72).timeout
	await capture("demon_faces_player")
	s.apply_story_cue(&"father_offer")
	s.apply_story_cue(&"father_ending")
	await shot("father_swing",Vector3(3.1,1.57,-346.9),Vector3(7.20,1.15,-349.8))
	# Actual Sleep 0 apartment, its original frame and its wall position.
	var original:PackedScene=load("res://scenes/dreams/dream_1.tscn")
	var scene_data:=original.get_state()
	for index in scene_data.get_node_count():
		if scene_data.get_node_type(index)!=&"WorldEnvironment":continue
		for k in scene_data.get_node_property_count(index):
			if scene_data.get_node_property_name(index,k)==&"environment":
				world.get_node("WorldEnvironment").environment=scene_data.get_node_property_value(index,k)
	var old:Node3D=preload("res://scenes/dreams/dream_1/apartment.tscn").instantiate()
	old.position.x=150.
	v.add_child(old)
	var front:=old.get_node("FadedPhoto") as MeshInstance3D
	var material:ShaderMaterial=(front.mesh as QuadMesh).material
	assert(material.get_shader_parameter("print_texture").resource_path=="res://assets/dream3/family_print.res")
	cam.fov=43.
	cam.global_position=front.global_position+Vector3(.025,.015,.57)
	cam.look_at(front.global_position)
	await capture("dream0_wall_frame")
	print("DREAM3_STAGE_REVIEW_OK ",out)
	get_tree().quit()

func shot(label:String,at:Vector3,target:Vector3)->void:
	var cues={"tower":&"apartment_start","swing":&"swing_start","stop":&"bus_stop_start","holiday":&"new_year_start","funeral":&"cemetery_start","garage":&"first_drink_start","dinner":&"dinner_start","empty_room":&"empty_hall_start","garage_rows":&"garages_start"}
	if cues.has(label):s.passage.cue(cues[label])
	walk.position=at
	for k in 145:s.passage._process(1./60.)
	cam.position=at
	cam.look_at(target)
	await capture(label)

func capture(label:String)->void:
	cam.reset_physics_interpolation()
	for i in 4:
		await get_tree().process_frame
		RenderingServer.force_draw(false)
	RenderingServer.force_sync()
	var im:=v.get_texture().get_image()
	if im==null or im.is_empty():get_tree().quit(3);return
	im.save_png(out.path_join(label+".png"))
	print("DREAM3_FRAME ",label)


func measure_sweep(label:String, from:Vector3,to:Vector3,target:Vector3)->void:
	var times:Array[float]=[]
	var draws:Array[int]=[]
	for step in 16:
		var x:=from.lerp(to,step/15.)
		walk.position=x
		cam.position=x
		cam.look_at(target)
		cam.reset_physics_interpolation()
		await get_tree().process_frame
		RenderingServer.force_draw(false)
		RenderingServer.force_sync()
		var ms:=RenderingServer.viewport_get_measured_render_time_gpu(v.get_viewport_rid())
		if ms>0.0 and step>2:times.append(ms)
		draws.append(v.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
		if step in [0,7,15]:
			v.get_texture().get_image().save_png(out.path_join("%s_motion_%02d.png"%[label,step]))
	times.sort()
	draws.sort()
	print("DREAM3_MOTION ",label," points=16 size=",v.size," draws(max)=",draws.back()," GPU_ms(median)=",(-1. if times.is_empty() else times[times.size()/2]))
