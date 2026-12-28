extends SceneTree
var checks := 0
var fails := 0

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: fails += 1
	print("ROOM_FINISH ", "ok " if ok else "FAIL ", label)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var state := root.get_node("GameState")
	state.call("reset_game")
	state.set("day",1)
	state.set("phase",0)
	state.set("has_entered_church",true)
	state.set("skip_day_spawn",true)
	state.call("_load_tasks_for_day",1)
	var mcp = load("res://tools/tape_mcp_probe.gd").new()
	check(await mcp.open(root),"actual runtime MCP")
	var world := (load("res://main.tscn") as PackedScene).instantiate() as Node3D
	root.add_child(world)
	current_scene=world
	world.get_node("Игрок").process_mode = Node.PROCESS_MODE_DISABLED
	for i in 12: await physics_frame
	var room := world.get_node("Жилое крыло/Спальня") as Node3D
	var north := room.get_node("Обстановка/NorthWallFinish") as MeshInstance3D
	var east := room.get_node("Обстановка/EastWallFinish") as MeshInstance3D
	var west := room.get_node("WestWallFinish") as MeshInstance3D
	var south := room.get_node("SouthWallFinish") as MeshInstance3D
	var arch:=world.get_node("Храм/Здание/Structure/EastWing")
	var ceiling := arch.get_node("Ceiling_EastWing") as CSGBox3D
	var hall := world.get_node("Жилое крыло/Коридор/ParishStonePartitionFinish") as MeshInstance3D
	var ref_wall := arch.get_node("EW_West_Cell") as CSGBox3D
	var originals: Array[Material] = [north.get_active_material(0),north.get_active_material(1)]
	for mat in originals:
		var physical:=mat as BaseMaterial3D
		check(physical!=null and physical.albedo_texture!=null and physical.normal_enabled and physical.normal_texture!=null,"reference has original color and normal: %s"%mat.resource_name)
		print("ROOM_REFERENCE ",mat.resource_name," ",physical.albedo_texture.resource_path," ",physical.normal_texture.resource_path)
	for wall: MeshInstance3D in [north,east,west,south]:
		check((await mcp.read_node(wall)).get("class")=="MeshInstance3D","MCP actual "+str(wall.name))
		check(wall.mesh.get_surface_count()==2 and wall.get_active_material(0)==originals[0] and wall.get_active_material(1)==originals[1],str(wall.name)+" exact both active north wall materials")
		for i in 2:
			var arr:=wall.mesh.surface_get_arrays(i)
			var vs:PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
			var uvs:PackedVector2Array=arr[Mesh.ARRAY_TEX_UV]
			var valid:=uvs.size()==vs.size()
			if wall in [west,south]:
				for j in vs.size():
					var want:=Vector2((vs[j].z if wall==west else vs[j].x)*.72+(12.937 if wall==west else 4.142),-vs[j].y*.72)
					valid = valid and uvs[j].distance_to(want) < .00004
			check(valid,str(wall.name)+" metric UV surface "+str(i))
	check((await mcp.read_node(ceiling)).get("class")=="CSGBox3D","MCP actual original timber ceiling")
	var cap:=ceiling.material as ShaderMaterial
	check(room.get_node_or_null("StoneCeilingFinish")==null,"no bedroom stone ceiling overlay remains")
	check(cap!=null and cap.resource_path.ends_with("timber_ceiling.tres") and cap.get_shader_parameter("pigment").resource_path.ends_with("parish_planks_color.jpg") and cap.get_shader_parameter("relief") is Texture2D and cap.get_shader_parameter("orm") is Texture2D,"original timber ceiling real color/normal/ORM")
	check(ceiling.use_collision,"original ceiling collision remains")
	check((await mcp.read_node(hall)).get("class")=="MeshInstance3D","MCP live hall stone finish")
	var masonry:=hall.get_active_material(0) as ShaderMaterial
	check(masonry==ref_wall.material and masonry.resource_path.ends_with("brick_infill.tres"),"corridor uses same exact material as existing church wall")
	check(masonry.get_shader_parameter("pigment") is Texture2D and masonry.get_shader_parameter("relief") is Texture2D and masonry.get_shader_parameter("orm") is Texture2D,"hall church color/normal/ORM material")
	check(hall.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"original hall wall is retained as shadow caster")
	for z in [-8.84,-7.,-4.9,-4.,-3.1,-.7,.7,1.8,2.84]:
		for y in [.25,2.1,3.2]:
			check(_panel_hit(hall,Vector3(8.7,y,z),Vector3.RIGHT,.5),"stone covers solid corridor wall %s/%s"%[y,z])
	for z in [-6.25,-5.6,-4.95,-.65,0.,.65]:
		for y in [.25,1.3,2.49]:
			check(not _panel_hit(hall,Vector3(8.7,y,z),Vector3.RIGHT,.5),"stone does not enter doorway %s/%s"%[y,z])
		check(_panel_hit(hall,Vector3(8.7,2.7,z),Vector3.RIGHT,.5),"lintel render over doorway %s"%z)
	for z in [-8.9,2.9]:
		check(not _panel_hit(hall,Vector3(8.7,1.7,z),Vector3.RIGHT,.5),"no overlay into external masonry %s"%z)
	var reading:=room.get_node("Обстановка/ReadingLamp") as MeshInstance3D
	var desk_slot:=world.get_node("Жилое крыло/Кабинет/Письменный стол/Настольная лампа") as Node3D
	var desk:=desk_slot.find_child("Lamp",true,false) as MeshInstance3D
	check((await mcp.read_node(reading)).get("class")=="MeshInstance3D" and (await mcp.read_node(desk)).get("class")=="MeshInstance3D","both actual lamp meshes inspected via MCP")
	check(desk.mesh==reading.mesh and desk.mesh.get_surface_count()==2,"desk uses identical bedroom lamp mesh base/stem/shade")
	for i in 2:
		check(desk.get_active_material(i)==reading.get_active_material(i),"lamp finish identical surface %s %s"%[i,reading.get_active_material(i).resource_name])
	var mesh_bounds:=desk.mesh.get_aabb()
	var foot:=mesh_bounds.get_center()
	foot.y=mesh_bounds.position.y
	var table:=desk_slot.get_parent() as Node3D
	var foot_in_table:=table.to_local(desk.to_global(foot))
	check(foot_in_table.distance_to(Vector3(-.51,.778,-.205))<.0004,"lamp sits flush on 778 mm desk at unchanged x/z")
	var top:=foot
	top.y=mesh_bounds.end.y
	var top_in_table:=table.to_local(desk.to_global(top))
	check(absf(top_in_table.y-(.778+mesh_bounds.size.y*1.03))<.0004 and top_in_table.y<1.23,"lamp scale stays physically plausible with original shade height")
	var desk_light:=world.get_node("Жилое крыло/Кабинет/Отблеск лампы") as OmniLight3D
	check((await mcp.read_node(desk_light)).get("class")=="OmniLight3D" and desk_light.position.distance_to(Vector3(6.52,1.16,-8.13))<.001 and desk_slot.find_children("*","Light3D",true,false).is_empty(),"existing light position unchanged; no duplicated lamp light")
	var footprint_clear:=true
	for i in 2:
		var verts:PackedVector3Array=desk.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]
		for v in verts:
			var p:=table.to_local(desk.to_global(v))
			footprint_clear=footprint_clear and absf(p.x)<.775 and absf(p.z)<.37 and p.y>=.777
	check(footprint_clear,"entire lamp fits desk top, no floating/buried geometry")
	print("ROOM_LAMP ",foot_in_table," top ",top_in_table," source scale ",desk.global_transform.basis.get_scale())
	for p in [Vector3(9.30,.6,-6.9), Vector3(9.30,1.8,-7.0),Vector3(9.30,.5,-4.25),Vector3(9.30,1.8,-4.25),Vector3(9.30,3.0,-5.6)]:
		check(_panel_hit(west,p,Vector3.LEFT,.5),"west wall actual art coverage %s"%p)
	for p in [Vector3(9.3,.50,-5.6),Vector3(9.3,1.25,-5.6),Vector3(9.3,2.29,-5.6)]:
		check(not _panel_hit(west,p,Vector3.LEFT,.5),"no panel across door %s"%p)
	for p in [Vector3(9.4,.65,-3.3),Vector3(12.0,1.7,-3.3),Vector3(14.55,3.2,-3.3)]:
		check(_panel_hit(south,p,Vector3.BACK,.5),"south wall actual art coverage %s"%p)
	check(not _panel_hit(north,Vector3(12,1.71,-8.7),Vector3.FORWARD,.5),"window opening art remains clear")
	var physical:=world.get_world_3d().direct_space_state
	var q:=PhysicsRayQueryParameters3D.create(Vector3(12,1.71,-8.77),Vector3(12,1.71,-9.23),1)
	check(physical.intersect_ray(q).is_empty(),"north window story ray unobstructed")
	q.collision_mask=4
	var guard:=physical.intersect_ray(q)
	check(not guard.is_empty() and str(guard.collider.name)=="NorthWindowGuard","original physical pane guard remains")
	for name: String in ["Part_X9_N","Part_X9_CellTop","Part_X9_Mid","Part_X9_KitTop","Part_X9_S","Part_CellKitchen","Ceiling_EastWing"]:
		var original:=arch.get_node(name) as CSGBox3D
		check(original.use_collision and original.material.resource_path.ends_with("timber_ceiling.tres" if name=="Ceiling_EastWing" else "timber_boards.tres"),"shared unchanged structural body %s"%name)
	check(room.find_children("*","CollisionShape3D",true,false).size()>0 and west.find_children("*","CollisionShape3D",true,false).is_empty() and hall.find_children("*","CollisionShape3D",true,false).is_empty(),"new finishes add no collision")
	for mesh: MeshInstance3D in [west,south,hall]:
		var inward := true
		for i in mesh.mesh.get_surface_count():
			var arr := mesh.mesh.surface_get_arrays(i)
			var p: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			for j in range(0,p.size(),3):
				inward = inward and (p[j+1]-p[j]).cross(p[j+2]-p[j]).dot(n[j]) < 0.0
		check(inward,str(mesh.name)+" clockwise nondegenerate faces towards room")
	check(absf(west.mesh.get_aabb().position.x-9.10)>.008 and absf(south.mesh.get_aabb().position.z+3.10)>.004 and absf(hall.mesh.get_aabb().position.x-8.90)>.004,"visible finish surfaces separated from substrate by 10/5/5 mm")
	check(await world.call("ensure_sauna_ready"),"existing background sauna preload settled before test shutdown")
	print("ROOM_FINISH_RESULT ",checks-fails,"/",checks," failures=",fails)
	unload_current_scene()
	for i in 10: await process_frame
	quit(0 if fails==0 else 1)

func _panel_hit(mesh: MeshInstance3D, origin: Vector3, direction: Vector3, reach: float) -> bool:
	var faces := mesh.mesh.get_faces()
	for i in range(0,faces.size(),3):
		var hit: Variant = Geometry3D.ray_intersects_triangle(origin,direction,mesh.global_transform*faces[i],mesh.global_transform*faces[i+1],mesh.global_transform*faces[i+2])
		if hit is Vector3 and origin.distance_to(hit)<=reach:
			return true
	return false
