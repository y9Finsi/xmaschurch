extends Node

var world: Node3D
var player: CharacterBody3D
var space: PhysicsDirectSpaceState3D
var baseline := false
var passed := 0
var failed := 0
const FIREWOOD := "res://assets/models/nickben12_firewood/Firewood_Pile_01.glb"

func _ready() -> void:
	baseline = OS.get_cmdline_user_args().has("baseline")
	get_tree().create_timer(36.0).timeout.connect(func(): get_tree().quit(2))
	GameState.reset_game()
	GameState.day = 2
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(2)
	world = preload("res://main.tscn").instantiate()
	add_child(world)
	player = world.get_node("Игрок")
	player.phase_thoughts_enabled = false
	await _ticks(24)
	space = world.get_world_3d().direct_space_state
	for x: float in [0.0,-4.52,4.52]:
		var profile: Array[float] = []
		for z: float in [-6.77,-6.86,-7.04,-7.15,-7.295,-7.38,-7.51,-7.597,-7.67,-8.09]:
			profile.append(snappedf(_height(x,z), .001))
		print("ALTAR_WOOD_PROFILE ",x," ",profile)
		var increasing := true
		for i in range(1,profile.size()):
			increasing = increasing and profile[i] >= profile[i-1]-.003
		_check(increasing and absf(profile[0]) < .007 and absf(profile[-1]-.22) < .006
			and absf(profile[5]-.11)<.009, "support rises to .22 without nose gap or overshoot x %.2f" % x)
		var q := PhysicsRayQueryParameters3D.create(Vector3(x,.25,-7.66),Vector3(x,36,-7.66),1,[player.get_rid()])
		var hit := space.intersect_ray(q)
		var clearance := (hit.get("position",Vector3.INF) as Vector3).y - .22
		_check(clearance > 1.83, "sufficient overhead x %.2f clearance %.2f" % [x,clearance])
		var landing := await _begin_and_walk(Vector3(x,.049,-6.25),0.0,-8.12)
		_check(landing.z < -8.07 and absf(landing.y-.22) < .032, "W upslope without using jump x %.2f" % x)
		var back := await _begin_and_walk(landing+.013*Vector3.UP,PI,-6.31)
		_check(back.z > -6.36 and absf(back.y) < .024, "W back into nave x %.2f" % x)
		_check(absf(back.x-x)<.038, "no sideways capsule deflection x %.2f" % x)
	_verify_wood()
	print("ALTAR_WOOD_RESULT passed=",passed," failed=",failed," baseline=",baseline)
	get_tree().quit(0 if baseline or failed == 0 else 1)


func _height(x:float,z:float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x,.62,z),Vector3(x,-.35,z),1,[player.get_rid()])
	var hit := space.intersect_ray(q)
	return (hit.get("position",Vector3.INF) as Vector3).y


func _begin_and_walk(from: Vector3, yaw:float, to: float) -> Vector3:
	player.global_position = from
	player.velocity = Vector3.ZERO
	player.rotation.y = yaw
	player.head.rotation = Vector3.ZERO
	player.reset_physics_interpolation()
	await _ticks(12)
	var high := player.global_position.y
	var low := high
	var start := player.global_position
	Input.action_press("move_forward")
	for i in 90:
		await get_tree().physics_frame
		high = maxf(high,player.global_position.y)
		low = minf(low,player.global_position.y)
		if absf(yaw) < .01 and player.global_position.z <= to:
			break
		if absf(yaw) > .01 and player.global_position.z >= to:
			break
	Input.action_release("move_forward")
	await _ticks(15)
	var finish := player.global_position
	print("ALTAR_WOOD_W ",start," → ",finish," range=",low,",",high)
	return finish


func _verify_wood() -> void:
	var store := world.get_node("Двор/Сруб/Крыльцо/Дровник")
	var stored := 0
	for child in store.get_node("Woodshed").get_children():
		if child.scene_file_path == FIREWOOD:
			_check(_wood_mesh_data(child),"actual PSX atlas and triangles for "+str(child.name))
			stored += 1
	_check(stored == 4,"four copies of the new real split-wood model, old pile not underneath")
	var collider := store.get_node("Деталь 0") as CollisionShape3D
	_check((collider.shape as BoxShape3D).size.is_equal_approx(Vector3(2.31,1.68,.85)), "carry/chopping lane retains its prior footprint")
	var fuel := world.get_node("Двор/Баня/Interior/StoveFuel")
	_check(fuel.scene_file_path == FIREWOOD and _wood_mesh_data(fuel),"stove gets the same low-poly split firewood, still render-only")


func _wood_mesh_data(n: Node) -> bool:
	var mesh := n as MeshInstance3D
	if not mesh:
		mesh = n.find_child("Firewood_Pile_01",true,false) as MeshInstance3D
	if not mesh or not mesh.mesh:
		return false
	var data: Array = mesh.mesh.surface_get_arrays(0)
	var idx: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	var mat := mesh.get_active_material(0) as BaseMaterial3D
	return idx.size() == 216*3 and mat and mat.albedo_texture and mat.albedo_texture.get_size() == Vector2(256,256)


func _ticks(n:int) -> void:
	for i in n:
		await get_tree().physics_frame


func _check(ok:bool,label:String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print("ALTAR_WOOD ", "OK " if ok else "FAIL ",label)
