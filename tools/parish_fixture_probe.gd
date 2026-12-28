extends SceneTree
var checks=0
var failures=0
func ck(b:bool,label:String):
 checks+=1
 if not b:failures+=1;print("FIXTURE_FAIL ",label)
func _initialize():call_deferred("_go")
func _go():
 var bridge = load("res://tools/tape_mcp_probe.gd").new()
 for i in 12:await process_frame
 ck(await bridge.open(root),"runtime MCP")
 var prefs=root.get_node("TapePreferences");prefs.call("set_render_profile",1,false)
 var state=root.get_node("GameState");state.call("reset_game");state.set("day",1);state.set("phase",0)
 state.set("has_entered_church",true);state.set("skip_day_spawn",true);state.call("_load_tasks_for_day",1)
 change_scene_to_file("res://main.tscn");await scene_changed
 for i in 30:await process_frame
 var church=current_scene.get_node("Храм/Здание")
 var mats={}
 for n in church.get_node("Structure").find_children("*","",true,false):
  if n is CSGPrimitive3D and n.material and "timber_" in n.material.resource_path:
   var p=n.material.resource_path;mats[p]=mats.get(p,0)+1;ck(n.use_collision,"preserved "+str(n.name));print("WOOD ",n.name," ",p)
 ck(mats.size()==4 and mats.values().reduce(func(a,b):return a+b,0)==14,"14 physical timber bindings")
 for p in mats.keys():
  var mat=load(p)
  for key in ["pigment","relief","orm"]:
   var t=mat.get_shader_parameter(key);ck(t is Texture2D,"real registered "+key)
  var names=[]
  for item in mat.shader.get_shader_uniform_list():names.append(item.name)
  print("WOOD_SHADER ",names)
  ck(names.size()>=8 and "grain_mode" in names and "orm" in names,"registered timber uniform list")
 var pews=current_scene.get_node("Храм/Мебель/Скамьи")
 var pews_finished=0
 for row in pews.get_children():
  var matched=0
  for part in row.find_children("*","MeshInstance3D",true,false):
   if not part.mesh:continue
   for j in part.mesh.get_surface_count():
    var material=part.get_active_material(j)
    if material is ShaderMaterial and material.shader.resource_path.ends_with("parish_pew_atlas.gdshader"):
     matched+=1
  if matched>0:pews_finished+=1
 ck(pews_finished==8,"eight nave benches with new atlas finish")
 print("PEWS ",pews_finished)
 var refectory=current_scene.get_node("Храм/Мебель/Скамья у окна/Модель")
 var oak_found=0
 for part in refectory.find_children("*","MeshInstance3D",true,false):
  if not part.mesh:continue
  for j in part.mesh.get_surface_count():
   var m=part.get_active_material(j)
   if m is ShaderMaterial and m.resource_name.ends_with("parish_pew"):oak_found+=1
 ck(oak_found>0,"refectory bench real timber")
 print("REFECTORY ",oak_found)
 var organ_material=load("res://assets/materials/temple_structure/parish_organ_oak.tres")
 var organ_count=0
 for part in current_scene.get_node("Храм").find_children("*","MultiMeshInstance3D",true,false):
  if part.multimesh and (part.material_override==organ_material or part.multimesh.mesh.surface_get_material(0)==organ_material):organ_count+=part.multimesh.instance_count
 ck(organ_count>0,"organ actual oak multiplies")
 print("ORGAN ",organ_count)
 var glass=load("res://assets/materials/chapel_glass.tres")
 var glass_count=0;var frame_count=0
 for pane in church.get_node("Structure").find_children("*","MeshInstance3D",true,false):
  if not pane.mesh:continue
  for slot in pane.mesh.get_surface_count():
   if pane.get_active_material(slot)!=glass:continue
   glass_count+=1
   var frame=pane.get_instance_shader_parameter("glass_frame")
   if frame is Vector4 and frame.z-frame.x>.05 and frame.w-frame.y>.05:frame_count+=1
 print("GLASS_FRAMES ",glass_count," ",frame_count)
 ck(glass_count>=30 and frame_count==glass_count,"all glazing receives geometry-fitted atlas frame")
 var story_pane=church.get_node("Structure/NaveAndApse/Nave_W1_p45")
 ck(story_pane.get_active_material(1)==glass,"story pane shader intact")
 ck(glass.get_shader_parameter("window_actor_atlas")!=null,"actor atlas intact")
 ck(glass.get_shader_parameter("lancet_atlas").get_size()==Vector2(512,1024),"actual lancet atlas dimensions")
 ck(glass.get_shader_parameter("rose_atlas").get_size()==Vector2(768,768),"actual rose atlas dimensions")
 var glass_names=[]
 for item in glass.shader.get_shader_uniform_list():glass_names.append(item.name)
 ck("lancet_atlas" in glass_names and "rose_atlas" in glass_names and "window_actor_atlas" in glass_names,"new glass shader uniforms")
 for path in ["masonry","brick_infill","flags"]:
  var scan=load("res://assets/materials/temple_structure/"+path+".tres")
  var gain=scan.get_shader_parameter("pigment_gain")
  ck((path=="flags" and (gain==null or gain==Vector3.ONE)) or (path!="flags" and gain.x<.76 and gain.z<.82),"wall only pigment gain "+path)
  if path!="flags":
   ck(scan.get_shader_parameter("pigment").resource_path.ends_with("refboard_world/church_masonry_color.png"),"original brick color restored "+path)
   ck(scan.get_shader_parameter("relief").resource_path.ends_with("Wall_Brick_A_Normal_1K.png"),"original brick normal restored "+path)
   ck(scan.get_shader_parameter("orm").resource_path.ends_with("Wall_Brick_A_ORM_1k.png"),"original brick ORM restored "+path)
   ck(is_equal_approx(scan.get_shader_parameter("span_metres"),6.),"original physical brick scale with continuous UV "+path)
 var stone=church.get_node("Structure/Stonework")
 var trim=load("res://assets/materials/temple_structure/trim.tres")
 var reference=church.get_node("Structure/EntranceTower/NarthexPost_-3_6")
 var refarch=church.get_node("Structure/EntranceTower/Narthex_Arch_Center")
 ck(reference.get_active_material(0)==trim and refarch.get_active_material(1)==trim,"reference column and arch material")
 var column_surface=-1
 for slot in stone.mesh.get_surface_count():
  if stone.mesh.surface_get_material(slot)==trim:column_surface=slot
 ck(column_surface>=0,"clustered shaft stone uses exact reference trim")
 if column_surface>=0:
  var arr=stone.mesh.surface_get_arrays(column_surface)
  var uvlo=Vector2(INF,INF);var uvhi=-uvlo
  for uv in arr[Mesh.ARRAY_TEX_UV]:uvlo=uvlo.min(uv);uvhi=uvhi.max(uv)
  ck(uvhi.x-uvlo.x>.3 and uvlo.y>=.001 and uvhi.y<=.374,"column metric chart stays in original post UV strip")
  ck(arr[Mesh.ARRAY_TANGENT].size()>0,"column trim tangent frame exists")
  print("COLUMN_REFERENCE ",trim.resource_path," generated shaft vertices ",arr[Mesh.ARRAY_VERTEX].size()," UV ",uvlo," ",uvhi)
 var doors=church.get_node("Structure/Doors").get_children()
 doors.append(current_scene.get_node("Жилое крыло/Вход в спальню/Дверь"))
 var leaves=0;var frames=0
 for door in doors:
  if not door.has_method("set_open_immediate"):continue
  var fr=door.get_active_material(0)
  ck(fr is ShaderMaterial and fr.shader.resource_path.ends_with("parish_door.gdshader"),"rebuilt door frame "+str(door.name))
  frames+=1
  var count=0
  var original_rot=[]
  for n in door.get_children():
   if not n is MeshInstance3D or n.name.ends_with("_Frame"):continue
   var m=n.get_active_material(0)
   ck(m is ShaderMaterial and m.shader.resource_path.ends_with("parish_door.gdshader"),"rebuilt leaf "+str(n.name))
   if m is ShaderMaterial:
    ck(m.get_shader_parameter("finish_atlas").get_width()==1024 and m.get_shader_parameter("wood_relief")!=null and m.get_shader_parameter("base_orm")!=null,"paired PBR maps "+str(n.name))
    print("DOOR_FINISH ",door.name,"/",n.name," ",m.get_shader_parameter("finish_atlas").resource_path)
   ck(n.find_children("*","StaticBody3D",true,false).size()>0,"leaf collision exists "+str(n.name))
   original_rot.append([n,n.rotation.y]);count+=1
  leaves+=count
  var initial=door.is_open
  door.set_open_immediate(not initial)
  for entry in original_rot:ck(not is_equal_approx(entry[0].rotation.y,entry[1]),"leaf pivots still swing "+str(entry[0].name))
  door.set_open_immediate(initial)
  for entry in original_rot:ck(is_equal_approx(entry[0].rotation.y,entry[1]),"leaf pivots restore "+str(entry[0].name))
  var live:Dictionary=await bridge.read_node(door)
  ck(not live.is_empty() and not live.has("error"),"runtime MCP read actual door "+str(door.name))
 ck(frames==5 and leaves==7,"all five active temple door nodes, seven leaves")
 print("DOOR_COUNTS ",frames," frames / ",leaves," leaves")
 for type in ["a","b","c","d"]:
  var t=load("res://assets/textures/parish_detail_2026/door_"+type+"_parish.png")
  ck(t is Texture2D and t.get_size()==Vector2(1024,1024),"all four atlas families available "+type)
 var lamp=stone.get_node("Side entry lantern")
 ck(lamp!=null,"side sconce installed")
 var sm=lamp.find_children("*","MeshInstance3D",true,false)
 ck(sm.size()==1,"new real lamp mesh")
 for mesh in sm:
  print("LAMP ",mesh.name," ",mesh.mesh.get_aabb()," ",mesh.mesh.get_surface_count())
  for i in mesh.mesh.get_surface_count():
   var m=mesh.get_active_material(i);print("LAMP_MAT ",m.resource_name," ",m.albedo_texture," ",m.normal_texture," ",m.emission_enabled)
 ck(stone.get_node("West portal lantern").scale.z>1.5,"west fitted to light")
 ck(stone.get_node("East portal lantern").scale.z>1.5,"east fitted to light")
 var gates=get_nodes_in_group("church_railings")
 ck(gates.size()==1,"gate controller")
 var main=gates[0].get_node("Main")
 for i in 2:
  var m=main.get_child(i).get_child(0) as MeshInstance3D
  var mat=m.get_active_material(0)
  print("GATE ",i," ",m.mesh.get_aabb()," ",m.position," ",m.scale," ",mat.resource_name)
  ck(mat.resource_name=="Cast entrance / weathered iron","new cast model leaf "+str(i))
  ck(mat.normal_enabled and mat.normal_texture!=null,"new leaf normal "+str(i))
  ck(m.mesh.get_faces().size()>1500,"high-detail model leaf "+str(i))
  ck(abs(m.mesh.get_aabb().size.x*m.scale.x-.998)<.001,"main gate width preserved")
 ck(main.get_child(2) is CollisionShape3D,"original front barrier")
 var rear=gates[0].get_node("Churchyard")
 ck(rear.get_child(2) is CollisionShape3D and rear.get_child(0).get_node_or_null("Задвижка")!=null,"rear bolt and collision preserved")
 var actual:Dictionary=await bridge.read_node(lamp)
 ck(not actual.is_empty() and not actual.has("error"),"MCP read live model")
 ck(prefs.call("get_render_quality_status").get("requested",1)==1,"Low profile selected")
 print("FIXTURE_RESULT ",checks," checks, failures=",failures)
 bridge.socket.close();bridge=null
 change_scene_to_file("res://scenes/ui/main_menu/main_menu.tscn");await scene_changed
 for i in 12:await process_frame
 current_scene.queue_free()
 organ_material=null;glass=null;story_pane=null;trim=null;reference=null;refarch=null;doors=[];mats.clear();pews=null;refectory=null;church=null;stone=null;lamp=null;gates=[];main=null;rear=null;sm=[]
 for i in 8:await process_frame
 quit(0 if failures==0 else 1)
