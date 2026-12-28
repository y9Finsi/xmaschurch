extends SceneTree
## Focused regression for the real project resources; headless is logic/physics
## verification only. Run with isolated HOME and GODOT_MCP_RUNTIME=0.
const Stream := preload("res://scripts/world_scene_stream.gd")
const Field := preload("res://scenes/dreams/dream_0/forest_ground.gd")
const DREAM := "res://scenes/dreams/dream_0.tscn"
const CLEARING := "res://scenes/dreams/dream_0/forest_clearing.tscn"
const DAY_ONE := ^"Дни/День 1"
var _state: Node
var _count := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	_count += 1
	_failures += int(not condition)
	print("AUDIT11-15 ", "PASS " if condition else "FAIL ", label)


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _main_for_day(day: int) -> Node:
	_state.call("reset_game")
	_state.set("day", day)
	_state.set("phase", 0)
	_state.set("skip_day_spawn", true)
	_state.set("has_entered_church", true)
	var world := (load(Stream.CHURCH) as PackedScene).instantiate()
	root.add_child(world)
	current_scene = world
	await _frames(4)
	return world


func _exit_main(world: Node) -> void:
	current_scene = null
	world.queue_free()
	await _frames(3)


func _run() -> void:
	_state = root.get_node("GameState")
	# PR11/12: main pack, not a bespoke clone of the intro or confession.
	var world := await _main_for_day(0)
	var intro := world.get_node("Дни/День 0/Вступление")
	_check(not intro.has_node("LightSteps") and not intro.has_node("WetTrail"), "intro excludes dormant steps and trail")
	_check(not world.has_node("Храм/Мебель/Аналой/Записка вступления"), "intro omits inactive lectern note")
	_check(world.has_node("Исповедь/Мокрый след") and intro.has_node("Flames/Side") and intro.has_node("Flames/Columns"), "confession trail and Day 3 candle markers remain")
	_check(not world.has_node(Stream.SHARED_YARD_NODE), "Day 0 does not load the story yard")
	_state.set("day", 3)
	_state.emit_signal("state_changed")
	await _frames(4)
	var hot_story := get_first_node_in_group("day3_director")
	var hot_yard := hot_story.get("_yard_art") as Node3D if hot_story else null
	_check(is_instance_valid(hot_yard) and hot_yard.is_visible_in_tree() and world.get_node(DAY_ONE) is InstancePlaceholder,
		"an in-world Day 3 jump waits for and borrows just the shared yard")
	_state.set("day", 1)
	_state.emit_signal("state_changed")
	await _frames(4)
	_check(world.get_node_or_null(Stream.SHARED_YARD_NODE) == hot_yard and is_instance_valid(hot_yard) and hot_yard.is_visible_in_tree(),
		"an in-world return to Day 1 reuses and reveals that same yard")
	await _exit_main(world)
	world = await _main_for_day(1)
	var queue := world.get_node("%Аналой")
	var ids: Array[String] = []
	for fixture in queue.call("_get_pending_confessions"):
		ids.append(str(fixture.id))
	_check(ids == ["day1_01_oldwoman", "day1_02_man", "day1_03_boy", "day1_06_silent"], "actual confession queue keeps exact order 01/02/03/06")
	for test_id in ["night0_test", "day1_04_woman", "day1_05_knows"]:
		_check(ResourceLoader.load("res://data/confessions/%s.tres" % test_id) != null, "editor test confession still loadable: " + test_id)
	_check(ResourceLoader.load("res://scenes/events/day_03/night3_finale.tscn") is PackedScene, "archived Night 3 combat fixture remains loadable in editor project")
	# PR14: Day 1 alone gets the actual breakfast and water controllers.
	var first_day := world.get_node(DAY_ONE)
	var art := world.get_node_or_null(Stream.SHARED_YARD_NODE) as Node3D
	_check(first_day.has_node("День/MorningRoutine") and first_day.has_node("WaterArt/Cook") \
		and first_day.has_node("CookResourceWarmup"), "Day 1 retains breakfast, Cook and water scene")
	_check(art != null and art.is_visible_in_tree() and first_day.get_node("День/YardRoutine").get("_art") == art,
		"Day 1 real yard routine binds the one active shared art")
	_check(art != null and art.has_node("Well/Bottom") and art.has_node("Well/Rim"), "Day 1 well camera markers survive")
	await _exit_main(world)
	world = await _main_for_day(3)
	first_day = world.get_node(DAY_ONE)
	var story := get_first_node_in_group("day3_director")
	_check(first_day is InstancePlaceholder and not first_day.has_node("День/MorningRoutine"), "Day 3 has no borrowed Day 1 controller")
	art = story.get("_yard_art") as Node3D if story else null
	_check(art != null and art.is_visible_in_tree() and art.get_node("Axe").is_visible_in_tree() and not art.get_node("Well").is_visible_in_tree(),
		"Day 3 uses shared axe and hides well")
	_check(story != null and story.get("wood_job") != null and story.get("candles").get("groups").size() == 7,
		"Day 3 wood controller and all seven candle stations mount")
	await _exit_main(world)
	world = await _main_for_day(4)
	first_day = world.get_node(DAY_ONE)
	art = world.get_node_or_null(Stream.SHARED_YARD_NODE) as Node3D
	_check(first_day is InstancePlaceholder and art != null and not art.is_visible_in_tree(), "Day 4 prepares only shared yard before its jobs")
	var family: Node3D = load("res://scenes/events/day_04/family.gd").new()
	family.set("world", world)
	family.set("player", world.get_node("Игрок"))
	world.add_child(family)
	family.add_child(family.get("room"))
	family.add_child(family.get("wood"))
	family.add_child(family.get("music"))
	family.call("_jobs")
	_check(art != null and family.get("yard") == art and art.get_node("Well").is_visible_in_tree() and art.get_node("Axe").is_visible_in_tree(),
		"Day 4 real family job uses the shared wood and well")
	var bucket := art.call("make_held_item", &"Bucket") as Node3D if art else null
	_check(bucket != null, "Day 4 bucket still instantiates from that yard")
	if bucket:
		bucket.free()
	await _exit_main(world)
	# PR13: ensure actual dependencies refer to resource paths found by Godot.
	var original := "res://assets/models/three_cabins/Three Cabins/Textures/"
	var sauna := ResourceLoader.get_dependencies("res://scenes/yard/sauna.tscn")
	for plate in ["Log Wall.png", "Thatched Roof.png", "Weathered Brown Planks.png", "Worn Wood.png"]:
		var path: String = original + plate
		_check(ResourceLoader.load(path) is Texture2D and Array(sauna).any(func(d: String) -> bool: return path in d), "canonical sauna map loads and is linked: " + plate)
	_check(ResourceLoader.load("res://assets/textures/sauna/Thatched Roof NM.png") is Texture2D, "normal map intentionally not consolidated")
	# PR15: exact triangle equality and original analytic height for all points.
	var shared := (load(CLEARING) as PackedScene).instantiate()
	var dream := (load(DREAM) as PackedScene).instantiate()
	var mesh := (shared.get_node("Floor/Snow") as MeshInstance3D).mesh
	var shape := (shared.get_node("Floor/Collision") as CollisionShape3D).shape as ConcavePolygonShape3D
	var faces := mesh.get_faces()
	var largest_height_error := 0.0
	for vertex in faces:
		largest_height_error = maxf(largest_height_error, absf(vertex.y - Field.height_at(vertex.x, vertex.z)))
	_check(faces.size() == 25200 and faces == shape.get_faces() and shape.backface_collision, "8,400 baked visual and physics triangles exactly match")
	# The original SurfaceTool format quantizes the committed vertex heights by
	# about 0.05mm. Use a tighter-than-physics but greater-than-format tolerance.
	_check(largest_height_error < .00006 and is_equal_approx(mesh.get_aabb().end.y, 4.5), "current V9 terrain heights and bounds match analytically: max error " + str(largest_height_error))
	var floor := shared.get_node("Floor").duplicate(0) as StaticBody3D
	root.add_child(floor)
	await physics_frame
	await physics_frame
	for point in [Vector2(0,-13.6), Vector2(-4.2,-11.2), Vector2(3.0,-28.6), Vector2(17.4,-7.0), Vector2(0.6,10.4)]:
		var ray := PhysicsRayQueryParameters3D.create(Vector3(point.x,8.0,point.y), Vector3(point.x,-2.0,point.y), floor.collision_layer)
		var hit := floor.get_world_3d().direct_space_state.intersect_ray(ray)
		_check(hit.get("collider") == floor and absf(hit.position.y - Field.height_at(point.x,point.y)) < .001,
			"baked physics ray finds the actual walk surface: " + str(point))
	floor.queue_free()
	await process_frame
	_check((dream.get_node("Floor/Snow") as MeshInstance3D).mesh == mesh and dream.has_node("Player") and dream.has_node("Yard") \
		and not shared.has_node("Player") and not shared.has_node("Yard"), "Sleep 0 inherits shared clearing without loading the campaign in memories")
	_check((shared.get_node("TreeInteract") as Node3D).position.is_equal_approx(Vector3(0,0,-13.5)) and shared.has_node("CutsceneCam"),
		"tree pivot, approach and cutscene camera preserved")
	shared.free()
	dream.free()
	var memory := CanvasLayer.new()
	memory.set_script(load("res://scenes/events/day_01/day1_axe_memory.gd"))
	root.add_child(memory)
	memory.call("play")
	var clearing := memory.find_child("SleepZeroClearing", true, false)
	_check(clearing != null and clearing.scene_file_path == CLEARING and clearing.has_node("TreeInteract/TreeVisual/Spruce"), "real Day 1 memory starts in the shared isolated forest")
	while is_instance_valid(memory):
		await process_frame
	var final := Node3D.new()
	final.set_script(load("res://scenes/events/day_04/forest_return.gd"))
	root.add_child(final)
	var actor := (load("res://scenes/characters/player.tscn") as PackedScene).instantiate() as CharacterBody3D
	root.add_child(actor)
	var cam := Camera3D.new()
	var gift := Node3D.new()
	final.add_child(cam)
	final.add_child(gift)
	await final.call("wake", cam, gift, actor)
	_check(final.has_node("Floor/Collision") and final.has_node("TreeVisual") and not final.has_node("TreeInteract") \
		and is_equal_approx(actor.position.y, Field.height_at(actor.position.x, actor.position.z)),
		"real Day 4 forest return lands on the same baked surface")
	actor.queue_free()
	final.queue_free()
	await _frames(3)
	print("AUDIT11-15 RESULT checks=", _count, " fails=", _failures)
	quit(int(_failures > 0))
