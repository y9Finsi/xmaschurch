extends Node
func _ready():
	process_mode=PROCESS_MODE_ALWAYS
	call_deferred("run")
func run():
	var tree=get_tree()
	tree.current_scene=null
	tree.change_scene_to_file("res://scenes/ui/startup.tscn")
	await tree.scene_changed
	DebugMenu._start_project()
	await tree.process_frame
	print("BOOT ",DebugMenu._menu_open," paused=",tree.paused," ms=",Time.get_ticks_msec())
	assert(DebugMenu._menu_open and tree.paused)
	await DebugMenu._go_to({"scene":"res://missing-veil-test.tscn"})
	assert(DebugMenu._menu_open and tree.paused and not DebugMenu._jump_in_progress)
	for id in ["dream_1_walk","dream_1_axe","church_start","cemetery_rear","cemetery_trail","dream_1_walk"]:
		var start=Time.get_ticks_msec()
		for e in DebugMenu._locations:
			if e.id==id:
				await DebugMenu._go_to(e)
				break
		var pl=DebugMenu._get_player()
		print("ARRIVED ",id," ms=",Time.get_ticks_msec()-start," paused=",tree.paused," scene=",tree.current_scene.name," player=",pl)
		assert(pl!=null and not tree.paused and not DebugMenu._jump_in_progress)
		if id=="dream_1_walk":
			var dream=tree.current_scene
			var music=dream.find_child("*Lullaby*",true,false)
			if music:
				await tree.physics_frame
				pl.global_position=dream.yard.get_node("Residential/Entrance").to_global(Vector3(0,0,-.5))
				await tree.physics_frame
				await tree.physics_frame
				assert(music.playing)
				dream._set_stage(dream.Stage.MEET)
				await tree.create_timer(2.).timeout
				assert(music.playing)
				print("MUSIC ",music.volume_db," loop=",music.stream.loop)
		var key=InputEventKey.new()
		key.keycode=KEY_F1
		key.pressed=true
		Input.parse_input_event(key)
		await tree.process_frame
		await tree.process_frame
		assert(DebugMenu._menu_open and tree.paused)
	print("F1 PASS")
	tree.quit()
