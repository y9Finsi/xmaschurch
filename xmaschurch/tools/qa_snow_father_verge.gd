extends SceneTree
## Focused collision regression through the real father-ending presentation.
## Run only under headless with an isolated HOME and GODOT_MCP_RUNTIME=0.

var _failures := 0
var _checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	_checks += 1
	_failures += int(not ok)
	print("FATHER_VERGE ", "PASS " if ok else "FAIL ", label)

func _ray(space: PhysicsDirectSpaceState3D, at: Vector3, to: Vector3, player: CharacterBody3D) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(at, to, 1, [player.get_rid()]))

func _hits_named(hit: Dictionary, prefix: String) -> bool:
	return not hit.is_empty() and str(hit.collider.name).begins_with(prefix)

func _run() -> void:
	if DisplayServer.get_name() != "headless":
		quit(2)
		return
	var dream := load("res://scenes/dreams/dream_3.tscn") as PackedScene
	if change_scene_to_packed(dream) != OK:
		quit(3)
		return
	await scene_changed
	var stage: Node3D = current_scene.get_node("StoryStage")
	var track: Node3D = stage.get_node("SnowRoad")
	var player := current_scene.get_node("Player") as CharacterBody3D
	player.set_physics_process(false)
	player.global_position = Vector3(3.0, .15, -349.6)
	player.reset_physics_interpolation()
	await physics_frame
	await physics_frame
	var space := track.get_world_3d().direct_space_state
	var positives := _ray(space, Vector3(3, 1, -349.6), Vector3(5, 1, -349.6), player)
	var negatives := _ray(space, Vector3(-3, 1, -100), Vector3(-5, 1, -100), player)
	_check(_hits_named(positives, "WalkableVerge") and _hits_named(negatives, "WalkableVerge"), "both baked verges initially prevent leaving the road")
	stage.call(&"apply_story_cue", &"father_ending")
	for frame in 400:
		if bool(stage.get(&"father_path_open")):
			break
		await process_frame
	_check(bool(stage.get(&"father_path_open")), "authored father fog timeline reveals path")
	await physics_frame
	await physics_frame
	var right := _ray(space, Vector3(3, 1, -349.6), Vector3(5, 1, -349.6), player)
	var left := _ray(space, Vector3(-3, 1, -100), Vector3(-5, 1, -100), player)
	_check(right.is_empty() and left.is_empty(), "actual physics no longer blocks either verge after father reveal")
	_check(_hits_named(_ray(space, Vector3(6, 1, -349.6), Vector3(6, -.5, -349.6), player), "GroundCollision"), "ground stays solid outside lane")
	_check(_hits_named(_ray(space, Vector3(2, 1, -379), Vector3(2, 1, -384), player), "Limit") and _hits_named(_ray(space, Vector3(2, 1, 10), Vector3(2, 1, 14), player), "Limit"), "both authored end stops remain solid")
	var play := stage.get_node("Temptation") as Node3D
	var old_demon := stage.get_node("DemonAtTheGlass") as Node3D
	_check(play.visible and not old_demon.visible and int(stage.get("bottle").glass_block.collision_layer) == 0, "father tableau visible; glass and demon retired")
	print("FATHER_VERGE_RESULT checks=", _checks, " fails=", _failures)
	quit(int(_failures > 0))
