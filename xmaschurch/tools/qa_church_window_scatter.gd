extends SceneTree
var ok:=0
var fail:=0
func frames(n:int):
 for i in n:await process_frame
func test(value:bool,label:String):
 if value:ok+=1
 else: fail+=1;printerr("FAIL ",label)
func _initialize():call_deferred("go")
func go():
 await frames(3)
 var bridge:RefCounted=load("res://tools/tape_mcp_probe.gd").new();if not await bridge.open(root):printerr("NO MCP");quit(2);return
 var prefs:Node=root.get_node("TapePreferences");prefs.call("set_render_profile",1,false)
 var g:Node=root.get_node("GameState");g.call("reset_game");g.set("day",1);g.set("phase",0);g.set("has_entered_church",true);g.set("skip_day_spawn",true);g.call("_load_tasks_for_day",1)
 change_scene_to_file("res://main.tscn");await scene_changed;await frames(10)
 var world:Node=current_scene;var church:Node3D=world.get_node("Храм/Здание");var air:Node=world.get_node("WorldPracticalAir");var lighting:Node=world.get_node("Окружение/Небо и туман")
 test(air.get("_tracked").size()==4,"four original tracked effects")
 for item:Array in [["Apse","Apse_2_Rose",Vector3.BACK,2.8],["West","Nave_W1_m45",Vector3.RIGHT,7.2]]:
  var key:String=item[0];var pane:MeshInstance3D=church.get_node("Structure/NaveAndApse/"+item[1]);var inward:Vector3=item[2];var lamp:SpotLight3D=church.get_node("Lighting/"+key+"ApertureKey");var ray:MeshInstance3D=church.get_node(key+"WindowAir");var h:Vector3=ray.material_override.get_shader_parameter("half_box");var radii:Vector2=ray.material_override.get_shader_parameter("start_radius");var reach:=h.y*2.
  var pts:PackedVector3Array=pane.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX];var bounds:=AABB(church.to_local(pane.to_global(pts[0])),Vector3.ZERO);for p:Vector3 in pts:bounds=bounds.expand(church.to_local(pane.to_global(p)))
  var center:Vector3=church.to_local(ray.to_global(Vector3(0.,-h.y,0.)));var finish:Vector3=church.to_local(ray.to_global(Vector3(0.,h.y,0.)));var glass_end:Vector3=bounds.get_center()+inward*(absf(inward.dot(bounds.size))*.5)
  test(center.distance_to(glass_end+inward*.012)<.001,key+" start 12mm inside actual pane")
  test(ray.global_basis.y.normalized().dot(-lamp.global_basis.z.normalized())>.999,key+" axis")
  test(ray.global_basis.x.dot(inward)<.001 and ray.global_basis.z.dot(inward)<.001,key+" plane anchored to glass")
  test(ray.global_basis.z==Vector3.UP,key+" pane vertical")
  test(center.distance_to(lamp.position)<.001,key+" lamp same glass point")
  test(radii.x<absf(ray.global_basis.x.dot(bounds.size))*.5 and radii.y<bounds.size.y*.5,key+" cross-section within aperture")
  test(finish.y<0.,key+" axis reaches floor")
  test(lamp.spot_range>=reach-.001,key+" source range reaches the beam")
  var round_aperture:bool=ray.material_override.get_shader_parameter("round_aperture")
  if key=="Apse":
   test(round_aperture and absf(radii.x-radii.y)<.001,"real rose circular section")
   test(absf(center.y-8.839)<.005 and center.z < -11.9,"upper rose not old lower glass")
   var axis:Vector3=ray.global_basis.y.normalized()
   var landing:=center+axis*(center.y-.06)/-axis.y
   test(absf(landing.x)<.01 and absf(landing.z+5.)<.015,"near nave aim")
   test(center.distance_to(landing)>10.0 and center.distance_to(landing)<12.0,"physical beam axis shorter")
   test(reach>13.0 and reach<15.0 and finish.z<0.,"all ray envelope stays in nave before south wall")
   var ds:=church.get_world_3d().direct_space_state;await physics_frame
   for shift:float in [-radii.y*.70,0.,radii.y*.70]:
    var from:=center+Vector3.UP*shift+axis*.08
    var end:=from+axis*reach
    var q:=PhysicsRayQueryParameters3D.create(from,end,1)
    q.hit_from_inside=true
    var hit:=ds.intersect_ray(q)
    print("CEM_FLOOR offset=",shift," hit=",hit.get("position",Vector3.INF)," collider=",hit.get("collider","none"))
    test(not hit.is_empty() and absf(hit.position.y)<.35 and hit.position.z>=-7.5 and hit.position.z<=-3.0,"physical floor collision at rose ray "+str(shift))
  else:
   test(not round_aperture and center.distance_to(Vector3(-5.958641,3.,-4.5))<.001,"west untouched origin and shape")
   test(reach>10. and reach<10.2,"west beam shorter")
  test(ray.material_override.get_shader_parameter("extinction")<=.03,key+" low scattering density")
  test(ray.material_override.get_shader_parameter("peak_alpha")<=.056,key+" reduced haze opacity")
  test(ray.material_override.get_shader_parameter("end_fade")<=.38,key+" gradual axial fade")
  test(ray.material_override.get_shader_parameter("finish_radius").x>radii.x+.20,key+" broad diffusion")
  test(lamp.light_specular<.30 and lamp.shadow_blur>1.5 and lamp.spot_attenuation>1.5,key+" weaker specular softer resolved shadow")
  test(lamp.light_volumetric_fog_energy==0. and not ray.has_node("LightScattering"),key+" no floating native ellipsoid")
  test(ray.layers!=0 and not ray.is_in_group("local_proxy_swaps"),key+" no quality swap")
  test(ray.material_override.shader.resource_path.ends_with("window_aperture_shaft.gdshader"),key+" localized shader")
  var im:Image=lamp.light_projector.get_image();test(im.get_size()==Vector2i(64,64),key+" actual transmission cookie")
  var c:=im.get_pixel(32,32);test(c.v>.1 and im.get_pixel(0,0).v<.005,key+" cookie confines light")
  if key=="Apse":
   test(im.get_pixel(5,5).v<.005 and im.get_pixel(32,8).v>.015,"rose photo mask circular not rectangle")
   print("CEM_COOKIE ",im.get_pixel(5,5)," ",im.get_pixel(32,8)," ",im.get_pixel(32,32))
  if key=="West":test(im.get_pixel(10,32).v<.005,key+" no circular rose outside slit")
  test(not(await bridge.read_node(ray)).is_empty(),key+" runtime MCP reads beam")
  test(not(await bridge.read_node(lamp)).is_empty(),key+" runtime MCP reads real light")
  print("CEM_GEOM ",key," start=",center," end=",finish," pane_bounds=",bounds," radii=",radii," light=",lamp.light_energy," cookie_center=",c," visible=",ray.visible)
 for phase:int in [0,1,2]:
  g.call("set_phase",phase);lighting.call("snap_to_phase");await frames(220)
  var bounce:Light3D=church.get_node("Lighting/ApseDayLight");var console:Light3D=church.get_node("Lighting/ConsoleDayBounce")
  test(bounce.light_energy<=.401 and console.light_energy<=.421,"soft day bounce")
  test(phase==0 or (bounce.light_energy<.002 and console.light_energy<.002),"day bounce off at dusk/night")
  for item:Array in [["Apse",2.8],["West",7.2]]:
   var key:String=item[0];var light:SpotLight3D=church.get_node("Lighting/"+key+"ApertureKey");var ray:MeshInstance3D=church.get_node(key+"WindowAir");var want:float=[1.,.38,0.][phase];var gain:float=ray.get_instance_shader_parameter("strength")
   test(absf(light.light_energy-item[1]*want)<.02,key+" light phase "+str(phase))
   test(absf(gain-want)<.012,key+" exact beam fade "+str(phase))
   test(ray.visible==(phase!=2) and ray.get_node("ApertureDust").emitting==(phase!=2),key+" phase visibility")
   print("CEM_PHASE ",phase," ",key," gain=",gain," energy=",light.light_energy," visible=",ray.visible)
 g.set("day",2);g.set("day2_stage",0);g.call("set_phase",0);lighting.call("snap_to_phase");await frames(40)
 for item:Array in [["Apse",2.8],["West",7.2]]:
  var key:String=item[0];var lamp:Light3D=church.get_node("Lighting/"+key+"ApertureKey");var ray:MeshInstance3D=church.get_node(key+"WindowAir")
  test(absf(lamp.light_energy-float(item[1])*.60)<.01,key+" overcast actual light reduced")
  test(absf(float(ray.get_instance_shader_parameter("strength"))-.60)<.01,key+" overcast proxy follows light")
  print("CEM_OVERCAST ",key," energy=",lamp.light_energy)
 g.set("day2_stage",3);lighting.call("snap_to_phase");await frames(40)
 for item:Array in [["Apse",2.8],["West",7.2]]:
  var key:String=item[0];var lamp:Light3D=church.get_node("Lighting/"+key+"ApertureKey")
  test(absf(lamp.light_energy-float(item[1]))<.01,key+" overcast released after duties")
 for item:Array in [["Жилое крыло/Кухня/KitchenWindowAir",2.75],["Жилое крыло/Спальня/LateWindowAir",2.70]]:
  var beam:MeshInstance3D=world.get_node(item[0]);test(beam.material_override.shader.resource_path.ends_with("local_scatter.gdshader"),"other rooms shader unchanged");test((beam.mesh as BoxMesh).size.y>0.,"other room present")
 print("CEM_RESULT pass=",ok," fail=",fail);world.queue_free();await frames(8);if bridge.socket:bridge.socket.close();bridge.socket=null
 bridge=null;await load("res://tools/qa_scene_lifecycle.gd").settle(self,true);quit(0 if fail==0 else 1)
