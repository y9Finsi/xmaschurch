extends Node
## Commands the existing F1 menu and sound tour handlers, not executable quickstart.

const MCP := preload("res://tools/tape_mcp_probe.gd")
const DREAM := "res://scenes/dreams/dream_1.tscn"
var _mcp := MCP.new()
var _outputs: String
var _dim: RID
var _steps: Array[String] = []

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _run() -> void:
	var tree := get_tree()
	tree.create_timer(135.0).timeout.connect(func(): print("DREAM1_DEBUG TIMEOUT"); tree.quit(2))
	_outputs = OS.get_cmdline_user_args()[0]
	tree.current_scene = null
	GameState.reset_game()
	assert(await _mcp.open(self))
	_dim = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_dim,true)
	var decoded: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/debug_locations.json"))
	assert(decoded is Dictionary)
	var menu := get_node("/root/DebugMenu")
	var fast: Dictionary
	var regular: Dictionary
	for spot: Dictionary in decoded["locations"]:
		if spot.get("id") == "dream_1":
			regular = spot
		if spot.get("id") == "dream_1_cutscene":
			fast = spot
	assert(not fast.is_empty() and not regular.is_empty())
	await menu._go_to(regular)
	var ordinary := tree.current_scene
	assert(ordinary.scene_file_path == DREAM and _stage(ordinary) == "INTRO" and ordinary.get_node("Apartment").visible)
	await tree.create_timer(.4).timeout
	assert(get_viewport().get_camera_3d().name == "StoryCamera")
	print("DREAM1_DEBUG ordinary sofa ok")
	await menu._go_to(fast)
	var late := tree.current_scene
	assert(late.scene_file_path == DREAM and late.get_node("TreeInteract").auto_play_cutscene)
	assert(_stage(late) in ["FALL","MEMORY","ANGEL"] and not late.get_node("Apartment").visible)
	assert(await _wait_for_angel(late))
	assert("До нового года" not in str(late.get_node("Player").get("_hint_full_text")))
	await _shot("dream1-assisted-angel.png")
	print("DREAM1_DEBUG fast menu after-ready Angel GPU ms median ",await _gpu())
	tree.unload_current_scene()
	await tree.process_frame
	var preset := load(DREAM) as PackedScene
	var early := preset.instantiate()
	early.get_node("TreeInteract").auto_play_cutscene = true
	tree.root.add_child(early)
	tree.current_scene = early
	assert(await _wait_for_angel(early) and not early.get_node("Apartment").visible)
	assert(get_viewport().get_camera_3d().name == "CutsceneCam")
	print("DREAM1_DEBUG fast preset before-ready ok")
	# Read the production F1 specs, rather than injecting stage selectors here.
	var shortcuts := {"dream_1_walk": "WALK", "dream_1_wake": "DIG", "dream_1_axe": "AXE"}
	for spec: Dictionary in decoded["locations"]:
		if not shortcuts.has(spec.get("id")):
			continue
		await menu._go_to(spec)
		var checkpoint := tree.current_scene
		var expected: String = shortcuts[spec["id"]]
		for frame in 1080:
			if _stage(checkpoint) == expected and checkpoint.get_node("Player").get("can_move"):
				break
			if _stage(checkpoint) == "WAKE" and checkpoint.get_node("Player").get("_hint_manual"):
				await _turn_memory_page()
			else:
				await tree.physics_frame
		assert(_stage(checkpoint) == expected, spec["id"] + " did not reach " + expected)
		assert(checkpoint.get_node("Player").get("can_move"))
		assert(not checkpoint.get_node("Apartment").visible)
		print("DREAM1_DEBUG F1 ",spec["id"]," → ",expected)
	# User-facing sound tour is verified at its exact Dream 1 stop (not its other stops).
	tree.unload_current_scene()
	await tree.process_frame
	var tour: Node
	for node: Node in tree.root.get_children():
		if node.has_method("next_stop") and node.has_method("_test_sauna"):
			tour = node
			break
	assert(tour != null)
	tour._index = 2
	await tour.next_stop()
	var clearing := tree.current_scene
	assert(clearing.scene_file_path == DREAM)
	assert(_stage(clearing) == "AXE" and not clearing.get_node("Apartment").visible and clearing.get_node("Approach").visible)
	assert(clearing.get_node("Player").get("can_move"))
	assert(tour._audio.playing and tour._audio.stream.resource_path.ends_with("tree_axe_1.wav"))
	print("DREAM1_DEBUG sound tour Axe GPU ms median ",await _gpu())
	await _shot("dream1-assisted-clearing.png")
	for i in [2,3]:
		GameState.day = i-1
		GameState.phase = GameState.Phase.NIGHT
		tree.change_scene_to_file("res://scenes/dreams/dream_%d.tscn" % i)
		await tree.scene_changed
		await tree.create_timer(.45).timeout
		var dream := tree.current_scene
		assert(not dream.has_signal("stage_changed") and dream.get_node_or_null("Apartment") == null)
		var cam := get_viewport().get_camera_3d()
		assert(cam and dream.is_ancestor_of(cam))
	print("DREAM1_DEBUG PASS ordinary, menu fast, preset fast, tour, dreams 2/3")
	tree.quit()

func _wait_for_angel(dream: Node) -> bool:
	for i in 1800:
		if _stage(dream) == "ANGEL" and dream.get_node("AngelSprite").visible:
			return true
		if _stage(dream) == "MEMORY":
			await _turn_memory_page()
		else:
			await get_tree().physics_frame
	return false

func _turn_memory_page() -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	await get_tree().process_frame
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	Input.parse_input_event(release)
	await get_tree().process_frame


func _stage(dream) -> String:
	return str(dream.Stage.keys()[dream.stage]) if is_instance_valid(dream) and dream.has_signal("stage_changed") else "not dream 1"

func _gpu() -> float:
	var times: Array[float] = []
	for i in 55:
		await get_tree().process_frame
		if i > 10:
			times.append(RenderingServer.viewport_get_measured_render_time_gpu(_dim))
	times.sort()
	return times[times.size()/2]

func _shot(name_: String) -> void:
	var r := await _mcp._send("runtime.screenshot",{"image_response_mode":"disk","save_path":"user://screenshots/"+name_})
	var p := str(r.get("path",""))
	assert(not p.is_empty(),str(r))
	var data := FileAccess.get_file_as_bytes(p)
	var file := FileAccess.open(_outputs.path_join(name_),FileAccess.WRITE)
	file.store_buffer(data)
	print("DREAM1_DEBUG MCP capture ",name_," ",data.size())
