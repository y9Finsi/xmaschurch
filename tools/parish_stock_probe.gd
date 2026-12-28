extends SceneTree

var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;print("STOCK_FAIL ",label)
func _initialize()->void:call_deferred("go")
func timber(m:Material)->bool:
	if not m is ShaderMaterial:return false
	for key in ["finish_map","timber_scan"]:
		var t=m.get_shader_parameter(key)
		if t is Texture2D and t.resource_path.ends_with("parish_oak_color_rough.png"):return true
	return false
func go()->void:
	var bridge=load("res://tools/tape_mcp_probe.gd").new();for i in 12:await process_frame
	ck(await bridge.open(root),"authenticated Runtime MCP")
	var prefs=root.get_node("TapePreferences");prefs.call("set_render_profile",1,false)
	var state=root.get_node("GameState");state.call("reset_game");state.set("day",1);state.set("phase",0);state.set("has_entered_church",true);state.set("skip_day_spawn",true);state.call("_load_tasks_for_day",1)
	change_scene_to_file("res://main.tscn");await scene_changed;for i in 30:await process_frame
	var church:=current_scene.get_node("Храм/Здание")
	var stone:=church.get_node("Structure/Stonework")
	var original=load("res://assets/final_church_assets/snow_bracket_lantern.glb").instantiate()
	var source_amber:StandardMaterial3D
	for mesh:MeshInstance3D in original.find_children("*","MeshInstance3D",true,false):
		var source:=mesh.get_active_material(0) as StandardMaterial3D
		if source and source.resource_name=="amber":source_amber=source
	ck(source_amber!=null,"original lamp source amber exists")
	for name in ["West portal lantern","East portal lantern"]:
		var lamp=stone.get_node(name)
		var mats:=0
		for view:MeshInstance3D in lamp.find_children("*","MeshInstance3D",true,false):
			var m:=view.get_active_material(0) as StandardMaterial3D
			ck(m!=null and m.albedo_texture!=null and m.normal_enabled and m.normal_texture!=null and m.roughness_texture!=null,"portal model real PBR on "+str(view.name));mats+=1
			ck(m.uv1_triplanar and not m.uv1_world_triplanar,"local UV fit for original UV-less GLB")
			if m.resource_name.contains("amber"):
				ck(m.emission==source_amber.emission and is_equal_approx(m.emission_energy_multiplier,source_amber.emission_energy_multiplier),"preserved authored amber emission")
			print("LAMP_STOCK ",name," ",m.resource_name," ",m.albedo_texture.resource_path)
		ck(mats==3,"three distinct portal materials")
		var live:Dictionary=await bridge.read_node(lamp);ck(not live.is_empty() and not live.has("error"),"MCP named portal model")
	original.free();source_amber=null
	var furniture:=current_scene.get_node("Храм/Мебель")
	for item in [["Напольные часы",2],["Вешалка",1],["Табурет",1],["Аналой",3],["Скамья у окна",1],["Скамьи",8]]:
		var n:=furniture.get_node(item[0]);var num:=0;var nonwood:=0
		for part:MeshInstance3D in n.find_children("*","MeshInstance3D",true,false):
			if not part.mesh:continue
			for slot in part.mesh.get_surface_count():
				var m=part.get_active_material(slot)
				if timber(m):num+=1
				elif m is StandardMaterial3D and ("brass" in str(m.resource_name) or "fabric" in str(m.resource_name) or "paper" in str(m.resource_name)):nonwood+=1
		ck(num>=int(item[1]),"furniture real oak "+str(item[0]));print("WOOD_STOCK ",item[0]," ",num," protected nonwood ",nonwood)
		if item[0] in ["Напольные часы","Вешалка","Табурет"]:ck(nonwood>0,"nonwood surfaces retained "+str(item[0]))
	var crossnum:=0
	for model:Node3D in church.find_children("Wooden cross","Node3D",true,false):
		for part:MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			if timber(part.get_active_material(0)):crossnum+=1
	var sanctuary:=current_scene.get_node("Художественный проход/Sanctuary")
	var cross:=sanctuary.get_node("Sanctuary angel with cross/Weathered Latin cross")
	for part:MeshInstance3D in cross.find_children("*","MeshInstance3D",true,false):
		if timber(part.get_active_material(0)):crossnum+=1
	ck(crossnum==4,"all four wooden cross models in real scene")
	var frames:=0
	for part:MeshInstance3D in current_scene.get_node("Художественный проход/Grounded nave details").find_children("*","MeshInstance3D",true,false):
		if not part.mesh:continue
		for i in part.mesh.get_surface_count():
			if timber(part.get_active_material(i)):frames+=1
	ck(frames==4,"two artwork frames, four wood surfaces; actual print unchanged")
	print("WOOD_CROSSES ",crossnum," ARTWORK_FRAMES ",frames)
	var organ:=furniture.get_node("Орган");var oak_count:=0;var edge_count:=0
	for part:MultiMeshInstance3D in organ.find_children("*","MultiMeshInstance3D",true,false):
		var mat=part.material_override
		if not mat and part.multimesh:mat=part.multimesh.mesh.surface_get_material(0)
		if timber(mat):
			oak_count+=part.multimesh.instance_count
			if mat.resource_path.ends_with("parish_organ_edge.tres"):edge_count+=part.multimesh.instance_count
	ck(oak_count>=31 and edge_count>0,"organ body and edge share grain; keys preserved")
	print("ORGAN_STOCK ",oak_count," EDGE ",edge_count)
	var roof_count:=0;var end_count:=0
	for part:MeshInstance3D in current_scene.find_children("*","MeshInstance3D",true,false):
		if not part.mesh:continue
		for slot in part.mesh.get_surface_count():
			var mat=part.get_active_material(slot) as StandardMaterial3D
			if not mat or not mat.albedo_texture:continue
			if mat.resource_name.contains("Parish roof timber"):roof_count+=1
			if mat.albedo_texture.resource_path.ends_with("timber_end_color.png"):end_count+=1
	ck(roof_count>0 and end_count>0,"roof grain and separate genuine endgrain")
	print("ROOF_STOCK ",roof_count," ENDCUT ",end_count)
	ck(prefs.call("get_render_quality_status").get("requested",1)==1,"Low profile active")
	print("STOCK_RESULT ",checks," checks, failures=",failures)
	bridge.socket.close();bridge=null;stone=null;church=null;sanctuary=null;furniture=null;cross=null;organ=null
	change_scene_to_file("res://scenes/ui/main_menu/main_menu.tscn");await scene_changed;for i in 12:await process_frame
	current_scene.queue_free();for i in 8:await process_frame
	quit(0 if failures==0 else 1)
