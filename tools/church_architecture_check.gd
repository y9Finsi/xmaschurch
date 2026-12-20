extends Node
## Player/collision and rendered-mesh regressions; use the real main scene.
## Work on an isolated project copy when running this test alongside the editor.

const WORLD := preload("res://main.tscn")
var architecture: Node3D
var space: PhysicsDirectSpaceState3D
var misses := PackedStringArray()
var checks := 0


func _ready() -> void:
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	var world := WORLD.instantiate() as Node3D
	add_child(world)
	world.get_node("Игрок").process_mode = Node.PROCESS_MODE_DISABLED
	architecture = world.get_node("%Здание/Structure")
	await get_tree().create_timer(.25).timeout
	space = world.get_world_3d().direct_space_state
	_foundation()
	_approaches()
	_vault_and_roof()
	_bedroom_glass()
	for miss in misses:
		push_error(miss)
	print("ARCHITECTURE_RESULT checks=", checks, " fails=", misses.size())
	get_tree().quit(1 if not misses.is_empty() else 0)


func _foundation() -> void:
	for p in [
		Vector2(-6.67,-4.5), Vector2(6.67,9), Vector2(0,-12.75),
		Vector2(4.03,12.75), Vector2(-10.38,0), Vector2(-8,3.44),
		Vector2(15.38,-6), Vector2(12,-9.42), Vector2(11.2,3.35)
	]:
		_near(_ray_y(p,-.17,-.48), -.20, .015, "Yard foot contact %s" % p)
	for points in [
		[Vector3(6.36,-.009,10),Vector3(5.55,-.009,10)],
		[Vector3(.85,-.009,-12.45),Vector3(.85,-.009,-11.7)],
		[Vector3(-10.25,-.009,1.1),Vector3(-9.7,-.009,1.1)],
		[Vector3(15.25,-.009,-7),Vector3(14.7,-.009,-7)],
		[Vector3(12,-.009,-9.25),Vector3(12,-.009,-8.7)]
	]:
		_expect(not _ray(points[0],points[1]).is_empty(), "Foundation opening: %s" % points[0])
	for p in [Vector2(0,9),Vector2(1,-4),Vector2(-2.4,4),Vector2(3,-6)]:
		_near(_ray_y(p,.12,-.05), 0, .0025, "Unchanged nave floor %s" % p)


func _approaches() -> void:
	for p: Vector3 in [
		Vector3(0,0,12.4), Vector3(0,-.0777,13.15), Vector3(0,-.1888,13.7),
		Vector3(7.5,0,3.4), Vector3(7.5,-.0636,3.95), Vector3(7.5,-.1869,4.5),
		Vector3(6.27,-.2,3.95), Vector3(8.73,-.2,3.95),
		Vector3(9.83,-.2,4.2), Vector3(5.3,0,3.05)
	]:
		_near(_ray_y(Vector2(p.x,p.z),.18,-.32), p.y, .012, "Player surface at %s" % p)


func _vault_and_roof() -> void:
	for z in [-6.0,0.0]:
		for x in [-5.66,-4.3,-2.8,-1.6,-.7,0,.7,1.6,2.8,4.3,5.66]:
			_expect(not _ray(Vector3(x,5.81,z), Vector3(x,11.83,z)).is_empty(),
				"Open vault collision joint at %s" % Vector2(x,z))
	var nave := "NaveAndApse/"
	var tower := "EntranceTower/"
	var roofs := [nave+"Roof_Front", nave+"Roof_Mid", nave+"Roof_Back"]
	var vaults := [nave+"Vault_3", nave+"Vault_-3", nave+"Vault_-9"]
	for z in [-6.0,0.0]:
		_mesh_section(roofs, Vector2(-6.20,z), Vector2(6.20,z), 249, "Main roof end lap")
		_mesh_section(vaults, Vector2(-5.97,z), Vector2(5.97,z), 240, "Vault bay joint")
	_mesh_section(roofs, Vector2(0,-11.98), Vector2(0,5.98), 226, "Main ridge")
	_mesh_section([roofs[2]], Vector2(-5.8,-12.26), Vector2(5.8,-12.26), 25, "Apse overhang")
	_mesh_section([roofs[0]], Vector2(-5.8,6.26), Vector2(5.8,6.26), 25, "Nave-front overhang")
	_mesh_section([tower+"Narthex_Roof_W"], Vector2(-3.09,6.02), Vector2(-3.09,11.98), 76, "Tower west roof")
	_mesh_section([tower+"Narthex_Roof_E"], Vector2(3.09,6.02), Vector2(3.09,11.98), 76, "Tower east roof")
	_mesh_section(["EastWing/Roof_EastWing_1","EastWing/Roof_EastWing_2"],
		Vector2(6.02,-3), Vector2(14.98,-3), 181, "Rectory roof")
	_mesh_section(["OrganChapel/Organ_Roof"], Vector2(-6.04,-2.98), Vector2(-6.04,2.98), 76, "Chapel roof")


func _bedroom_glass() -> void:
	# The Day 1 window scare needs a sightline through glass (layer 1), but
	# the player still needs the separate physical blocker (layer 3 / mask 4).
	for x in [11.2,12.0,12.8]:
		for y in [1.05,1.71,2.46]:
			var a := Vector3(x,y,-8.77)
			var b := Vector3(x,y,-9.23)
			var hit := _ray(a,b,4)
			_expect(_ray(a,b).is_empty(), "Blocked bedroom sightline at %s" % a)
			_expect(not hit.is_empty() and hit.collider.name == &"NorthWindowGuard",
				"Missing physical bedroom glass at %s" % a)


func _mesh_section(paths: Array, start: Vector2, end: Vector2, count: int, label: String) -> void:
	var faces := PackedVector3Array()
	for path in paths:
		var part := architecture.get_node(path) as MeshInstance3D
		for point in part.mesh.get_faces():
			faces.push_back(part.global_transform * point)
	for i in count:
		var p := start.lerp(end, float(i) / (count - 1))
		var origin := Vector3(p.x,32,p.y)
		var covered := false
		for j in range(0,faces.size(),3):
			var a := faces[j]
			var b := faces[j+1]
			var c := faces[j+2]
			if p.x < minf(a.x,minf(b.x,c.x)) - .000005 or p.x > maxf(a.x,maxf(b.x,c.x)) + .000005:
				continue
			if p.y < minf(a.z,minf(b.z,c.z)) - .000005 or p.y > maxf(a.z,maxf(b.z,c.z)) + .000005:
				continue
			if Geometry3D.ray_intersects_triangle(origin, Vector3.DOWN, a, b, c) is Vector3:
				covered = true
				break
		_expect(covered, "%s is open in the actual rendered mesh at %s" % [label,p])


func _ray_y(p: Vector2, a: float, b: float) -> Dictionary:
	return _ray(Vector3(p.x,a,p.y),Vector3(p.x,b,p.y))


func _ray(a: Vector3, b: Vector3, mask := 1) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(a,b,mask)
	query.hit_back_faces = true
	query.hit_from_inside = true
	return space.intersect_ray(query)


func _near(hit: Dictionary, want: float, tolerance: float, label: String) -> void:
	_expect(not hit.is_empty() and absf(hit.position.y - want) <= tolerance, label)


func _expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		misses.append(label)

