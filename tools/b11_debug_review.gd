extends Node
## Regression. Launch with an isolated HOME; explicit test opt-in is required to
## avoid writing the player's F1 preference or using their story/checkpoints.
const STARTUP := "res://scenes/ui/startup.tscn"
const DREAM := "res://scenes/dreams/dream_1.tscn"
const CHURCH := "res://main.tscn"
const MCP := preload("res://tools/tape_mcp_probe.gd")
var seen: Array[String] = []
var host: SceneTree
var mcp := MCP.new()
var evidence_path: String

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	run.call_deferred()

func run() -> void:
	host = get_tree()
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not OS.get_user_data_dir().begins_with(args[0].path_join("Library/Application Support/")):
		printerr("Run b11_debug_review with an isolated Mac HOME supplied as the first argument.")
		host.quit(2)
		return
	evidence_path = args[1] if args.size() >= 2 else ""
	if not evidence_path.is_empty():
		assert(await mcp.open(self), "Runtime MCP expected for render capture")
	var test_cfg := ConfigFile.new()
	test_cfg.set_value("debug", "open", "plain" not in args)
	assert(test_cfg.save(DebugMenu.START_MENU) == OK)
	var guard := host.create_timer(95)
	guard.timeout.connect(func(): printerr("B11_F1 timed out"); host.quit(3))
	host.node_added.connect(func(n: Node):
		if n.get_parent() == host.root and n.scene_file_path in [DREAM, CHURCH]:
			seen.push_back(n.scene_file_path))
	host.current_scene = null
	assert(host.change_scene_to_file(STARTUP) == OK)
	await host.scene_changed
	var start := Time.get_ticks_msec()
	DebugMenu._start_project()
	await host.process_frame
	if "plain" in args:
		await wait_loaded()
		assert(seen == [CHURCH] and not DebugMenu._menu_open and not host.paused)
		assert(not GameState.has_entered_church)
		assert(DebugMenu._get_player().get_node("Head/PlayerPhantomCamera").tween_on_load)
		print("B11_F1 PLAIN PASS main loads once, preserves authored starting state and camera")
		host.quit()
		return
	assert(DebugMenu._menu_open and host.paused and seen.is_empty())
	print("B11_F1 direct menu visible after ",Time.get_ticks_msec()-start," ms (after initial scene); world loads=",seen.size())
	await capture("01-direct-menu")
	await assert_missing_keeps_scene()
	await select_id("dream_1_walk")
	assert(seen == [DREAM], "F1 selecting the dream must not create the church first")
	await capture("02-dream")
	for id in ["dream_1_axe", "church_start", "cemetery_rear", "cemetery_trail", "dream_1_walk"]:
		await press_key(KEY_F1)
		assert(DebugMenu._menu_open and host.paused)
		if id == "church_start":
			await assert_missing_keeps_scene()
		if id == "cemetery_trail":
			var before := host.current_scene
			await select_id(id)
			assert(host.current_scene == before, "cemetery points must reuse the loaded map")
		else:
			await select_id(id)
			if id == "church_start":
				await capture("03-church")
			elif id == "cemetery_rear":
				await capture("04-cemetery")
	await press_key(KEY_F1)
	assert(DebugMenu._menu_open and host.paused)
	await press_key(KEY_F1)
	assert(not DebugMenu._menu_open and not host.paused and DebugMenu._get_player().can_move)
	print("B11_F1 PASS direct, ordinary F1, recover, route, cemetery reuse, movement; loads=",seen)
	host.quit()

func wait_loaded() -> void:
	while DebugMenu._jump_in_progress:
		await host.process_frame
	assert(not DebugMenu._loading_cover.visible)

func select_id(id: String) -> void:
	var start := Time.get_ticks_msec()
	var entry: Dictionary = DebugMenu._locations.filter(func(item: Dictionary):return item.id == id).front()
	for row in DebugMenu._list_vbox.get_children():
		if row is HBoxContainer and row.get_child(0).text == entry.title:
			(row.get_child(0) as Button).pressed.emit()
			break
	assert(DebugMenu._jump_in_progress or not DebugMenu._menu_open)
	await wait_loaded()
	var player: Node3D = DebugMenu._get_player()
	assert(player != null and not host.paused and not DebugMenu._menu_open and player.can_move)
	assert(host.current_scene.scene_file_path == entry.scene)
	if entry.has("pos"):
		var p: Array = entry.pos
		assert(player.global_position.distance_to(Vector3(p[0],p[1],p[2])) < .1)
	print("B11_F1 arrived ", id, " in ", Time.get_ticks_msec()-start," ms; movement ready")

func assert_missing_keeps_scene() -> void:
	var previous := host.current_scene
	var old_day := GameState.day
	await DebugMenu._go_to({"scene":"res://missing-b11-fixture.tscn","day":3,"title":"Недоступная проверочная сцена"})
	assert(host.current_scene == previous and GameState.day == old_day)
	assert(DebugMenu._menu_open and host.paused and not DebugMenu._jump_in_progress and not DebugMenu._loading_cover.visible)
	assert("Не удалось" in DebugMenu._status_label.text)
	print("B11_F1 failed target preserves scene, state and menu")

func press_key(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.pressed = down
		Input.parse_input_event(event)
		await host.process_frame

func capture(label: String) -> void:
	if evidence_path.is_empty():
		return
	for i in 5:
		await get_tree().process_frame
		RenderingServer.force_draw(true, 0.0)
	RenderingServer.force_sync()
	var photo := await mcp.screenshot()
	assert(photo != null)
	assert(photo.save_png(evidence_path.path_join(label+".png")) == OK)
