extends Node3D

## Automated GPU showcase capture for the unified character pipeline.
## Modes (via user args after --):
##   --mode=shots  --out=<dir>   : captures clean front/side/closeup PNGs for all characters
##   --mode=video  --out=<dir>   : runs a smooth turntable & expression cycle for MovieWriter

var _mode := "shots"
var _out := ""
var _cam: Camera3D
var _key: DirectionalLight3D
var _rim: DirectionalLight3D
var _env: WorldEnvironment

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--mode="):
			_mode = a.trim_prefix("--mode=")
		elif a.begins_with("--out="):
			_out = a.trim_prefix("--out=")
	if _out.is_empty():
		_out = "/tmp/xmaschurch_showcase"
	DirAccess.make_dir_recursive_absolute(_out)

	_setup_stage()
	if _mode == "video":
		_run_video.call_deferred()
	else:
		_run_shots.call_deferred()

func _setup_stage() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.11, 0.11, 0.14)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.43, 0.50)
	env.ambient_light_energy = 0.65
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env = WorldEnvironment.new()
	_env.environment = env
	add_child(_env)

	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(18, 18)
	floor_mesh.mesh = plane
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = Color(0.16, 0.15, 0.19)
	floor_mat.roughness = 0.92
	floor_mesh.material_override = floor_mat
	add_child(floor_mesh)

	_key = DirectionalLight3D.new()
	_key.light_color = Color(1.0, 0.93, 0.84)
	_key.light_energy = 1.45
	_key.rotation_degrees = Vector3(-24, 28, 0)
	add_child(_key)

	_rim = DirectionalLight3D.new()
	_rim.light_color = Color(0.62, 0.72, 1.0)
	_rim.light_energy = 0.85
	_rim.rotation_degrees = Vector3(-16, -155, 0)
	add_child(_rim)

	_cam = Camera3D.new()
	_cam.fov = 38.0
	_cam.current = true
	add_child(_cam)
	_look_at_subject(0.0, 1.05, 3.35)

func _look_at_subject(yaw: float, target_y: float, dist: float, cam_y_offset := 0.05) -> void:
	var target := Vector3(0, target_y, 0)
	_cam.position = Vector3(sin(yaw) * dist, target_y + cam_y_offset, cos(yaw) * dist)
	_cam.look_at(target, Vector3.UP)

func _wait_frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame

func _snap(filename: String) -> void:
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var full := _out.path_join(filename)
	img.save_png(full)
	print("CAPTURED ", full)

func _spawn_actor(scene_path: String) -> Node3D:
	var packed := load(scene_path) as PackedScene
	if packed == null:
		return null
	var actor := packed.instantiate() as Node3D
	if actor.has_method("relax_to_cheek"):
		actor.start_with_hands_on_lap = false
	add_child(actor)
	return actor

func _run_shots() -> void:
	var cast := [
		["demon_girl", "res://scenes/characters/demon_girl_3d.tscn", 0.96, 3.25],
		["angel", "res://scenes/characters/angel/angel_3d.tscn", 0.95, 3.25],
		["angelessa", "res://scenes/characters/angelessa/angelessa_3d.tscn", 0.80, 2.75],
		["cook", "res://scenes/characters/cook/cook_3d.tscn", 0.92, 3.15],
		["watchman", "res://scenes/characters/watchman/watchman.tscn", 0.98, 3.55],
	]

	for entry in cast:
		var tag: String = entry[0]
		var actor := _spawn_actor(entry[1])
		if actor == null:
			continue
		var ty: float = entry[2]
		var dist: float = entry[3]

		# Front shot
		_key.rotation_degrees = Vector3(-24, 28, 0)
		_look_at_subject(0.0, ty, dist)
		await _wait_frames(18)
		await _snap("%s_front.png" % tag)

		# Side raking light shot (tests relief & moving normals)
		_key.rotation_degrees = Vector3(-18, 78, 0)
		_look_at_subject(0.42, ty, dist * 0.92)
		await _wait_frames(12)
		await _snap("%s_side.png" % tag)

		# Close-up face/shoulders
		_key.rotation_degrees = Vector3(-22, 20, 0)
		_look_at_subject(0.0, ty + 0.42, dist * 0.48, 0.02)
		await _wait_frames(12)
		await _snap("%s_closeup.png" % tag)

		# Extra emotion poses for multi-pose heroes
		if tag == "demon_girl":
			for i in range(1, 4):
				actor.emotion = i
				_look_at_subject(0.0, ty, dist)
				await _wait_frames(16)
				await _snap("demon_girl_pose_%d.png" % i)
		elif tag == "angel":
			for p in ["crossed", "thinking", "hair_touch"]:
				actor.set_pose(p)
				_look_at_subject(0.0, ty, dist)
				await _wait_frames(16)
				await _snap("angel_pose_%s.png" % p)

		actor.queue_free()
		await _wait_frames(4)

	# Group lineup shot (all 5 side-by-side under one exact lighting rig)
	_key.rotation_degrees = Vector3(-24, 24, 0)
	var lineup_specs := [
		["res://scenes/characters/watchman/watchman.tscn", -3.05],
		["res://scenes/characters/cook/cook_3d.tscn", -1.55],
		["res://scenes/characters/demon_girl_3d.tscn", 0.0],
		["res://scenes/characters/angel/angel_3d.tscn", 1.50],
		["res://scenes/characters/angelessa/angelessa_3d.tscn", 2.95],
	]
	var group: Array[Node3D] = []
	for spec in lineup_specs:
		var a := _spawn_actor(spec[0])
		if a:
			a.position = Vector3(spec[1], 0, 0)
			group.append(a)
	_cam.position = Vector3(0, 1.15, 7.6)
	_cam.look_at(Vector3(0, 0.92, 0), Vector3.UP)
	await _wait_frames(22)
	await _snap("lineup_all.png")
	for a in group:
		a.queue_free()
	await _wait_frames(3)

	# Parishioner sample cards (smart LOD close vs far)
	var snow_actor := load("res://scenes/dreams/snow_road/tableau_actor.gd")
	var parish_poses := ["guest_woman", "guest_cap", "guest_man", "young_stand"]
	var pnodes: Array[Node3D] = []
	for i in parish_poses.size():
		var p = snow_actor.new()
		p.studio_pose = parish_poses[i]
		p.position = Vector3((i - 1.5) * 1.45, 0, 0)
		add_child(p)
		pnodes.append(p)
	_cam.position = Vector3(0, 1.05, 5.1)
	_cam.look_at(Vector3(0, 0.9, 0), Vector3.UP)
	await _wait_frames(18)
	await _snap("parishioners_lineup.png")
	for p in pnodes:
		p.queue_free()

	print("SHOTS DONE")
	get_tree().quit(0)

func _run_video() -> void:
	var lineup_specs := [
		["res://scenes/characters/watchman/watchman.tscn", -2.55],
		["res://scenes/characters/cook/cook_3d.tscn", -1.25],
		["res://scenes/characters/demon_girl_3d.tscn", 0.0],
		["res://scenes/characters/angel/angel_3d.tscn", 1.25],
		["res://scenes/characters/angelessa/angelessa_3d.tscn", 2.55],
	]
	var nodes := {}
	for spec in lineup_specs:
		var a := _spawn_actor(spec[0])
		if a:
			a.position = Vector3(spec[1], 0, 0)
			nodes[spec[0]] = a
	var demon = nodes.get("res://scenes/characters/demon_girl_3d.tscn")
	var angel = nodes.get("res://scenes/characters/angel/angel_3d.tscn")
	var frames := 180
	for f in frames:
		var t := float(f) / float(frames)
		var yaw := sin(t * TAU) * 0.58
		var dist := 6.3 - 1.6 * pow(sin(t * PI), 2.0)
		var cy := 1.08 + 0.18 * sin(t * TAU * 2.0)
		_cam.position = Vector3(sin(yaw) * dist, cy, cos(yaw) * dist)
		_cam.look_at(Vector3(0, 0.92, 0), Vector3.UP)
		_key.rotation_degrees = Vector3(-22, 20.0 + sin(t * TAU) * 48.0, 0)
		if demon and f in [40, 85, 130]:
			demon.next_emotion()
		if angel and f in [45, 95, 140]:
			angel.next_emotion()
		await get_tree().process_frame
	print("VIDEO DONE")
	get_tree().quit(0)
