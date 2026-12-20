extends Node

var world: Node3D
var failures := 0

func _ready() -> void:
	GameState.reset_game()
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState._load_tasks_for_day(2)
	world = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(world)
	await get_tree().create_timer(.2).timeout
	var porch := world.get_node("Двор/Сруб/Крыльцо") as Node3D
	var izba := world.get_node("Двор/Сруб/Изба").find_child("Cabin One", true, false) as MeshInstance3D
	var joint := porch.get_node("Притвор фасада") as MeshInstance3D
	var door := porch.get_node("Вход в баню/Door").find_child("SM_Cabin_Door_Realistic_Low", true, false) as MeshInstance3D
	var hood := porch.get_node("Труба/Оголовок") as CSGBox3D
	var a: Array[MeshInstance3D] = [izba, joint, door]
	for m: MeshInstance3D in a:
		print("MESH ", m.get_path(), " ", porch.global_transform.affine_inverse() * (m.global_transform * m.get_aabb()))
	for y: float in [.47,.62,1.12,1.48,1.95,2.51]:
		for x: float in [.14,.52,.7,.82,.98,1.10,1.16,1.22,1.26,1.30,1.32,1.36,1.42,1.52,1.65]:
			var depths: Array = []
			for m: MeshInstance3D in a:
				var z := _closest_z(porch, m, x, y)
				depths.append(snappedf(z,.001) if is_finite(z) else "open")
			print("FRONT x=",x," y=",y," z=",depths)
	print("CAP ", hood.material.resource_path, " ", hood.position, " parent=", hood.get_parent().material.resource_path)
	for spec: Array in [
		["Жилое крыло/Спальня/Обстановка", ["BedsideTable","LiddedChest","ReadingLamp","WallKneeler","Skirting","CurtainRail","DadoRail"]],
		["Жилое крыло/Спальня/Кровать", ["IronFrame","Mattress","Pillow","Quilt"]],
		["Жилое крыло/Кухня/Рабочая зона", ["WorkShelf","ShelfBrackets","RoundedFridgeCabinet","PantryCarcass","Kettle"]],
		["Жилое крыло/Кухня/Обстановка", ["DiningTable","Worktop","Canopy","Stove","Sink"]],
		["Двор/Баня/Interior", ["BucketStool","SteamBench","WashDrain","EntryLantern","InteriorDoor","WetLamp","DryFloorGrate","WashWallRear","ShowerRiser","BirchLadle","FoldedTowels","Stove"]],
	]:
		var origin := world.get_node(spec[0])
		for n: String in spec[1]:
			var child := origin.find_child(n, true, false)
			if child:
				var box := _bounds(child)
				print("PROP ",child.name," ",box," TOP ",box.end.y)
	var space := world.get_world_3d().direct_space_state
	for at: Vector2 in [Vector2(14.32,-5.81),Vector2(9.68,-7.91),Vector2(12.2,-5.6),Vector2(14.32,2.05),Vector2(13.27,1.65)]:
		var rp := PhysicsRayQueryParameters3D.create(Vector3(at.x,.08,at.y),Vector3(at.x,-.3,at.y),1)
		var res := space.intersect_ray(rp)
		print("FLOOR ",at," ",res.get("position")," ",res.get("collider"))
	_check(hood.material == hood.get_parent().material, "porch cap material equals shaft")
	var bed := world.get_node("Жилое крыло/Спальня/Кровать") as Node3D
	var frame := bed.find_child("IronFrame", true, false)
	var feet := _bounds(frame)
	var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(13.04,.08,-5.40), Vector3(13.04,-.24,-5.40),1))
	_check(not floor_hit.is_empty() and absf(feet.position.y - floor_hit.position.y) <= .001,
		"iron foot / actual floor contact within 1 mm")
	var guard := world.get_node("Жилое крыло/Спальня/NorthWindowGuard") as StaticBody3D
	_check(guard.collision_layer == 4 and guard.collision_mask == 0, "NorthWindowGuard stays on layer 3 (bit 4), no outgoing mask")
	var plate := porch.get_node("Вход в баню/Door/CabinPull") as MeshInstance3D
	_check(plate is MeshInstance3D and plate.get_child_count() == 3, "new handle meshes are visual only")
	var body := porch.get_node("Вход в баню") as StaticBody3D
	_check(body.get_child_count() == 3 and body.collision_layer == 2, "existing porch entrance collision and markers")
	var panel_rear := (porch.global_transform.affine_inverse() * plate.global_transform * plate.get_aabb()).position.z
	var door_front := _closest_z(porch, door, .562, 1.485)
	_check(is_finite(door_front) and door_front + .002 >= panel_rear
		and absf(panel_rear - door_front) < .01, "handle plate seats on the actual leaf")
	var start := plate.global_position
	var attachment := plate.transform
	var events := world.get_node("События двора")
	events._set_door_open(true)
	await get_tree().create_timer(1.08).timeout
	_check(plate.transform.is_equal_approx(attachment) and plate.global_position.distance_to(start) > .15,
		"handle stays fixed to leaf and swings with the original story event")
	events._set_door_open(false)
	var min_slope := 1.0
	for y: float in [.62,1.12,1.48,1.95,2.51]:
		var a_z := _closest_z(porch, joint, 1.26, y)
		var b_z := _closest_z(porch, joint, 1.36, y)
		min_slope = minf(min_slope, b_z-a_z)
	_check(min_slope > .10 and is_finite(min_slope), "tapered casing overlaps the recessed facade over its height")
	var timber := world.find_child("Garden timber edging", true, false) as MeshInstance3D
	_check(timber and timber.material_override and timber.get_child_count() == 0, "garden timber is render-only")
	var roof := world.get_node("Двор/Баня/OuterRoof") as CSGBox3D
	_check(is_equal_approx((roof.material as BaseMaterial3D).normal_scale, .92), "lower bath roof retains the verified relief strength")
	var mitten := world.get_node("События двора/Mitten") as Node3D
	var mitten_bounds := _bounds(mitten)
	var pew := world.get_node("Храм/Мебель/Скамьи/Правая 4/Скамья/pew") as MeshInstance3D
	var seat_top := _top_at(pew, mitten_bounds.get_center())
	_check(mitten.is_visible_in_tree() and is_finite(seat_top)
		and absf(mitten_bounds.position.y - seat_top) < .001, "mitten visual sits on the original pew and story marker is unchanged")
	print("FINAL_WORLD_GEOMETRY_RESULT fails=", failures)
	get_tree().quit(mini(failures,1))


func _check(ok: bool, what: String) -> void:
	print("FINAL_WORLD_GEOMETRY ", "OK " if ok else "FAIL ", what)
	if not ok:
		failures += 1

func _bounds(root: Node) -> AABB:
	var has := false
	var b := AABB()
	var list := root.find_children("*","MeshInstance3D",true,false)
	if root is MeshInstance3D:
		list.append(root)
	for n in list:
		var m := n as MeshInstance3D
		if not m.mesh or not m.is_visible_in_tree(): continue
		var c := m.global_transform * m.get_aabb()
		b = b.merge(c) if has else c
		has = true
	return b

func _closest_z(porch: Node3D, mesh: MeshInstance3D, x: float, y: float) -> float:
	var best := -INF
	var matrix := porch.global_transform.affine_inverse() * mesh.global_transform
	for surface in mesh.mesh.get_surface_count():
		var points: Array = mesh.mesh.surface_get_arrays(surface)
		var v: PackedVector3Array = points[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = points[Mesh.ARRAY_INDEX] if points[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		for p in range(0, v.size() if idx.is_empty() else idx.size(),3):
			var v1 := matrix * v[p if idx.is_empty() else idx[p]]
			var v2 := matrix * v[p+1 if idx.is_empty() else idx[p+1]]
			var v3 := matrix * v[p+2 if idx.is_empty() else idx[p+2]]
			var hit: Variant = Geometry3D.segment_intersects_triangle(Vector3(x,y,1),Vector3(x,y,-1.5),v1,v2,v3)
			if hit != null:
				best = maxf(best, (hit as Vector3).z)
	return best


func _top_at(mesh: MeshInstance3D, point: Vector3) -> float:
	var lim := -INF
	for surface in mesh.mesh.get_surface_count():
		var a := mesh.mesh.surface_get_arrays(surface)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		for i in range(0, ix.size() if not ix.is_empty() else v.size(), 3):
			var p := mesh.global_transform * v[i if ix.is_empty() else ix[i]]
			var q := mesh.global_transform * v[i+1 if ix.is_empty() else ix[i+1]]
			var s := mesh.global_transform * v[i+2 if ix.is_empty() else ix[i+2]]
			var hit: Variant = Geometry3D.segment_intersects_triangle(point + Vector3.UP * .65, point - Vector3.UP * .4, p, q, s)
			if hit != null:
				lim = maxf(lim, (hit as Vector3).y)
	return lim
