extends SceneTree

var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		print("GLAZING_FAIL ",label)
func _initialize()->void:
	call_deferred("_go")
func _go()->void:
	var bridge=load("res://tools/tape_mcp_probe.gd").new()
	for i in 12:await process_frame
	ck(await bridge.open(root),"Runtime MCP authenticated")
	var prefs=root.get_node("TapePreferences")
	prefs.call("set_render_profile",1,false)
	var state=root.get_node("GameState")
	state.call("reset_game");state.set("day",1);state.set("phase",0)
	state.set("has_entered_church",true);state.set("skip_day_spawn",true);state.call("_load_tasks_for_day",1)
	change_scene_to_file("res://main.tscn");await scene_changed
	for i in 25:await process_frame
	var church:=current_scene.get_node("Храм/Здание")
	var glass:ShaderMaterial=load("res://assets/materials/chapel_glass.tres")
	var trim:Material=load("res://assets/materials/temple_structure/trim.tres")
	var lance:Texture2D=glass.get_shader_parameter("lancet_atlas")
	var rose:Texture2D=glass.get_shader_parameter("rose_atlas")
	ck(lance.resource_path.ends_with("glass_parish_lancet_geometric.png") and lance.get_size()==Vector2(512,1024),"strict geometric narrow panes")
	ck(rose.resource_path.ends_with("glass_parish_rose.png") and rose.get_size()==Vector2(768,768),"unchanged rose atlas reference")
	ck(glass.get_shader_parameter("window_actor_atlas")!=null,"story texture retained")
	var count:=0;var framed:=0;var round_count:=0;var modular_frames:=0
	for pane:MeshInstance3D in church.get_node("Structure").find_children("*","MeshInstance3D",true,false):
		if not pane.mesh:continue
		for i in pane.mesh.get_surface_count():
			if pane.get_active_material(i)!=glass:continue
			count+=1
			var f=pane.get_instance_shader_parameter("glass_frame")
			if f is Vector4 and f.z-f.x>.05 and f.w-f.y>.05:framed+=1
			if str(pane.name).ends_with("Rose"):round_count+=1
			if pane.mesh.get_surface_count()>2:
				ck(pane.get_active_material(2)==trim,"same modular window frame "+str(pane.name));modular_frames+=1
	ck(count==32 and framed==32 and round_count==2,"all 32 window charts; two round panes")
	print("GLAZING_COUNTS ",count," fitted ",framed," modular trim ",modular_frames," rose ",round_count)
	var story=church.get_node("Structure/NaveAndApse/Nave_W1_p45")
	ck(story.get_active_material(1)==glass and story.get_active_material(2)==trim,"west apparition pane and frame retained")
	var stone:MeshInstance3D=church.get_node("Structure/Stonework")
	var slot:=-1
	for i in stone.mesh.get_surface_count():
		if stone.mesh.surface_get_material(i)==trim:slot=i
	ck(slot>=0,"generated window frame material identical to columns and arches")
	if slot>=0:
		var a=stone.mesh.surface_get_arrays(slot)
		var vertices:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
		for def:Array in [[Vector3(-10.,2.9,.1),1.8,3.4,true],[Vector3(12.,1.85,3.),2.,1.5,false],[Vector3(15.,1.85,0.),2.,1.5,true],[Vector3(15.,1.85,-6.),2.,1.5,true]]:
			var b:=Basis(Vector3.UP,PI/2) if def[3] else Basis.IDENTITY
			var c:Vector3=def[0];var w:float=def[1];var h:float=def[2];var vcount:=0;var hcount:=0
			for point:Vector3 in vertices:
				var q:=b.inverse()*(point-c)
				if absf(absf(q.x)-.0425)<.004 and absf(absf(q.y)-h*.5)<.004 and absf(absf(q.z)-.10)<.004:vcount+=1
				if absf(absf(q.x)-w*.5)<.004 and absf(absf(q.y)-.045)<.004 and absf(absf(q.z)-.09)<.004:hcount+=1
			ck(vcount>=8 and hcount>=8,"vertical and horizontal crossbar use same dressed stone "+str(c))
			print("CROSSBAR ",c," vertical ",vcount," horizontal ",hcount)
		ck(a[Mesh.ARRAY_TANGENT].size()>0,"actual frame tangent charts valid")
	for path in ["masonry","brick_infill","flags"]:
		var mat:ShaderMaterial=load("res://assets/materials/temple_structure/"+path+".tres")
		if path=="flags":
			var pg=mat.get_shader_parameter("pigment_gain")
			ck(pg==null or pg==Vector3.ONE,"unchanged flagstone pigment")
			ck(mat.get_shader_parameter("brick_microcontrast")==null or mat.get_shader_parameter("brick_microcontrast")==0.0,"no global floor sharpening")
		else:
			ck(mat.get_shader_parameter("pigment").resource_path.ends_with("church_masonry_color.png"),"original brick retained")
			ck(mat.get_shader_parameter("relief").resource_path.ends_with("Wall_Brick_A_Normal_1K.png"),"original real normal")
			ck(mat.get_shader_parameter("orm").resource_path.ends_with("Wall_Brick_A_ORM_1k.png"),"original real AO roughness")
			ck(mat.get_shader_parameter("pigment_gain").is_equal_approx(Vector3(.52,.54,.58)),"deeper local brick tone")
			ck(is_equal_approx(mat.get_shader_parameter("relief_strength"),.62),"more readable real relief")
			ck(is_equal_approx(mat.get_shader_parameter("brick_microcontrast"),.32) and is_equal_approx(mat.get_shader_parameter("brick_ao_strength"),.80),"local microscopic detail only")
			ck(is_equal_approx(mat.get_shader_parameter("brick_joint_depth"),.12),"local recess depth only")
	var masonry:ShaderMaterial=load("res://assets/materials/temple_structure/masonry.tres")
	var infill:ShaderMaterial=load("res://assets/materials/temple_structure/brick_infill.tres")
	var brick_count:=0;var infill_count:=0;var outside_count:=0
	var representative:Node=null
	for n in church.get_node("Structure").find_children("*","",true,false):
		if n is MeshInstance3D and n.mesh and n.name!="Stonework":
			for i in n.mesh.get_surface_count():
				if n.get_active_material(i)==masonry:
					brick_count+=1
					if representative==null:representative=n
		elif n is CSGPrimitive3D or n is CSGPolygon3D:
			if n.material==infill:infill_count+=1
	var zone=current_scene.find_child("Exterior stone",true,false)
	for n:MultiMeshInstance3D in zone.find_children("*","MultiMeshInstance3D",true,false):
		if n.multimesh.mesh.surface_get_material(0)==masonry:outside_count+=n.multimesh.instance_count
	ck(brick_count==48 and infill_count==37 and outside_count==26,"all matched masonry shells and exterior dressing active")
	ck(representative!=null,"representative structural wall found")
	if representative:
		var live_wall:Dictionary=await bridge.read_node(representative)
		ck(not live_wall.is_empty() and not live_wall.has("error"),"runtime MCP read actual structural masonry")
	var live_zone:Dictionary=await bridge.read_node(zone)
	ck(not live_zone.is_empty() and not live_zone.has("error"),"runtime MCP read actual exterior dressing")
	print("MASONRY_COUNTS ",brick_count," walls / ",infill_count," infills / ",outside_count," exterior dressings")
	for n in [story,stone,church.get_node("Lighting/ApseApertureKey")]:
		var live:Dictionary=await bridge.read_node(n)
		ck(not live.is_empty() and not live.has("error"),"runtime MCP read actual "+str(n.name))
	ck(prefs.call("get_render_quality_status").get("requested",1)==1,"Low profile active")
	print("GLAZING_RESULT ",checks," checks, failures=",failures)
	bridge.socket.close();bridge=null;glass=null;trim=null;rose=null;lance=null;story=null;stone=null;church=null;masonry=null;infill=null;representative=null;zone=null
	change_scene_to_file("res://scenes/ui/main_menu/main_menu.tscn");await scene_changed
	for i in 15:await process_frame
	current_scene.queue_free()
	for i in 8:await process_frame
	quit(0 if failures==0 else 1)
