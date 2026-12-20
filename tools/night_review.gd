extends Node
var out: String
func _ready():
	call_deferred("run")
func shot(c,label):
	for i in 6:
		c.make_current()
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out+"/"+label+".png")
func run():
	var args=OS.get_cmdline_user_args()
	out=args[0]
	var mode=int(args[1])
	GameState.reset_game()
	GameState.phase=GameState.Phase.NIGHT
	get_tree().current_scene=null
	var c=Camera3D.new()
	c.fov=72
	if mode==4:
		var v=load("res://scenes/dreams/dream_1/finale_room.gd").new()
		add_child(v)
		v.create(func():return true,func():pass)
		add_child(c)
		c.environment=v.environment()
		c.position=Vector3(.25,1.61,7)
		c.look_at(Vector3(0,1.16,0))
		await shot(c,"void")
		c.position=Vector3(.21,1.6,3.55)
		c.look_at(Vector3(0,1.2,0))
		await shot(c,"chair")
		c.position=Vector3(.12,1.6,.86)
		c.look_at(Vector3(0,.68,0))
		await shot(c,"inside")
		c.position=v.SEATED_EYE
		c.look_at(v.FOCUS)
		await v.reveal()
		await shot(c,"angel")
		var body=Node3D.new()
		add_child(body)
		v.drop(c,body)
		for i in 175:
			await RenderingServer.frame_post_draw
			if i in [36,64,114,154]:
				get_viewport().get_texture().get_image().save_png(out+"/sky"+str(i)+".png")
	else:
		var d=load("res://scenes/dreams/dream_1.tscn").instantiate()
		d.debug_start=mode
		get_tree().root.add_child(d)
		get_tree().current_scene=d
		d._check_start()
		d.add_child(c)
		await get_tree().create_timer(.55).timeout
		if mode==2:
			c.global_transform=d.story_camera.global_transform
			await shot(c,"wake")
			c.look_at(Vector3(7,3,22))
			await shot(c,"west")
			c.look_at(Vector3(17,4,48))
			await shot(c,"rear")
		elif mode==1:
			var r=d.get_node("Yard/Residential")
			var b=r.get_node("Garages/OpenTransitionBay")
			for pair in [["GarageCameraStart",0.22],["GarageCameraMid",.58],["GarageCameraEnd",1.]]:
				d._grade_garage(pair[1],b.get_node("WhitePortal"),b.get_node("RevealSpill"),b.get_node("GaragePracticals/WarmBounce"))
				c.global_transform=r.get_node(pair[0]).global_transform
				await shot(c,pair[0])
			c.look_at(b.to_global(Vector3(0,2.6,-1.5)))
			await shot(c,"roof")
		elif mode==3:
			d._switch_set(false,true,false,true)
			d._set_stage(d.Stage.CHOP)
			d._set_mist_opening(1.)
			d.get_node("MoonLight").light_energy=.093
			d._after.ambient_light_energy=.104
			c.position=Vector3(-.7,1.62,-6.9)
			c.look_at(Vector3(0,1.2,-13.5))
			await get_tree().create_timer(5.5).timeout
			await shot(c,"wood")
			for i in 96:
				c.position.x = -.7+1.05*smoothstep(.0,1.,i/95.)
				c.look_at(Vector3(0,1.2,-13.5))
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("/tmp/motion10/%03d.png"%i)
			c.position=Vector3(-.45,1.62,-11.95)
			c.look_at(Vector3(0,1.7,-13.5))
			await shot(c,"chop")
			d.tree_interact._emit_branch_snow(d.get_node("TreeInteract/TreeVisual"),false)
			await get_tree().create_timer(.24).timeout
			await shot(c,"powder")
			d.tree_interact._run_cutscene(d.get_node("TreeInteract/TreeVisual"),d)
			for i in 81:
				await RenderingServer.frame_post_draw
				if i in [2,18,36,58,70]:
					get_viewport().get_texture().get_image().save_png(out+"/fall"+str(i/2)+".png")
		else:
			c.global_transform=d.get_node("Apartment/SofaView").global_transform
			c.rotate_y(.38)
			await shot(c,"home")
	get_tree().quit()
