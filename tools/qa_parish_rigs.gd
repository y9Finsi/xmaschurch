extends Node
## Isolated real-main test: all seven assignments, voice/seat/rear preservation,
## per-camera hard budget and authored cue propagation through the Runtime MCP.
const CAST := preload("res://scenes/characters/parish_cast.gd")
const MCP := preload("res://tools/tape_mcp_probe.gd")
const IDS := ["night0_test", "day1_01_oldwoman", "day1_02_man", "day1_03_boy",
	"day1_04_woman", "day1_05_knows", "day1_06_silent"]
const EXPECTED := ["guest_scarf", "guest_woman", "guest_cap", "guest_jacket",
	"guest_braid", "young_stand", "guest_man"]
var checks := 0
var failed := 0

func _ready() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	failed += int(not ok)
	print("PARISH ", "PASS " if ok else "FAIL ", label)

func wait_frames(count := 13) -> void:
	for i in count:
		await get_tree().process_frame

func close_at(camera: Camera3D, at: Vector3, distance := 2.15) -> void:
	camera.global_position = at + Vector3(0.,1.38,distance)
	camera.look_at(at+Vector3.UP*.90)
	camera.make_current()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	var capture := args.size() > 1 and DisplayServer.get_name() != "headless"
	if args.is_empty() or not OS.get_user_data_dir().begins_with(args[0].path_join("Library/Application Support/")):
		printerr("Require isolated HOME")
		get_tree().quit(2)
		return
	get_tree().create_timer(160.0, true).timeout.connect(func():
		printerr("Parish rig QA timeout")
		get_tree().quit(3))
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.EVENING
	GameState.skip_day_spawn = true
	GameState.has_entered_church = true
	GameState.day1_routine.merge({"schedule_read": true, "morning_step": "ready"}, true)
	var main := (load("res://main.tscn") as PackedScene).instantiate()
	add_child(main)
	await wait_frames(6)
	var queue := main.get_node_or_null("%Аналой")
	var player := main.get_node_or_null("Игрок")
	check(queue != null and player != null, "actual main church and player load")
	if not queue or not player:
		get_tree().quit(1)
		return
	var mcp := MCP.new()
	check(await mcp.open(self), "own Runtime MCP connects")
	var cam := Camera3D.new()
	cam.name = "QAParishCamera"
	cam.fov = 52.
	add_child(cam)
	var stop: Vector3 = queue._point("Stop")
	close_at(cam, stop)
	var person: CharacterSprite = queue.silhouette_sprite
	for i in IDS.size():
		var id: String = IDS[i]
		var key: String = EXPECTED[i]
		var data := load("res://data/confessions/%s.tres" % id) as ConfessionData
		queue._pose(person, data, stop)
		person.visible_part = 1.0
		person.emotion = "none"
		await wait_frames()
		var drawing := person.get_node_or_null("ParishDrawing")
		var near := person.get_node_or_null("ParishDrawing/CloseParishRig") as SpriteRig3D
		check(drawing != null and person.layers == 0 and drawing.apartment_pose == key, id + " real queue maps pose")
		check(near != null and near.rig_def.id == "parish_"+key and not drawing._paper.visible, id + " close multibone visual")
		if not near or not drawing:
			continue
		var bones := near.get_rig().get_layer_keys()
		check(bones.size() >= 6 and bones.has("arm_left") and bones.has("arm_right") and bones.has("head"), id + " independent limbs/head")
		check(near._layers != null and near._layers.sync_with_source and near.motion_profile.paint_fps == 24 and near.motion_profile.layer_fields.fields.size() >= 45, id + " SDF and moving normals synced")
		check(is_equal_approx(near.motion_profile.relief,1.44) and is_equal_approx(near.motion_profile.rim,1.44) and is_equal_approx(near.motion_profile.highlights,1.44), id+" exact close relief/rim/highlights")
		var response: Vector4 = near._live_material.get_shader_parameter("pigment_response")
		check(response.x > 0. and response.z <= 1., id + " close pigment response")
		check(near._mesh.material_override.shader == SpriteRig3D.LIVE_FINISH and near._live_material.get_shader_parameter("use_surface_masks"),id + " shared finish and material map")
		var dimensions := near._mesh.mesh.size as Vector2
		check(dimensions.is_equal_approx(drawing._quad.size) and near._mesh.position.is_equal_approx(drawing._paper.position), id + " registered size and feet unchanged")
		check(not (await mcp.read_node(near)).is_empty(), id + " Runtime MCP sees the actual near rig")
		if id == "day1_03_boy":
			check(near.motion_profile.gaze == 0. and not near.camera_parallax and near._eyes == null and drawing.motion_profile.gaze == 0., "boy's eyes remain permanently neutral in both modes")
		var qid := near.get_instance_id()
		person.modulate.a = .35
		person.emotion = "bow_2"
		await wait_frames(16)
		check(is_instance_id_valid(qid) and is_equal_approx(near._material.albedo_color.a, .35) and drawing.look_beat > .13, id + " visibility fades and authored bow carry through")
		person.modulate = Color.WHITE
		person.emotion = "none"
		if capture:
			await wait_frames(12)
			var im := await mcp.screenshot()
			check(im != null and not im.is_empty(), id + " native gameplay frame")
			if im:
				im.save_png(args[1].path_join(key + ".png"))
		CAST.face_travel(person, Vector3.FORWARD)
		await wait_frames(20)
		var rear: SpriteRig3D = drawing.get_node_or_null("CloseParishRig")
		check(drawing._show_rear and drawing._rear_art != null and rear and rear.rig_def.id.ends_with("_rear") and not drawing._paper.visible, id+" painted rear full rig")
		if rear:
			check(rear._layers and rear.motion_profile.layer_fields.fields.size() >= 49 and rear.motion_profile.gaze == 0.,id+" rear own normal/fields, no invented gaze")
			check(rear.get_rig().walking, id+" walking secondary active")
		var far_style: Vector4 = drawing._mat.get_shader_parameter("live_style")
		check(is_equal_approx(far_style.x,1.44) and is_equal_approx(far_style.z,1.44) and is_equal_approx(drawing._mat.get_shader_parameter("relief"),1.44), id+" exact one-quad finish")
		CAST.face_travel(person, Vector3.ZERO)
		close_at(cam,stop,10.)
		await wait_frames()
		check(not drawing._show_rear and drawing._close == null and drawing._paper.visible, id + " distant front uses one quad")
		close_at(cam,stop)
	# Exercise the authored Silent variant and the seat's own original crop.
	person.emotion = "distorted_close"
	await wait_frames()
	var distorted := person.get_node_or_null("ParishDrawing/CloseParishRig") as SpriteRig3D
	check(person.layers == 0 and person.texture.resource_path.ends_with("distorted_close.png") and distorted and distorted.rig_def.id == "parish_guest_man_distorted", "Silent asymmetric authored cel uses own six-part rig")
	person.emotion = "none"
	person.visible_part = .55
	await wait_frames()
	var seated := person.get_node_or_null("ParishDrawing/CloseParishRig") as SpriteRig3D
	check(person.layers == 0 and person.region_enabled and seated and seated.get_rig().seated and (seated._live_material.get_shader_parameter("visible_uv_y") as Vector2).y < .8, "seated visitor layered with original pew crop")
	person.visible_part = 1.0
	var old_data := load("res://data/confessions/day1_01_oldwoman.tres") as ConfessionData
	var second := CharacterSprite.new()
	queue.add_child(second)
	queue._pose(second, old_data, stop+Vector3(.34,0.,-.25))
	await wait_frames(20)
	var count := 0
	for entry in get_tree().get_nodes_in_group(CAST.CLOSE_RIG_GROUP):
		if entry.get_node_or_null("CloseParishRig"):
			count += 1
	check(count >= 2 and count <= CAST.CLOSE_CAST_BUDGET and person.get_node_or_null("ParishDrawing/CloseParishRig") and second.get_node_or_null("ParishDrawing/CloseParishRig"), "both nearby parishioners use articulated detail within the viewport budget")
	second.hide()
	person.hide()
	await wait_frames(5)
	check(not second.get_node_or_null("ParishDrawing/CloseParishRig") and not person.get_node_or_null("ParishDrawing/CloseParishRig"), "both viewport pairs released when hidden")
	# Day 4 night branch creates its ordinary spectral actors and targets.
	var branch = preload("res://scenes/events/day_04/family.gd").new()
	branch.player = player
	main.add_child(branch)
	branch._people(true)
	var spirits := get_tree().get_nodes_in_group(&"xmas_parish_spirit_detail")
	check(spirits.size() == 3, "actual Day4 night route has all three spirit detail hosts")
	if spirits.size() == 3:
		var chosen: Node3D = spirits[0]
		close_at(cam, chosen.global_position-Vector3.UP*.88)
		await wait_frames(22)
		var active := 0
		for detail in spirits:
			if detail.get_node_or_null("CloseSpiritRig"):
				active += 1
		var rig := chosen.get_node_or_null("CloseSpiritRig") as SpriteRig3D
		check(active in [1,2] and rig and rig.rig_def.id == "parish_guest_spirit_flip" and rig.motion_profile.gaze == 0., "Day4 mirrored spirit has authored layers and neutral gaze, with at most two near pairs")
		if rig:
			chosen.get_parent().modulate.a = .31
			await wait_frames(4)
			check(is_equal_approx(rig._material.albedo_color.a,.31), "Day4 dissolve alpha preserved")
		close_at(cam,chosen.global_position,12.)
		await wait_frames(20)
		check(not chosen.get_node_or_null("CloseSpiritRig") and chosen.get_parent().layers != 0, "Day4 far spirit releases both targets")
	branch.queue_free()
	cam.queue_free()
	main.queue_free()
	await wait_frames(8)
	print("PARISH_RIG_RESULT ", checks-failed, "/",checks)
	get_tree().quit(int(failed > 0))
