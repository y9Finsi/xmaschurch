extends SceneTree
## Physical traversal regression: no teleport, noclip or direct story calls.
## Run with --headless --fixed-fps 60 --script res://scenes/dreams/marusia_festive_dream/route_probe.gd
const FESTIVE := "res://scenes/dreams/marusia_festive_dream/festive_dream.tscn"
const FINALE := "res://scenes/dreams/dream_3.tscn"

func _initialize() -> void:
	call_deferred("_run")

func _move(scene: Node, target: Vector3, jump: bool, expect_bounce := false) -> bool:
	var p = scene.player
	for tick in 200:
		var offset: Vector3 = target - p.global_position
		var distance := Vector2(offset.x, offset.z).length()
		if distance > .12:
			p.rotation.y = atan2(-offset.x, -offset.z)
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
		if tick == 0 and jump:
			Input.action_press("ui_accept")
		if tick > 0 and not expect_bounce and p.is_on_floor() and distance < .19 and absf(offset.y) < .24:
			Input.action_release("move_forward")
			return true
		if expect_bounce and scene.highest_landing >= 1 and p.velocity.y > 7.0:
			Input.action_release("move_forward")
			return true
		await physics_frame
		Input.action_release("ui_accept")
	Input.action_release("move_forward")
	printerr("Target: ", target, "; stopped at ", p.global_position, "; last landing ", scene.highest_landing)
	return false

func _run() -> void:
	if change_scene_to_file(FESTIVE) != OK:
		quit(1)
		return
	await scene_changed
	var scene := current_scene
	for frame in 650:
		await physics_frame
		if not scene.opening:
			break
	if scene.opening or scene.tree_solid or scene.route.size() != 32:
		printerr("FAIL opening / layout")
		quit(1)
		return
	for frame in 7: await physics_frame
	var p = scene.player
	if not await _move(scene, Vector3(0,20,-1.35), false):
		quit(1)
		return
	for i in range(1,scene.route.size()):
		var target: Vector3 = scene.route[i]
		var jump := i != 2 and i != 8
		if i == 7:
			# The hatchet is thirteen metres long; land on its near end, then walk it.
			if not await _move(scene, target + Vector3(0,0,4.35), true):
				printerr("FAIL near end of hatchet")
				quit(1)
				return
			jump = false
		if not await _move(scene, target, jump, i == 1):
			printerr("FAIL physical landing ", i)
			quit(1)
			return
	if scene.room_entered or not scene.tree_solid or scene.highest_landing < 30:
		printerr("FAIL tree crown or threshold triggered on landing")
		quit(1)
		return
	var last: int = scene.highest_landing
	p.rotation.y = scene.threshold.global_rotation.y
	Input.action_press("move_forward")
	for tick in 250:
		await physics_frame
		if current_scene != scene:
			break
	Input.action_release("move_forward")
	for tick in 160:
		if current_scene != null and current_scene.scene_file_path == FINALE:
			print("PASS: physical table, jelly bounce, hatchet, tree and fog to campaign finale; last landing ",last)
			quit(0)
			return
		await process_frame
	printerr("FAIL crossing to campaign red room")
	quit(1)
