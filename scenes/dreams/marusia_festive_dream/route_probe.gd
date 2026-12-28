extends SceneTree
## Physical traversal regression: no teleport, noclip or direct story calls.
## Run with --headless --fixed-fps 60 --script res://scenes/dreams/marusia_festive_dream/route_probe.gd
const FESTIVE := "res://scenes/dreams/marusia_festive_dream/festive_dream.tscn"
const FINALE := "res://scenes/dreams/dream_2.tscn"

func _initialize() -> void:
	call_deferred("_run")

func _move(scene: Node, target: Vector3, jump: bool, expect_bounce := false, landing_index := -1) -> bool:
	return await move_platform(self, scene, target, jump, expect_bounce, landing_index)

static func move_platform(tree: SceneTree, scene: Node, target: Vector3, jump: bool, expect_bounce := false, landing_index := -1) -> bool:
	var p = scene.player
	for tick in 200:
		if landing_index >= 0:
			target.y = scene.landing_position(landing_index).y
		var offset: Vector3 = target - p.global_position
		var distance := Vector2(offset.x, offset.z).length()
		if distance > .12:
			p.rotation.y = atan2(-offset.x, -offset.z)
			Input.action_press("move_forward")
		else:
			Input.action_release("move_forward")
		if tick == 0 and jump:
			Input.action_press("ui_accept")
		if tick > 0 and not expect_bounce and p.is_on_floor() and distance < .19 and absf(offset.y) < .24 \
				and (landing_index < 0 or scene._supported_landing() == landing_index):
			Input.action_release("move_forward")
			return true
		if expect_bounce and scene.highest_landing >= 1 and p.velocity.y > 7.0:
			Input.action_release("move_forward")
			return true
		await tree.physics_frame
		Input.action_release("ui_accept")
	Input.action_release("move_forward")
	printerr("Target: ", target, "; stopped at ", p.global_position, "; last landing ", scene.highest_landing)
	var space: PhysicsDirectSpaceState3D = p.get_world_3d().direct_space_state
	for ahead in [0., .3, .6, 1., 1.5]:
		var sample: Vector3 = p.global_position + p.global_transform.basis.z * -float(ahead)
		var ray := PhysicsRayQueryParameters3D.create(sample + Vector3.UP * .45, sample - Vector3.UP * .65, 1, [p.get_rid()])
		var hit := space.intersect_ray(ray)
		if not hit.is_empty():
			printerr("Support ", ahead, " m ahead: ", hit.collider.get_path(), " at ", hit.position)
	return false

func _probe_moving_landing(scene: Node, index: int) -> bool:
	var actor = scene.player
	var first: Vector3 = scene.landing_position(index)
	var peak := 0.0
	# One full cycle, without movement input or re-snapping the character.
	for tick in 320:
		await physics_frame
		var center: Vector3 = scene.landing_position(index)
		peak = maxf(peak, absf(center.y - first.y))
		if not actor.is_on_floor() or scene._supported_landing() != index \
				or absf(actor.global_position.y - center.y) > .22:
			printerr("FAIL landing stopped supporting the player while floating: ", index)
			return false
	if peak < .15:
		printerr("FAIL stationary platform: ", index, "; travel ", peak)
		return false
	print("PASS moving platform carries player across cycle: ", index, "; travel ", peak)
	return true


func _probe_midair_grade(scene: Node) -> bool:
	var actor = scene.player
	for tick in 780:
		if absf(scene.coldness - scene.earned_climb) <= .00011:
			break
		await physics_frame
	var earned: float = scene.earned_climb
	var grade: float = scene.coldness
	var exposure: float = scene.environment.tonemap_exposure
	if scene.highest_landing != 19 or earned <= 0.3 or absf(grade - earned) > .00011:
		printerr("FAIL initial grade on stable landing 19: ", scene.highest_landing, "/", grade, "/", earned)
		return false
	for attempt in 2:
		Input.action_press("ui_accept")
		await physics_frame
		Input.action_release("ui_accept")
		var airborne := false
		for tick in 160:
			await physics_frame
			if scene.earned_climb != earned or absf(scene.coldness - grade) > .00011 or absf(scene.environment.tonemap_exposure - exposure) > .0002:
				printerr("FAIL jump moved grade at the same landing")
				return false
			airborne = airborne or not actor.is_on_floor()
			if airborne and actor.is_on_floor():
				break
		if not airborne or not actor.is_on_floor():
			printerr("FAIL test jump did not rise and land")
			return false
	print("PASS: two real jumps without mood or exposure changing on the same platform")
	return true

func _probe_fall_retention(scene: Node) -> bool:
	var actor = scene.player
	var earned: float = scene.earned_climb
	var grade: float = scene.coldness
	var index: int = scene.highest_landing
	var spawn_index: int = scene.checkpoint
	var out: Vector3 = actor.global_position - scene.tree_center
	out.y = 0.0
	actor.rotation.y = atan2(-out.x, -out.z)
	Input.action_press("move_forward")
	for tick in 250:
		await physics_frame
		if scene.recovering:
			break
	Input.action_release("move_forward")
	if not scene.recovering:
		printerr("FAIL test player did not fall off the branch")
		return false
	for tick in 35:
		await physics_frame
	if scene.highest_landing != index or scene.checkpoint != spawn_index or scene.earned_climb != earned \
			or absf(scene.coldness - grade) > .00011 \
			or actor.global_position.distance_to(scene.landing_position(spawn_index)) > .55 or not actor.is_on_floor():
		printerr("FAIL real fall lost the earned grade or respawn was not solid")
		return false
	if OS.get_cmdline_user_args().has("hotfix-regression"):
		var camera := actor.get_node("Camera3D") as Camera3D
		var forward := -camera.global_basis.z.normalized()
		var look := Vector2(forward.x,forward.z).normalized()
		var toward: Vector3 = scene.tree_center - camera.global_position
		var facing_tree := look.dot(Vector2(toward.x,toward.z).normalized())
		var pitch := asin(clampf(forward.y,-1.0,1.0))
		if facing_tree < .97 or pitch < .035 or pitch > .31:
			printerr("FAIL recovery camera at ",spawn_index,": dot=",facing_tree,", pitch=",rad_to_deg(pitch))
			return false
		print("PASS recovery camera: actual fall from ",index," to ",spawn_index,
			", tree dot=",facing_tree,", pitch=",rad_to_deg(pitch))
	for retry_index in range(spawn_index + 1, index + 1):
		if not await _move(scene, scene.route[retry_index], true, false, retry_index):
			return false
	print("PASS: real fall respawned at checkpoint ", spawn_index, " and kept earned grade")
	return true

func _probe_broth(scene: Node) -> bool:
	var actor = scene.player
	var spoon: Vector3 = scene.landing_position(scene.soup_index)
	var earned: float = scene.earned_climb
	actor.rotation.y = -PI * .5
	Input.action_press("move_forward")
	for tick in 60:
		await physics_frame
		if actor.global_position.x - spoon.x >= 1.37:
			break
	Input.action_release("move_forward")
	for tick in 120:
		if scene.recovering:
			break
		await physics_frame
	if not scene.recovering:
		printerr("FAIL falling from the spoon into the visible broth did not cause a reset: ", actor.global_position)
		return false
	for tick in 35:
		await physics_frame
	var previous: int = scene.soup_index - 2
	if actor.global_position.distance_to(scene.landing_position(previous)) > .55 or not actor.is_on_floor() \
			or scene.earned_climb != earned:
		printerr("FAIL broth recovery did not land two steps back without undoing earned progress")
		return false
	for index in range(previous + 1, scene.soup_index + 1):
		if not await _move(scene, scene.route[index], true, false, index):
			return false
	print("PASS: real fall from spoon into visible broth respawned exactly two steps back")
	return true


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
	var hotfix := OS.get_cmdline_user_args().has("hotfix-regression")
	if hotfix:
		var cookies: Array[Node] = scene.crown.find_children("CookieLanding*","Node3D",true,false)
		if cookies.size() != 7 or not scene.threshold.has_node("RedOakDoorLeaf"):
			printerr("FAIL seven cookie landings or original hinged oak door not found")
			quit(1)
			return
	if not await _move(scene, Vector3(0,20,-1.35), false):
		quit(1)
		return
	for i in range(1,scene.route.size()):
		var target: Vector3 = scene.route[i]
		var jump := i != 2 and i != 8
		if i == 7:
			# The hatchet is thirteen metres long; land on its near end, then walk it.
			if not await _move(scene, target + Vector3(0,0,4.35), true, false, i):
				printerr("FAIL near end of hatchet")
				quit(1)
				return
			jump = false
		if not await _move(scene, target, jump, i == 1, i):
			printerr("FAIL physical landing ", i)
			quit(1)
			return
		if hotfix and i in [11,14,18,21,24,27,29]:
			await physics_frame
			if scene._supported_landing() != i:
				printerr("FAIL cookie did not actually support feet at ",i)
				quit(1)
				return
			print("PASS actual cookie support ",i)
		if OS.get_cmdline_user_args().has("prop-regression"):
			if i in [2, 4]:
				# The actual controller can move a little to the side and back;
				# an exact center-only hit cannot qualify either utensil.
				for side in [-.35, .35]:
					if not await _move(scene, target + Vector3(float(side), 0, 0), false, false, i) or not await _move(scene, target, false, false, i):
						printerr("FAIL off-center walking support on utensil ", i, " at offset ",side)
						quit(1)
						return
			if i == 4 and not await _probe_broth(scene):
				quit(1)
				return
		if i == 14 and not await _probe_moving_landing(scene, i):
			quit(1)
			return
		if i == 19 and (hotfix or OS.get_cmdline_user_args().has("grade-regression")):
			if not await _probe_midair_grade(scene) or not await _probe_fall_retention(scene):
				quit(1)
				return
		if i == 26 and hotfix:
			for tick in 780:
				if absf(scene.coldness - scene.earned_climb) <= .00011:
					break
				await physics_frame
			if not await _probe_fall_retention(scene):
				quit(1)
				return
	for tick in 3:
		await physics_frame
	if scene.room_entered or not scene.tree_solid or scene.highest_landing != scene.route.size() - 1:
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
	# Crossing is physics-bound; threaded resource completion is real time.
	# A fixed-FPS headless run can otherwise consume all 160 frames while the
	# loading thread still legitimately reads the same scene as the campaign.
	var deadline := Time.get_ticks_msec() + 12000
	while Time.get_ticks_msec() < deadline:
		if current_scene != null and current_scene.scene_file_path == FINALE:
			print("PASS: physical table, jelly bounce, hatchet, tree and fog to campaign finale; last landing ",last)
			quit(0)
			return
		if is_instance_valid(scene) and not scene.room_entered:
			break
		await process_frame
	printerr("FAIL crossing to campaign red room")
	quit(1)
