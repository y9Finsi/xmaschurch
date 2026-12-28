extends SceneTree
## Run with an isolated home, so game user settings and saves are not read or written:
## HOME="$sandbox" CFFIXED_USER_HOME="$sandbox" godot --headless --audio-driver Dummy \
##   --fixed-fps 60 --path . --script res://tools/kitchen_table_contract.gd -- "$sandbox"

const MODEL := "res://assets/world_rework_art/kitchen_table/wooden_table_02.glb"
const RETIRED := "res://assets/world_rework_art/final_rooms/dining_table.glb"
var checks:=0
var failures:=0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, label: String) -> void:
	checks+=1
	failures+=int(not ok)
	print("TABLE ","OK" if ok else "FAIL"," ",label)

func _meshes(p: Node3D) -> Array[Node]:
	var meshes := p.find_children("*", "MeshInstance3D", true, false)
	if p is MeshInstance3D: meshes.push_front(p)
	return meshes

func mesh(p: Node3D) -> MeshInstance3D:
	var found := _meshes(p)
	return found.front() as MeshInstance3D if found.size()==1 else null

func bounds(ref: Node3D, part: MeshInstance3D) -> AABB:
	return ref.global_transform.affine_inverse() * part.global_transform * part.get_aabb()

func tabletop(ref: Node3D, part: MeshInstance3D, pos: Vector3) -> float:
	var tf := ref.global_transform.affine_inverse() * part.global_transform
	var from := Vector3(pos.x,2.,pos.z)
	var to := Vector3(pos.x,0.,pos.z)
	var faces := part.mesh.get_faces()
	var high := -INF
	for ix in range(0,faces.size(),3):
		var hit: Variant = Geometry3D.segment_intersects_triangle(from,to,tf*faces[ix],tf*faces[ix+1],tf*faces[ix+2])
		if hit != null: high = maxf(high,hit.y)
	return high

func _surface(host: Node3D, table: Node3D, prop: Node3D, floor_height: float) -> void:
	check(prop != null,"%s prop exists" % str(host.name))
	if prop==null:return
	var contact := tabletop(host,mesh(table),prop.position)
	check(absf(contact-floor_height)<.005, "%s/%s supported on real triangles; y=%.5f" % [host.name,prop.name,contact])

func _kitchen(kitchen: Node3D, primary: bool) -> void:
	var table := kitchen.get_node("BreakfastTable") as Node3D
	check(table.scene_file_path==MODEL,"%s uses new table" % kitchen.get_path())
	var part := mesh(table)
	check(part != null, "shared table uses one mesh")
	if part==null:
		return
	var box := bounds(kitchen,part)
	check(box.position.distance_to(Vector3(-2.283671,0.,-4.001573)) < .001 and box.end.distance_to(Vector3(-1.596329,.758669,-2.818427)) < .001, "kitchen table extents retained %s" % box)
	_surface(kitchen,table,kitchen.get_node("Mug"),.758669)
	_surface(kitchen,table,kitchen.get_node("Plate"),.758669)
	check((kitchen.get_node("Chair") as Node3D).position.is_equal_approx(Vector3(-1.24,0.,-3.19)),"chair stays at its previous position")
	if not primary:return
	var material := part.get_active_material(0) as StandardMaterial3D
	check(part.mesh.get_surface_count()==1 and part.mesh.get_faces().size()/3==196, "196 triangles, 1 surface")
	check(material and material.albedo_texture and material.albedo_texture.get_size()==Vector2(512,512),"photographic color map")
	check(material and material.normal_enabled and material.normal_texture and material.normal_texture.get_size()==Vector2(512,512),"normal map from source")
	check(material and material.roughness_texture and material.ao_enabled and material.ao_texture and is_zero_approx(material.metallic),"ARM roughness / AO; wood is nonmetal")
	var shape := kitchen.get_node("ColTable/Shape") as CollisionShape3D
	check((shape.shape as BoxShape3D).size.is_equal_approx(Vector3(.67,.76,1.18)) and (shape.get_parent() as Node3D).position.is_equal_approx(Vector3(-1.94,.38,-3.41)),"collision shape and pivot unchanged")
	var pos := kitchen.to_global(Vector3(-1.94,.76,-3.41))
	var hit := kitchen.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(pos+Vector3.UP*.15,pos-Vector3.UP*.24,1))
	check(hit.get("collider")==shape.get_parent(),"physical ray hits retained ColTable")

func _has_retired(source:Node) -> bool:
	if source.scene_file_path == RETIRED or source.get_meta(&"dream3_source","")==RETIRED:return true
	for c in source.get_children():
		if _has_retired(c):return true
	return false

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	if args.is_empty() or not OS.get_user_data_dir().begins_with(args[0].path_join("")):
		push_error("Kitchen table contract requires an isolated HOME and its path argument")
		quit(2)
		return
	check(RenderingServer.get_rendering_device()==null,"CPU renderer; no GPU or focus")
	var opening := (load("res://scenes/dreams/dream_0.tscn") as PackedScene).instantiate()
	root.add_child(opening);current_scene=opening
	await physics_frame
	await physics_frame
	_kitchen(opening.get_node("Apartment/ServiceRooms/Kitchen"),true)
	check(opening.has_node("Apartment/CashTable/TableBlock") and opening.has_node("Apartment/Cash/CashTarget"),"unrelated hall table and cash intact")
	check(not _has_retired(opening),"Dream 0 no old active table")
	current_scene=null
	opening.queue_free()
	await process_frame
	var dream := (load("res://scenes/dreams/dream_3.tscn") as PackedScene).instantiate()
	root.add_child(dream);current_scene=dream
	await process_frame
	await physics_frame
	var host: Node3D=dream.get_node("StoryStage")
	var points: Dictionary=host.get("points")
	for key in [&"NewYear",&"Dinner",&"EmptyHall"]:
		var kit:= (points[key] as Node3D).find_child("Kitchen",true,false) as Node3D
		check(kit!=null,"%s same apartment cutaway" % key)
		if kit:_kitchen(kit,false)
	var dinner:= points[&"Dinner"] as Node3D
	var supper:=dinner.get_node("SupperTable") as Node3D
	check(supper.get_meta(&"dream3_source","")==MODEL,"supper uses new table")
	var part:=mesh(supper)
	check(part!=null and part.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,"supper retains authored shadow setting")
	check(bounds(dinner,part).size.distance_to(Vector3(1.400018,.75,.843846)) < .001,"supper original size")
	_surface(dinner,supper,dinner.get_node("ColdPlate"),.75)
	var garages: Array[Node3D]=[points[&"TheFirstDrink"]]
	for station:Node3D in (points[&"RepeatedGarages"] as Node3D).find_children("Station*","Node3D",false,false):
		garages.append(station)
	check(garages.size()==15,"first garage and 14 repeated bays")
	for garage: Node3D in garages:
		var table:=garage.get_node("Table") as Node3D
		check(table.get_meta(&"dream3_source","")==MODEL and bounds(garage,mesh(table)).size.distance_to(Vector3(1.306683,.7,.78759)) < .001,"%s new mesh and preserved footprint" % garage.name)
		_surface(garage,table,garage.get_node("Bottle"),.70)
		_surface(garage,table,garage.get_node("ShotGlass"),.70)
	var first:=garages[0]
	check(not _has_retired(dream),"Dream 3 no old active table")
	var bottle:=first.get_node("Bottle") as Node3D
	var rest:=bottle.transform
	var glass:=first.get_node("ShotGlass") as Node3D
	var stream:=first.get_node("StreamIntoTheShot") as MeshInstance3D
	first.show()
	host.call("apply_story_cue",&"first_pour")
	check(host.call("memory_action_pending",&"FirstDrink"),"real pour cue started existing tween")
	for i in 45:
		first.show()
		await process_frame
	host.call("_align_first_pour")
	var rim:=glass.to_global(Vector3(0,.117,0))
	var stream_end:=stream.global_position+stream.global_basis.y*.5
	check(stream.visible and stream_end.distance_to(rim)<.005,"animated stream terminates inside unchanged shot glass")
	for i in 75: await process_frame
	check(not host.call("memory_action_pending",&"FirstDrink") and bottle.transform.is_equal_approx(rest) and not stream.visible,"bottle returns to original point; stream clears")
	current_scene=null
	dream.queue_free()
	await process_frame
	await process_frame
	print("TABLE RESULT checks=%s failures=%s" %[checks,failures])
	quit(int(failures!=0))
