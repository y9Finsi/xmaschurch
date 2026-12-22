extends Node3D
## Supplementary material/rig control, NOT a route recording. Each figure uses
## its ordinary runtime actor, same light, same camera, same material as Liza.
func _ready()->void:
	run.call_deferred()

func run()->void:
	var sol62:=OS.get_cmdline_user_args().has("sol62")
	var out:="/tmp/dream3-sol62v2-rig-inspection" if sol62 else "/tmp/dream3-art4-material-proof"
	DirAccess.make_dir_recursive_absolute(out)
	var bridge=preload("res://tools/tape_mcp_probe.gd").new()
	if not await bridge.open(self) or (await bridge.read_node(self)).is_empty():
		print("D3_MATERIAL_PROBE_BLOCKED Runtime unavailable");get_tree().quit(2);return
	var sky:=WorldEnvironment.new();sky.environment=Environment.new()
	sky.environment.background_mode=Environment.BG_COLOR;sky.environment.background_color=Color("85818a")
	sky.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color=Color("d9dae1");sky.environment.ambient_light_energy=.63
	add_child(sky)
	var key:=DirectionalLight3D.new();key.light_color=Color("ffdfc3");key.light_energy=1.18;add_child(key);key.rotation_degrees=Vector3(-28,-26,0)
	var cam:=Camera3D.new();cam.projection=Camera3D.PROJECTION_ORTHOGONAL;cam.size=2.25;cam.position=Vector3(0,.89,5.8);add_child(cam);cam.make_current()
	var subjects:Array=[]
	var positions:=[-1.37,-.68,.03,.72,1.42]
	var roles:=["Mother","Liza","Liza","YoungHero","Daughter"]
	var sets:=["Tower","Reference","BusStop","BusStop","BehindGlass"]
	for i in roles.size():
		var g:=Node3D.new();g.name=sets[i]
		# Unique parent preserves BusStop key even for the two separate painted poses.
		var wrapper:=Node3D.new();add_child(wrapper);wrapper.add_child(g)
		var a:=preload("res://scenes/dreams/snow_road/tableau_actor.gd").new()
		a.name=roles[i];a.position.x=positions[i];g.add_child(a);subjects.append(a)
	if sol62:
		for condition in ["unmoving", "pose0", "pose1", "pose1_side", "pose1_dark", "pose1_light", "pose1_ghost"]:
			for a in subjects:
				a.inspection_pose=0 if condition in ["unmoving","pose0"] else 1
				a.inspection_motion=condition!="unmoving"
				a.inspection_facing=condition!="pose1_side"
				a._paper.transparency=.45 if condition=="pose1_ghost" else 0.
			cam.position.x=1.1 if condition=="pose1_side" else 0.
			cam.look_at(Vector3(0.,.88,0.))
			key.light_energy=.18 if condition=="pose1_dark" else 1.18
			sky.environment.background_color=Color("283341") if condition=="pose1_dark" else Color("a8a1a0")
			for f in 6:await get_tree().process_frame
			var still:Image=await bridge.screenshot()
			if not still or still.save_jpg(out+"/"+condition+".jpg",.96)!=OK:
				get_tree().quit(3);return
			print("D3_RIG_PLATE ",condition)
		get_tree().quit();return
	var lead=subjects[0]
	var v0:Vector3=lead._mat.get_shader_parameter("hinges") if lead._mat.get_shader_parameter("hinges")!=null else Vector3.ZERO
	var v1:=v0
	for f in 250:
		await get_tree().process_frame
		if f==12:
			var first=await bridge.screenshot();first.save_jpg(out+"/same_material_rest.jpg",.96)
		if lead.clock>lead.cadence*1.14:
			v1=lead._mat.get_shader_parameter("hinges");break
	var next=await bridge.screenshot();next.save_jpg(out+"/same_material_beat.jpg",.96)
	var same:=true
	for a in subjects:
		if a._mat.shader!=lead._mat.shader or a.current.motion_profile!=lead.current.motion_profile:same=false
	print("D3_LIZA_MATERIAL_CONTROL same_shader_and_profile=",same," live_hinges_before=",v0," live_hinges_after=",v1," breathing_px=",lead._mat.get_shader_parameter("inhale"))
	get_tree().quit(0 if same and v0.distance_to(v1)>.003 else 1)
