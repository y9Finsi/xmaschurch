extends Node
## Regression; scripted orientation/E/W/Enter/Down/Esc, no position injection inside Dream 1.
## The main-scene fixture seeds only pre-bed Day 0 quest state and bedroom position.

const AngelActor := preload("res://scenes/characters/angelessa/angelessa_3d.gd")
const MEMORY := preload("res://scenes/dreams/dream_0/finale_memory.gd")
const MCP := preload("res://tools/tape_mcp_probe.gd")
const D0 := "res://scenes/dreams/dream_0.tscn"
const MAIN := "res://main.tscn"
const INTRO := "Всё лежишь... Так весь Новый год пропустишь, лёжа на диване. Я деньги положила на тумбочку, возьми их и ёлку купи, да мандаринов захвати."
const MEETING := "Здорова, старина! С наступающим! Сто лет не виделись, как живёшь?"
const COMMON := "Ну так же Новый год на носу! Вот и провожаем, тебя звать хотели, а ты сам пришёл! Айда к нам, Семёныч уже в гараже ждёт."
const OPTIONS := ["Вот это по-нашему! Идёмте, товарищи, идёмте!", "Не могу, хоть убейте. Жена за ёлкой послала, если узнает, скандал учинит, а мне это не нужно!"]
const THOUGHT := "А если подумать... Старый год проводить же надо, никто и не узнает."
const WAKES := ["Ну.. *ик* и повселились мы с васьком..","эээ.. Елка.. точно!! Нузжа куплюю *ик*","Стоп! Где мои деньги... божеее"]
const BOTTLE := ["Жена убьет...","Хотя..."]
const CLEARING := "Вот в самый раз... и топорик рядом.. как странно"
const GOALS := ["Возьмите деньги со стола","Найти магазин","Поищите деньги в сугробе рядом","Найти елку в лесу","Возьмите топор у пня","Срубите ёлку"]
const STAGES := ["CASH","EXIT","WALK","MEET","GARAGE","WAKE","DIG","REVEAL","TRAIL","AXE","CHOP","FALL","MEMORY","ANGEL","VOID_WALK","SEATED","FINAL_DROP","END"]
var standalone := true
var _mcp := MCP.new()
var _mcp_ready := false
var _d
var _p: CharacterBody3D
var _head: Node3D
var _ray: RayCast3D
var _out := ""
var _branch := 0
var _question := 0
var _final_choices := 0
var _flash_beats: Array[StringName] = []
var _stages: Array[String] = []
var _goals: Array[String] = []
var _hints: Array[String] = []
var _garage_lines: Array[String] = []
var _manual_pauses := 0
var _main_morning_count := 0
var _previous_was_morning := false
var _shots := false
var _compact := false
var _edge := false
var _finale_only := false
var _use_lift := false
var _failures := 0
var _memory_keys := false
var _capture_pose := false
var _pose_recorded := false
var _pose_shift_count := 0
var _dawn_movie := false
var _cover_draws: Array[String] = []
var _held_last := false
var _wake_confirmed := false
var _camera_start_gap := -1.0
var _wake_standing_position := Vector3.ZERO
var _final_bell_id := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not standalone:
		return
	var args := OS.get_cmdline_user_args()
	_out = args[0] if not args.is_empty() else "/tmp"
	_branch = int(args[1]) if args.size() >= 2 else 0
	_question = int(args[2]) if args.size() >= 3 else _branch
	_shots = "shots" in args
	_compact = "large-print" in args
	_edge = "edge" in args
	_memory_keys = "memory-keys" in args
	_capture_pose = "pose-clip" in args
	_dawn_movie = "dawn-movie" in args
	_finale_only = "finale-only" in args
	_use_lift = "lift" in args
	call_deferred("_run")

func _run() -> void:
	var tree := get_tree()
	SceneHandoff.destination_drawn.connect(_record_cover)
	tree.create_timer(440.0).timeout.connect(func():
		print("DREAM1_QA TIMEOUT ",_stage()," at ", _p.global_position if is_instance_valid(_p) else Vector3.ZERO)
		tree.quit(2))
	tree.current_scene = null
	GameState.reset_game()
	if _compact:
		TapePreferences.text_scale = 1.30
	_mcp_ready = await _mcp.open(self)
	assert(_mcp_ready, "Authentic Runtime MCP not available")
	var ok := await _play_dream(false)
	if is_instance_valid(tree.current_scene):
		tree.unload_current_scene()
	await preload("res://tools/qa_scene_lifecycle.gd").settle(tree,true)
	tree.quit(0 if ok else 1)


# Arm before the ordinary bed interaction so the same driver observes both
# handoffs. Unlike standalone mode, this never seeds Day 0 or resets state.
func arm_campaign(garage_branch: int, finale_choices: int) -> void:
	_branch = garage_branch
	_question = finale_choices
	SceneHandoff.destination_drawn.connect(_record_cover)
	GameState.state_changed.connect(_main_phase_log)


func play_campaign() -> bool:
	assert(not standalone and get_tree().current_scene.scene_file_path == D0)
	return await _play_dream(true)


func _play_dream(already_arrived: bool) -> bool:
	var tree := get_tree()
	if _finale_only:
		GameState.has_entered_church = true
		GameState.day0_stage = GameState.Day0Stage.BEDROOM
		GameState.phase = GameState.Phase.NIGHT
		GameState.state_changed.connect(_main_phase_log)
		var local: Node3D = (load(D0) as PackedScene).instantiate()
		local.set("debug_start", 3)
		tree.root.add_child(local)
		tree.current_scene = local
		_bind_player(local)
		_d.stage_changed.connect(func(value: String): _stages.append(value); print("DREAM1_QA STAGE ",value))
		_d.finale_flash.connect(_check_finale_flash)
		assert(await _wait_stage("AXE",4,true))
	else:
		if not already_arrived:
			await _leave_bed()
		_bind_player(tree.current_scene)
		_d.stage_changed.connect(func(value: String): _stages.append(value); print("DREAM1_QA STAGE ",value))
		_d.finale_flash.connect(_check_finale_flash)
		if _mcp_ready:
			var mcp_scene := await _mcp.read_node(_d)
			assert(mcp_scene.get("class") == "Node3D")
		assert(_player_count() == 1)
		assert(not _p.get("can_move"))
		assert(get_viewport().get_camera_3d() == _d.get_node("StoryCamera"))
		assert(not _d.get_node("SnowParticles").visible and not _d.get_node("WorldEnvironment").environment.fog_enabled)
		await _shot("01-sofa")
		assert(await _wait_stage("CASH",24,true))
		assert(INTRO in _hints)
		assert(_walking_camera_coherent())
		var apt := _d.get_node("Apartment") as Node3D
		var exit := apt.get_node("ExitDoor") as Node3D
		var cash := apt.get_node("Cash") as Node3D
		if _branch == 1:
			var child := apt.get_node("Family/Child/Talk") as Node3D
			var aim := child.global_position + Vector3.UP * .72
			assert(await _target(child, aim.x, aim.y, aim.z))
			await _tap(KEY_E)
			assert(await _wait_stage("CASH", 8, true))
			assert("Папа, а Дед Мороз правда подарит подарки? Я себя весь год хорошо вела!" in _hints and not _d.money_taken)
		# Original apartment plan; the authored fade transfers the player to the real fifth floor.
		assert(absf(_p.global_position.y)<.16,"original apartment staging floor")
		assert(await _route([apt.to_global(Vector3(.12,0,-1.1)),apt.to_global(Vector3(3.32,0,-1.1)),apt.to_global(Vector3(3.40,0,.55))],"CASH"))
		assert(await _target(exit,exit.global_position.x,1.1,exit.global_position.z))
		await _tap(KEY_E)
		assert(_stage() == "CASH" and not _d.money_taken and _p.status_label.text == GOALS[0])
		var cash_aim := cash.global_position
		assert(await _target(cash,cash_aim.x,cash_aim.y,cash_aim.z))
		await _shot("02-cash")
		# Hold the pickup key as during accidental repeated/held use: no second interaction.
		_key(KEY_E,true)
		await _ticks(24)
		assert(_stage() == "EXIT" and _d.money_taken and not cash.visible)
		assert(await _target(exit,exit.global_position.x,1.1,exit.global_position.z))
		await _ticks(35)
		assert(_stage() == "EXIT","same press reused at door")
		_key(KEY_E,false)
		await _ticks(2)
		await _tap(KEY_E)
		assert(await _wait_stage("WALK",5,true))
		assert(_walking_camera_coherent() and not apt.visible)
		assert(not _get_overlap_layer(cash) and not _get_overlap_layer(exit))
		assert(_d.get_node("SnowParticles").visible and absf(_p.global_position.y-11.484)<.16)
		print("D0QA APARTMENT original staging + fade to fifth-floor entry ok")
		var lullaby := _d.get_node_or_null("OutdoorLullaby") as AudioStreamPlayer
		assert(lullaby != null and not lullaby.playing, "Score must not play before the staircase exit")
		await _shot("03-yard")
		var s0 := _p.global_position
		await _pause_and_confirm("walking")
		assert(Vector2(_p.global_position.x - s0.x, _p.global_position.z - s0.z).length() < .12)
		var pre_meet := Vector2i(GameState.faith,GameState.temptation)
		var hall := _d.get_node("Yard/Residential/Entrance") as Node3D
		var stairs: Array[Vector3] = []
		if _use_lift:
			# Physical call button and cabin floor panel, actual in-game ray + E.
			assert(await _route([hall.to_global(Vector3(.70,0,1.0)),hall.to_global(Vector3(.65,0,1.90))],"WALK"))
			var button: Node3D = hall.get("call_bodies")[4]
			var call_point: Vector3 = button.global_position
			assert(await _target(button,call_point.x,call_point.y,call_point.z))
			await _tap(KEY_E)
			await _ticks(255)
			assert(hall.get("lift_open_floor")==4 and hall.get("cabin_floor")==4,"real lift arrived on fifth floor")
			assert(await _route([hall.to_global(Vector3(.90,0,2.33)),hall.to_global(Vector3(.90,0,3.68))],"WALK"))
			var panel: Node3D = hall.get("ride_panel")
			var panel_point: Vector3 = panel.global_position
			assert(await _target(panel,panel_point.x,panel_point.y,panel_point.z))
			await _tap(KEY_E)
			await _ticks(340)
			assert(hall.get("cabin_floor")==0 and hall.get("lift_open_floor")==0 and _p.can_move and absf(hall.to_local(_p.global_position).y-1.273)<.18,"real ride to first floor and restored control")
			print("D0QA LIFT fifth-to-first ok")
			for point in [Vector3(.90,0,2.13),Vector3(.30,0,1.0)]:
				stairs.append(hall.to_global(point))
		else:
			for floor_index in range(4):
				for point in [Vector3(-2.65,0,5.50),Vector3(-1.05,0,5.50),Vector3(-1.05,0,1.0)]:
					stairs.append(hall.to_global(point))
				if floor_index < 3:
					stairs.append(hall.to_global(Vector3(-2.65,0,1.0)))
		for point in [Vector3(.20,0,1.0),Vector3(.20,0,.2),Vector3(.20,0,-3.65)]:
			stairs.append(hall.to_global(point))
		stairs.append_array([Vector3(16,0,94),Vector3(5,0,89),Vector3(5,0,71),Vector3(16,0,65)])
		assert(await _route(stairs,"WALK"))
		assert(_d._tunnel_passed)
		assert(lullaby.playing and lullaby.volume_db > -31.0 and lullaby.volume_db < -19.0,
			"Expected quiet Lullaby under the wind after the real staircase exit")
		print("B11_LULLABY yard ",lullaby.volume_db," dB")
		assert(_p.global_position.y > -.20)
		if _edge:
			# Drive a genuinely different side of the trigger instead of testing only its middle.
			assert(await _route([Vector3(12.6,0,51),Vector3(12.6,0,46),Vector3(16,0,43)],"WALK"))
			_key(KEY_SPACE,true)
			var ok := await _route([Vector3(19,0,35)],"WALK","MEET")
			_key(KEY_SPACE,false)
			assert(ok)
		else:
			assert(await _route([Vector3(18.65,0,48),Vector3(18.5,0,43),Vector3(16,0,35)],"WALK","MEET"))
		assert(await _wait_stage("MEET",3))
		assert(lullaby.playing, "Music should stay under the meeting")
		print("B11_LULLABY meeting ",lullaby.volume_db," dB")
		assert(not _p.get("can_move"))
		assert(await _drive_garage())
		assert(_d.garage_branch == _branch)
		assert(MEETING in _garage_lines and COMMON in _garage_lines and "Здорово, мужики, и вас тоже. Да всё так же, потихоньку. А вы чего собрались-то?" in _garage_lines)
		assert((THOUGHT in _garage_lines) == (_branch == 1))
		assert(Vector2i(GameState.faith,GameState.temptation) == pre_meet)
		assert(await _wait_stage("WAKE",7))
		assert(not lullaby.playing and is_equal_approx(lullaby.volume_db, -80.0),
			"Lullaby should fade at the garage, not persist during the return to the shop")
		print("B11_LULLABY PASS silence restored at the garage/WAKE boundary")
		# The authored yard no longer disappears wholesale after the garage.
		# Its continuous shells/colliders remain; only the completed cast leaves.
		assert(_d.get_node("Yard/Residential").visible and _d._after_garage_world and not _d.money_taken)
		assert(not _d.get_node("Yard/Residential/Companions").visible)
		var shop: Node3D = _d.get_node("Yard/Shop")
		var lamp: Node3D = _d.get_node("Yard/Lamp")
		assert(shop.visible and lamp.visible)
		await get_tree().create_timer(.72).timeout
		await _shot("05-wake")
		assert(await _wait_stage("DIG",17,true))
		for line: String in WAKES:
			assert(line in _hints, "missing wake thought: "+line)
		assert(_walking_camera_coherent() and absf(_d._warp_amount) < .001)
		var drift := _d.get_node("Yard/DigDrift") as Node3D
		var bottle := _d.get_node("Yard/Bottle") as Node3D
		assert(not bottle.visible)
		assert(await _route([Vector3(16.12,0,28.10)],"DIG"))
		var drift_p := drift.global_position + Vector3.UP * .43
		assert(await _target(drift,drift_p.x,drift_p.y,drift_p.z))
		_key(KEY_E,true)
		await _ticks(29)
		assert(_p.get("hold_bar").visible and _p.get("hold_bar").value > .08 and _stage() == "DIG")
		_key(KEY_E,false)
		await _ticks(4)
		assert(not _p.get("hold_bar").visible and not bottle.visible)
		_key(KEY_E,true)
		await _ticks(25)
		assert(_p.get("hold_bar").value < .42 and _p.get("hold_bar").visible)
		var turn_away := _head.global_position + Vector3.FORWARD * 4.0
		_aim(turn_away)
		await _ticks(13)
		assert(not _p.get("hold_bar").visible and not bottle.visible,"look away failed to reset hold")
		_key(KEY_E,false)
		await _ticks(3)
		assert(await _target(drift,drift_p.x,drift_p.y,drift_p.z))
		_key(KEY_E,true)
		await _ticks(24)
		assert(_stage() == "DIG" and _p.get("hold_bar").visible)
		await _pause_and_confirm("dig-hold")
		_key(KEY_E,false)
		await _ticks(5)
		assert(not _p.get("hold_bar").visible and not bottle.visible)
		_key(KEY_E,true)
		assert(await _wait_stage("REVEAL",3))
		await _ticks(10)
		assert(bottle.visible and not drift.visible and not _get_overlap_layer(drift))
		_key(KEY_E,false)
		await _shot("06-bottle")
		await _pause_and_confirm("reveal")
		assert(await _wait_stage("TRAIL",9,true))
		assert(BOTTLE[0] in _hints and BOTTLE[1] in _hints)
		assert(_walking_camera_coherent())
		assert(await _route([Vector3(8,0,21),Vector3(4,0,15),Vector3(1,0,11),Vector3(0,0,4),Vector3(0,0,-6)],"TRAIL","AXE"))
		_aim(Vector3(-.9,1.41,-13.5))
		assert(await _wait_stage("AXE",2,true))
		await _ticks(4)
		assert(CLEARING in _hints)
	assert(not _d.axe_taken)
	var pine := _d.get_node("TreeInteract") as Node3D
	# A separate route to the live tree collider before retrieving the axe.
	assert(await _route([Vector3(.2,0,-10.85)],"AXE"))
	assert(await _target(pine,pine.global_position.x,1.46,pine.global_position.z))
	await _tap(KEY_E)
	assert(int(pine.get("_chops")) == 0)
	var axe := _d.get_node("Approach/AxePickup") as Node3D
	assert(await _target(axe,axe.global_position.x,axe.global_position.y,axe.global_position.z))
	await _shot("08-axe")
	_key(KEY_E,true)
	await _ticks(12)
	assert(_stage() == "CHOP" and _d.axe_taken and _p.get("held_item") == null)
	assert(await _target(pine,pine.global_position.x,1.46,pine.global_position.z))
	await _ticks(30)
	assert(pine.get("_chops") == 0)
	_key(KEY_E,false)
	await _ticks(3)
	_key(KEY_E,true)
	await _ticks(8)
	await _shot("08-snow")
	await _ticks(24)
	assert(pine.get("_chops") == 1,"held E repeated axe swing")
	_key(KEY_E,false)
	await _ticks(16)
	await _tap(KEY_E)
	for i in 12:
		if pine.get("_chops") == 2:
			break
		await get_tree().physics_frame
	assert(pine.get("_chops") == 2)
	await _ticks(18)
	_key(KEY_E,true)
	var headless := DisplayServer.get_name() == "headless"
	if not headless:
		_mouse(true)
	await _ticks(6)
	assert(pine.get("_chops") == 3 and _stage() == "FALL")
	assert(not _p.get("can_move"))
	var sweep_deadline := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < sweep_deadline and not is_instance_valid(pine.get("_overlay")):
		await get_tree().process_frame
	assert(is_instance_valid(pine.get("_overlay")))
	assert((pine.get("_overlay") as ColorRect).color.a < .18)
	assert(get_viewport().get_camera_3d().name == "TreeImpactView")
	var tree_yaw_before_black: float = pine.get_node("TreeVisual").rotation.y
	await _ticks(4)
	await _shot("08-impact")
	await get_tree().create_timer(2.9,false).timeout
	assert(_stage()=="FALL" and not _p.can_move and get_viewport().get_camera_3d().name=="CutsceneCam")
	assert(pine.get("_overlay").color.a<.6 and not _d.get_node("AngelSprite").visible)
	await _shot("08b-under-tree")
	assert(await _wait_stage("MEMORY",10))
	assert(not is_equal_approx(tree_yaw_before_black, pine.get_node("TreeVisual").rotation.y))
	var memory := pine.get_node("FinaleMemory")
	assert((pine.get("_overlay") as ColorRect).color == Color.BLACK)
	await get_tree().create_timer(1.20).timeout
	assert(memory.page == 0 and not _p.get("can_move"), "held mouse triggered a page")
	if not headless:
		_mouse(false)
	_key(KEY_E,false)
	await _ticks(2)
	var revealed_on_click := 0
	for index in MEMORY.PAGES.size():
		var thought := memory.get_node("Page/Thought") as Label
		assert(memory.page == index and thought.text.replace("\n", " ") == MEMORY.PAGES[index][0],
			"wrong memory page: expected %d, got %d" % [index, memory.page])
		if memory.get("_reveal").is_active():
			await _memory_confirm(headless)
			assert(memory.page == index and thought.visible_characters == thought.text.length(),
				"click must complete the active line before turning the page")
			revealed_on_click += 1
		assert(thought.text == MEMORY.PAGES[index][0], "reveal must restore original page text")
		if index == 4:
			await _shot("09-memory")
		# A press can land while the main OS window is switching between QA
		# clients. Verify progression before issuing a new press so we never
		# accidentally skip a page, or mistake delayed input for a story bug.
		for attempt in 3:
			await _memory_confirm(headless)
			if not is_instance_valid(memory) or memory.page > index:
				break
			await get_tree().create_timer(.10).timeout
			if not is_instance_valid(memory) or memory.page > index:
				break
		assert(not is_instance_valid(memory) or memory.page == index + 1, "memory page did not advance")
	assert(revealed_on_click > 0)
	assert(await _wait_stage("ANGEL",36))
	assert("Пальцев не чувствую… Сколько я здесь пролежал?" in _hints)
	await _shot("09b-forest-angel")
	assert(get_viewport().get_camera_3d().name == "CutsceneCam")
	var before := Vector2i(GameState.faith,GameState.temptation)
	assert(await _drive_finale_dialogue("dream_1_angel.dialogue", [["Верю.", "…"]], "VOID_WALK"))
	assert(_p.get("can_move") and get_viewport().get_camera_3d().name == "FinaleWalkCamera")
	var room: Node3D = _d.get_node("FinaleVoid")
	var wood_chair: Node3D = room.get_node("WoodChairInteract")
	_check_chair_grounding(wood_chair)
	var chair: Node3D = room.get_node("ArmchairReveal")
	assert(not chair.visible and not _d.get_node("SnowParticles").visible)
	var angel := chair.get_node("Angelessa") as AngelActor
	var angel_anchor := angel.global_transform
	var angel_view := angel.get_node("RigViewport") as SubViewport
	assert(angel_view.render_target_update_mode == SubViewport.UPDATE_DISABLED)
	assert(not _d.get_node("WorldEnvironment").environment.fog_enabled)
	assert(_p.global_position.distance_to(wood_chair.global_position) > 13.0 and wood_chair.call("get_prompt") == "")
	await _shot("10-void-arrival")
	assert(await _route([room.to_global(Vector3(0.0,0.0,1.11))],"VOID_WALK"))
	var stool_target := wood_chair.global_position + Vector3.UP * .33
	assert(await _target(wood_chair,stool_target.x,stool_target.y,stool_target.z))
	assert(wood_chair.call("get_prompt") == "[E] Сесть")
	var chair_anchor := chair.global_transform
	_key(KEY_E,true)
	assert(await _wait_stage("SEATED",3))
	await _ticks(64)
	_key(KEY_E,false)
	await _ticks(160)
	assert(chair.visible and not _p.get("can_move") and get_viewport().get_camera_3d() == _d.get_node("StoryCamera"))
	assert(wood_chair.call("get_prompt") == "")
	assert(angel.global_transform == angel_anchor and angel.billboard_mode == 2)
	assert(angel.is_opening_pose and angel.get_rig().visible)
	assert(angel_view.get_node_or_null("OpeningRig") == null and angel._layers.sync_with_source)
	var angel_rig_before := angel.get_rig()
	angel.posture_shift_started.connect(func(): _pose_shift_count += 1)
	_check_angelessa_seat_fit(angel, chair)
	_check_angelessa_finish(angel)
	await _shot("11-seated")
	await _check_angelessa_speech(angel)
	assert(await _drive_finale_dialogue("dream_1_angelessa.dialogue", [["Кто ты?", "…"],["Что происходит??", "…"],["Всё так просто?", "…"]], "FINAL_DROP"))
	assert(_pose_shift_count == 1 and not angel.is_opening_pose)
	assert(angel_view.get_node_or_null("OpeningRig") == null)
	assert(angel.get_rig() == angel_rig_before and angel.get_node("RigViewport") == angel_view)
	var camera := get_viewport().get_camera_3d()
	assert(camera == _d.get_node("StoryCamera"))
	var fall_started := Time.get_ticks_msec()
	var initial_pair_gap := camera.global_position.y - wood_chair.global_position.y
	var stool_start := wood_chair.global_position.y
	var body_start := _p.global_position.y
	await _ticks(6)
	assert(camera.global_rotation.x > -.43 and chair.global_transform == chair_anchor)
	assert(angel.global_transform == angel_anchor and angel.get_rig().get("speech_open") == 0.0)
	await _shot("12-drop-start")
	var fall_frame := room.get("_fall_streaks") as ShaderMaterial
	while float(fall_frame.get_shader_parameter("progress")) < .32:
		await get_tree().process_frame
	assert(wood_chair.global_position.y < stool_start - .18 and _p.global_position.y < body_start - .18)
	assert(absf(camera.global_position.y - wood_chair.global_position.y - initial_pair_gap) < .04,
		"camera and wood_chair did not keep the same world-space fall initially")
	var face := room.to_global(Vector3(.15,1.04,-1.83))
	assert(camera.global_rotation.x > .5 and camera.is_position_in_frustum(face))
	assert(chair.global_transform == chair_anchor and not _p.get("can_move"))
	var stool_early := wood_chair.global_position.y
	var player_early := camera.global_position.y
	var body_early := _p.global_position.y
	await _shot("13-drop-follow-angel")
	while float(fall_frame.get_shader_parameter("progress")) < .72:
		await get_tree().process_frame
	assert(wood_chair.global_position.y < stool_early and camera.global_position.y < player_early and _p.global_position.y < body_early)
	assert(camera.global_position.y - wood_chair.global_position.y < player_early - stool_early - .45)
	assert(chair.global_transform == chair_anchor and room.get_node("InvisibleFloorAndBounds").collision_layer == 0)
	assert(angel.global_transform == angel_anchor)
	assert(room.get_node("FinaleFallAir").playing)
	assert(wood_chair.global_position.y > camera.global_position.y)
	assert(camera.global_rotation.x > 1.18 and camera.is_position_in_frustum(face))
	assert((-camera.global_basis.z).dot(camera.global_position.direction_to(face)) > .99)
	await _shot("14-drop-angel-above")
	while float(fall_frame.get_shader_parameter("progress")) < .96:
		await get_tree().process_frame
	var cached := _d.get("_church_warm_cache") is PackedScene
	assert(cached or _d.get("_church_requested"), "morning load never started")
	print("DREAM1_QA late fall cached=",cached,", elapsed ms ",Time.get_ticks_msec()-fall_started)
	var bell := get_tree().root.get_node_or_null("Dream1FinalDropBell") as AudioStreamPlayer
	assert(bell != null and bell.playing)
	_final_bell_id = bell.get_instance_id()
	var tail_probe_at := Time.get_ticks_msec()
	assert(await _await_main_scene())
	print("DREAM1_QA bell after handoff: ", is_instance_valid(bell), ", handoff took ", Time.get_ticks_msec() - tail_probe_at, " ms from drop proof")
	assert(is_instance_valid(bell), "bell was freed at the scene handoff")
	assert(tree.current_scene.scene_file_path == MAIN)
	var wake_deadline := Time.get_ticks_msec() + 9000
	while SceneHandoff.busy and Time.get_ticks_msec() < wake_deadline:
		await tree.process_frame
	assert(not SceneHandoff.busy)
	await tree.create_timer(.66).timeout
	var waking := tree.current_scene.get_node("Игрок") as CharacterBody3D
	var mark := tree.current_scene.get_node("Точки/Пробуждение") as Node3D
	assert(GameState.day == 1 and GameState.phase == GameState.Phase.DAY and _main_morning_count == 1)
	assert(GameState.faith == before.x and GameState.temptation == before.y)
	assert(not waking.get("can_move") and not waking.get("is_fading"))
	assert(waking.global_position.distance_to(mark.global_position) < .45)
	assert(_wake_camera_gap(waking) < .12, "wake camera did not settle at the bed")
	assert(GameState.current_tasks.keys() == ["clean_yard", "chop_wood", "deliver_water"])
	assert(not SceneHandoff.busy and not SceneHandoff.get_node("PersistentSceneCover/OpaqueCover").visible)
	assert(_cover_draws == ([MAIN] if _finale_only else [D0, MAIN]), str(_cover_draws))
	assert(_wake_confirmed)
	if not await _check_day1_chapter(waking):
		return false
	if not already_arrived and "day1-morning" in OS.get_cmdline_user_args():
		var morning: RefCounted = load("res://tools/day1_morning_route.gd").new()
		if not await morning.run(self, tree.current_scene, _shot, true):
			push_error("Morning route: " + str(morning.failures))
			return false
	if _dawn_movie:
		await _show_playable_wake(waking)
		print("DREAM1_MOVIE_END frame ", Engine.get_process_frames())
	if not _finale_only:
		assert(_goals == GOALS, "wrong objective order: "+str(_goals))
		assert(_manual_pauses >= 4)
	assert(_stages == (STAGES.slice(9) if _finale_only else STAGES),"wrong stage order: "+str(_stages))
	assert(_final_choices == 4 and _flash_beats == [&"forest", &"transfer", &"seat"])
	if not already_arrived and "reload-day1" in OS.get_cmdline_user_args():
		if not await _check_day1_reload():
			return false
	print("DREAM1_QA PASS branch=",_branch," question=",_question," edge=",_edge," goals=",_goals," pauses=",_manual_pauses," day=",GameState.day," faith=",GameState.faith," failures=",_failures)
	return _failures == 0

func _leave_bed() -> void:
	var tree := get_tree()
	GameState.has_entered_church = true
	GameState.day0_stage = GameState.Day0Stage.BEDROOM
	GameState.phase = GameState.Phase.NIGHT
	var error := tree.change_scene_to_file(MAIN)
	assert(error == OK)
	await tree.scene_changed
	var world := tree.current_scene
	_bind_player(world,"Игрок")
	await tree.create_timer(1.5).timeout
	var bed := world.get_node("Жилое крыло/Спальня/Кровать") as Node3D
	assert(bed.call("can_sleep"))
	# Start the test at the bedroom spawn; input reaches the actual bed through raycast.
	var marker := world.get_node("Точки/Пробуждение") as Node3D
	_p.global_position = marker.global_position + Vector3.UP*.03
	_p.velocity = Vector3.ZERO
	await _ticks(10)
	assert(await _target(bed,bed.global_position.x,bed.global_position.y + .16,bed.global_position.z))
	GameState.state_changed.connect(_main_phase_log)
	await _tap(KEY_E)
	# ResourceLoader runs on real worker threads. A headless --fixed-fps
	# test can burn through 300 simulated frames before a single disk load.
	var deadline:=Time.get_ticks_msec()+18000
	while Time.get_ticks_msec()<deadline:
		if tree.current_scene != null and tree.current_scene.scene_file_path == D0:
			return
		if DisplayServer.get_name()=="headless": OS.delay_msec(4)
		await tree.process_frame
	assert(false, "physical E on bed did not reach Dream 1")

func _main_phase_log() -> void:
	var is_morning := GameState.day == 1 and GameState.phase == GameState.Phase.DAY
	if is_morning and not _previous_was_morning:
		_main_morning_count += 1
	_previous_was_morning = is_morning

func _bind_player(scene: Node, name_: String = "Player") -> void:
	_d = scene
	_p = scene.get_node(name_) as CharacterBody3D
	_head = _p.get_node("Head") as Node3D
	_ray = _head.get_node("RayCast3D") as RayCast3D

func _process(_delta: float) -> void:
	if not is_instance_valid(_d) or _d.scene_file_path != D0:
		return
	var obj := _p.get_node_or_null("CanvasLayer/StatusLabel") as Label if is_instance_valid(_p) else null
	if obj and obj.visible and not obj.text.is_empty() and (_goals.is_empty() or _goals.back() != obj.text):
		_goals.append(obj.text)
	if is_instance_valid(_p):
		var hint := str(_p.get("_hint_full_text"))
		if not hint.is_empty() and hint not in _hints:
			_hints.append(hint)
			print("DREAM1_QA HINT ",hint)

func _player_count() -> int:
	return get_tree().get_nodes_in_group("player").size()

func _walking_camera_coherent() -> bool:
	var camera := get_viewport().get_camera_3d()
	if not camera or not is_instance_valid(_head):
		return false
	return camera == _p.get_node("Camera3D") and absf(camera.global_rotation.z) < .02 and camera.global_position.distance_to(_head.global_position) < .16

func _get_overlap_layer(body: Node3D) -> int:
	return int(body.get("collision_layer"))

func _stage() -> String:
	if is_instance_valid(_d) and _d.scene_file_path == D0 and _d.has_signal("stage_changed"):
		return str(_d.Stage.keys()[_d.stage])
	return "no dream stage"

func _wait_stage(name_: String, seconds: float, controllable: bool = false) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000.)
	while Time.get_ticks_msec() < end:
		if _stage() == name_ and (not controllable or (is_instance_valid(_p) and _p.get("can_move"))):
			return true
		if is_instance_valid(_p) and _p._hint_manual and not _p._hint_reveal.is_active():
			await _tap(KEY_ENTER)
		await get_tree().process_frame
	push_error("expected "+name_+" got "+_stage())
	return false

func _pause_and_confirm(label: String) -> void:
	var stage := _stage()
	await _tap(KEY_ESCAPE)
	await _ticks(3)
	assert(get_tree().paused,"Escape did not pause: "+label)
	var camera := get_viewport().get_camera_3d()
	var at := camera.global_position
	var turn := camera.global_rotation
	await get_tree().create_timer(.48).timeout
	var stable := get_tree().paused and _stage() == stage and get_viewport().get_camera_3d() == camera and camera.global_position.distance_to(at) < .06 and camera.global_rotation.distance_to(turn) < .035
	if not stable:
		print("DREAM1_QA PAUSE DRIFT ",label," ",camera.global_position.distance_to(at)," ",camera.global_rotation.distance_to(turn)," ",stage,"→",_stage())
	await _tap(KEY_ESCAPE)
	await _ticks(4)
	assert(not get_tree().paused,"did not resume: "+label)
	if not stable:
		_failures += 1
		push_error("moving camera/state during pause: "+label)
	_manual_pauses += 1


func _drive_garage() -> bool:
	var captured := false
	var paused_choice := false
	var chosen := false
	var deadline := Time.get_ticks_msec() + 24000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if _stage() == "GARAGE":
			assert(chosen)
			await _pause_and_confirm("garage rail")
			return true
		var b := _balloon("dream_1_garage.dialogue")
		if not is_instance_valid(b) or b.dialogue_line == null:
			continue
		var line := b.dialogue_line.text
		if _garage_lines.is_empty() or _garage_lines.back() != line:
			_garage_lines.append(line)
			print("DREAM1_QA GARAGE ",line)
		if b.responses_menu.is_visible_in_tree() and not chosen:
			assert(b.dialogue_line.responses.size() == 2)
			for index in 2:
				assert(b.dialogue_line.responses[index].text == OPTIONS[index])
			assert(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
			if not paused_choice:
				paused_choice = true
				var previously_focused := get_viewport().gui_get_focus_owner()
				await _pause_and_confirm("garage dialogue")
				var now_focused := get_viewport().gui_get_focus_owner()
				assert(is_instance_valid(previously_focused) and previously_focused == now_focused,
					"Garage choice focus lost after Escape: %s -> %s" % [str(previously_focused), str(now_focused)])
			if not captured:
				captured = true
				await _shot("04-garage-choice")
				var label := b.dialogue_label
				var rect := label.get_global_rect()
				assert(rect.position.y > 0.0 and rect.end.y < get_viewport().get_visible_rect().size.y and rect.position.x >= 0.0)
			if _branch == 1:
				await _tap(KEY_DOWN)
			await _tap(KEY_ENTER)
			chosen = true
		elif b.dialogue_label.is_typing or b.is_waiting_for_input:
			await _tap(KEY_E)
	return false

func _drive_finale_dialogue(filename: String, choices: Array, next_stage: String) -> bool:
	var decision := 0
	var deadline := Time.get_ticks_msec() + 40000
	while Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
		if _stage() == next_stage:
			return decision == choices.size()
		var b := _balloon(filename)
		if not is_instance_valid(b) or b.dialogue_line == null:
			continue
		if b.responses_menu.is_visible_in_tree():
			assert(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and decision < choices.size())
			assert(b.dialogue_line.responses.size() == 2)
			for index in 2:
				assert(b.dialogue_line.responses[index].text == choices[decision][index])
			if ((_question >> _final_choices) & 1) == 1:
				await _tap(KEY_DOWN)
			decision += 1
			_final_choices += 1
			await _tap(KEY_ENTER)
		elif b.dialogue_label.is_typing or b.is_waiting_for_input:
			if _dawn_movie and not _held_last and filename == "dream_1_angelessa.dialogue" and decision == choices.size() and b.dialogue_line.text.begins_with("Это уже зависит"):
				if not b.is_waiting_for_input:
					continue
				_held_last = true
				print("DREAM1_MOVIE_START frame ", Engine.get_process_frames())
				await get_tree().create_timer(1.72).timeout
			await _tap(KEY_E)
	return false


func _record_cover(path: String) -> void:
	_cover_draws.append(path)
	var panel := SceneHandoff.get_node("PersistentSceneCover/OpaqueCover") as ColorRect
	assert(panel.is_visible_in_tree() and panel.color == Color.BLACK and panel.material == null)
	if DisplayServer.get_name() != "headless":
		var image := get_viewport().get_texture().get_image()
		for ratio: Vector2 in [Vector2(.015,.02), Vector2(.98,.02), Vector2(.5,.5), Vector2(.02,.975), Vector2(.98,.975)]:
			var xy := Vector2i(ratio * Vector2(image.get_size()))
			var pixel := image.get_pixelv(xy)
			assert(maxf(pixel.r, maxf(pixel.g, pixel.b)) < .008, "uncovered first render: %s at %s" % [pixel, xy])
	print("DREAM1_QA COVER: first destination draw opaque ", path, " at ", Engine.get_process_frames())
	if path == MAIN:
		var hero := get_tree().get_first_node_in_group("player")
		assert(SceneHandoff.dream_dawn_arrival() and not hero.can_move and hero.is_fading)
		var pillow := get_tree().current_scene.get_node("Точки/День 1 — подушка") as Marker3D
		var camera := get_viewport().get_camera_3d()
		_wake_standing_position = (hero as Node3D).to_global(Vector3(0, 1.7, 0))
		_camera_start_gap = camera.global_position.distance_to(_wake_standing_position)
		assert(camera.global_position.distance_to(pillow.global_position) < .04 and _camera_start_gap > .8,
			"first covered render did not use the pillow")
		var old_bell := get_tree().root.get_node_or_null("Dream1FinalDropBell") as AudioStreamPlayer
		assert(old_bell and old_bell.get_instance_id() == _final_bell_id and old_bell.playing)
		assert(get_tree().root.get_children().filter(func(n: Node): return n is AudioStreamPlayer and n.name == "Dream1FinalDropBell").size() == 1)
		_check_wake_focus.call_deferred()


func _check_wake_focus() -> void:
	var timer := get_tree().create_timer(1.04)
	await timer.timeout
	var panel := SceneHandoff.get_node("PersistentSceneCover/OpaqueCover") as ColorRect
	var eye := panel.material as ShaderMaterial
	assert(eye and eye.shader.resource_path.ends_with("dawn_eye.gdshader"))
	assert(float(eye.get_shader_parameter("progress")) > .1)
	var hero := get_tree().get_first_node_in_group("player")
	assert(not hero.can_move)
	var in_flight := get_viewport().get_camera_3d().global_position.distance_to(_wake_standing_position)
	assert(in_flight > .12 and in_flight < _camera_start_gap - .1,
		"reveal did not overlap the pillow rise: %s from %s" % [in_flight, _camera_start_gap])
	await _shot("15-day1-pillow-rise")
	print("DREAM1_QA PILLOW: rise under wake diffusion; initial %.2fm, opening %.2fm" %
		[_camera_start_gap, in_flight])
	_wake_confirmed = true


func _check_day1_chapter(hero: CharacterBody3D) -> bool:
	var flow := get_tree().current_scene.get_node("Системы/Смена дня")
	var card := flow.get_node_or_null("MorningChapterUI/TitleCard") as VBoxContainer
	assert(card and card.is_visible_in_tree(), "missing Day 1 title at end of wake flight")
	assert((card.get_node("Title") as Label).text == "ДЕНЬ 1")
	assert((card.get_node("Subtitle") as Label).text == "Новый пастырь")
	assert(not SceneHandoff.busy and _wake_camera_gap(hero) < .12)
	assert(not hero.can_move and not hero.hint_label.visible)
	var quiet_seconds := 0.0
	var frame := 0
	while card.modulate.a < .96 and frame < 150:
		assert(not hero.hint_label.visible and not hero.has_active_hint())
		await get_tree().process_frame
		quiet_seconds += get_process_delta_time()
		frame += 1
	assert(card.modulate.a >= .96 and not hero.hint_label.visible)
	if "chapter-shot" in OS.get_cmdline_user_args():
		const FRAME := "Xmaschurch-Day1-Title.png"
		var result := await _mcp._send("runtime.screenshot", {
			"image_response_mode": "disk",
			"save_path": "user://screenshots/" + FRAME,
		})
		var path := str(result.get("path", ""))
		var data := FileAccess.get_file_as_bytes(path)
		var output := FileAccess.open(_out.path_join(FRAME), FileAccess.WRITE)
		assert(output and not data.is_empty(), "could not save Runtime MCP screenshot: " + str(result))
		output.store_buffer(data)
		output.close()
	var deadline := Time.get_ticks_msec() + 5000
	while is_instance_valid(card) and Time.get_ticks_msec() < deadline:
		if card.is_visible_in_tree():
			assert(not hero.hint_label.visible and not hero.has_active_hint(), "morning thought overlaps the chapter card")
		await get_tree().process_frame
		quiet_seconds += get_process_delta_time()
	assert(not is_instance_valid(card) and hero.can_move)
	if get_tree().get_first_node_in_group("day1_morning"):
		assert(quiet_seconds >= 1.5, "chapter did not leave a quiet reading interval")
		var wait_frames := 0
		while not hero.has_active_hint() and wait_frames < 180:
			await get_tree().physics_frame
			wait_frames += 1
		assert(GameState.day1_routine.get("morning_step") == "intro")
		# Check the authored line bound to the typewriter, not a partial visual prefix.
		assert(hero.hint_label.visible and hero.has_active_hint() and hero.get("_hint_full_text") == "Так вот что это за место…")
	print("DREAM1_QA TITLE: after visible wake; no thought overlap; released movement")
	return true


func _check_day1_reload() -> bool:
	var tree := get_tree()
	assert(tree.reload_current_scene() == OK)
	await tree.scene_changed
	var flow := tree.current_scene.get_node("Системы/Смена дня")
	var elapsed := 0.0
	while elapsed < 3.9:
		assert(not flow.has_node("MorningChapterUI"), "Day 1 chapter replayed on scene reload")
		await tree.process_frame
		elapsed += get_process_delta_time()
	assert(GameState.day == 1 and tree.current_scene.get_node("Игрок").can_move)
	print("DREAM1_QA TITLE: does not replay on Day 1 reload")
	return true


func _wake_camera_gap(hero: Node) -> float:
	var camera := get_viewport().get_camera_3d()
	var tracker := hero.get_node("Head/PlayerPhantomCamera") as Node3D
	assert(camera == hero.get_node("Camera3D"))
	return camera.global_position.distance_to(tracker.global_position)


func _show_playable_wake(pawn: CharacterBody3D) -> void:
	var before := pawn.global_position
	var routes := ["move_forward", "move_left", "move_right", "move_back"]
	var basis := pawn.global_basis
	var directions := [-basis.z, -basis.x, basis.x, basis.z]
	for i in 4:
		if pawn.test_move(pawn.global_transform, directions[i] * .44):
			continue
		Input.action_press(routes[i])
		await get_tree().create_timer(.32).timeout
		Input.action_release(routes[i])
		break
	assert(before.distance_to(pawn.global_position) > .15, "waking player did not move under normal input")
	await get_tree().create_timer(1.1).timeout


func _check_angelessa_finish(angel: SpriteRig3D) -> void:
	var mesh := angel.get_node("Quad") as MeshInstance3D
	var finish := mesh.material_override as ShaderMaterial
	assert(finish != null and finish.shader.resource_path.ends_with("/angel_pilot_finish.gdshader"))
	assert(finish.get_shader_parameter("seated_feathers") == true and finish.get_shader_parameter("use_surface_masks") == true)
	var normal := finish.get_shader_parameter("relief_map") as Texture2D
	var masks := finish.get_shader_parameter("surface_masks") as Texture2D
	assert(normal != null)
	assert(normal.resource_path == angel.rig_def.composite_normal)
	assert(normal.resource_path.contains("/angelessa_direct/"))
	assert(normal.get_width() == 1184 and normal.get_height() == 2064)
	assert(masks != null and masks.get_width() == 592 and masks.get_height() == 1032)
	assert(finish.get_shader_parameter("live_albedo") == angel.get_node("RigViewport").get_texture())
	# The old per-scene normal_strength is retained as authored metadata.
	# In the Angelessa finish relief is exactly 1.44, not the
	# historical double scaling (.72 * 1.08). Rim and highlights are also exact.
	assert(angel.motion_profile != null)
	assert(is_equal_approx(angel.motion_profile.relief, 1.44))
	var live_style: Vector4 = finish.get_shader_parameter("live_style")
	assert(is_equal_approx(live_style.x,1.44) and is_equal_approx(live_style.z,1.44))
	assert(is_equal_approx(float(finish.get_shader_parameter("relief_depth")), 1.44))
	if DisplayServer.get_name() != "headless":
		var data := normal.get_image()
		assert(data != null and data.has_mipmaps())
		var face_anchor := Vector2i(320,173) if bool(angel.get("is_opening_pose")) else Vector2i(314,217)
		var face := data.get_pixelv(face_anchor * 2)
		assert(Vector2(face.r - .5, face.g - .5).length() < .31 and face.b > .89)
		var moved := 0
		for x in range(38, 180, 5):
			for y in range(125, 424, 5):
				var n := data.get_pixel(x * 2, y * 2)
				if Vector2(n.r - .5, n.g - .5).length() > .018:
					moved += 1
		assert(moved > 25, "feather relief is not bound as linear tangent normals")
	print("DREAM1_QA ANGEL finish: live alpha+colour, registered relief/masks; dedicated material active")


func _check_angelessa_seat_fit(angel: SpriteRig3D, chair: Node3D) -> void:
	var cam := get_viewport().get_camera_3d()
	var rig_def := angel.rig_def
	var ppu := angel.world_height / float(rig_def.canvas_size.y)
	var furniture := chair.get_node("RedUpholsteredArmchair")
	# Landmarks with opaque ink in the approved atlas: hip, skirt, crossed
	# knee and both boots must not be occluded by the real chair geometry.
	var expected_clear := [Vector2(375, 596), Vector2(417, 562), Vector2(274, 524),
		Vector2(198, 674), Vector2(112, 791), Vector2(341, 988)]
	for px: Vector2 in expected_clear:
		var at := angel.to_global(Vector3((px.x - rig_def.feet_pivot.x) * ppu * angel.width_scale,
			(rig_def.feet_pivot.y - px.y) * ppu, 0.0))
		assert(cam.is_position_in_frustum(at), "seated landmark cropped: %s" % px)
		for m in furniture.find_children("*", "MeshInstance3D", true, false):
			var mesh := m as MeshInstance3D
			var from := mesh.to_local(cam.global_position)
			var to := mesh.to_local(at)
			for surface in mesh.mesh.get_surface_count():
				var arrays := mesh.mesh.surface_get_arrays(surface)
				var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
				var indices: Variant = arrays[Mesh.ARRAY_INDEX]
				var count: int = indices.size() if indices != null else vertices.size()
				for t in range(0, count, 3):
					var i: int = indices[t] if indices != null else t
					var j: int = indices[t + 1] if indices != null else t + 1
					var k: int = indices[t + 2] if indices != null else t + 2
					assert(Geometry3D.segment_intersects_triangle(from, to, vertices[i], vertices[j], vertices[k]) == null,
						"armchair intersects visible seated silhouette: %s" % px)
	print("DREAM1_QA ANGEL seat: six opaque pose landmarks visible, no chair geometry in front")


func _check_angelessa_speech(angel: AngelActor) -> void:
	var rig := angel.get_rig()
	var view := angel.get_node("RigViewport")
	assert(rig.get_layer_keys().size() == 11 and rig.rig_def.layers.filter(func(layer: SpriteRigLayer)->bool: return not layer.texture_path.is_empty()).size() == 8 and rig._bones.has("head") and rig._bones.has("foot"))
	var start := Time.get_ticks_msec()
	var b: ConfessionBalloon
	while not is_instance_valid(b) and Time.get_ticks_msec() - start < 3000:
		await get_tree().process_frame
		b = _balloon("dream_1_angelessa.dialogue")
	assert(is_instance_valid(b))
	while not b.is_waiting_for_input and Time.get_ticks_msec() - start < 3000:
		await get_tree().process_frame
	var first := b.dialogue_line
	assert(first != null and b.is_waiting_for_input and angel.is_opening_pose)
	assert(rig.get("speech_open") == 0.0)
	var head := rig._bones["head"] as Node2D
	var material := (head.get_node("Sprite") as Sprite2D).material as ShaderMaterial
	assert(material.shader.resource_path.ends_with("seated_lips.gdshader"))
	assert(material.get_shader_parameter("uv_rect") == angel.rig_def.get_layer("head").canvas_uv_rect(Vector2(592,1032)))
	if _capture_pose:
		_record_pose_shift.call_deferred()
		await get_tree().create_timer(.28).timeout
	await _tap(KEY_E)
	var moved_lips := false
	var first_glyph_deadline := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < first_glyph_deadline:
		await get_tree().process_frame
		if b.dialogue_line != first and b.dialogue_label.is_typing and float(material.get_shader_parameter("openness")) > .04:
			moved_lips = true
			break
	assert(moved_lips, "actual Angelessa glyphs did not animate the opening mouth")
	var second := b.dialogue_line
	assert(second.id != first.id and angel.is_opening_pose)
	if _question == 15:
		# The visible spoken line consumes the click. It cannot advance or choose.
		_mouse(true)
		Input.flush_buffered_events()
		await _ticks(2)
		_mouse(false)
		Input.flush_buffered_events()
		await _ticks(2)
		assert(b.dialogue_line == second and rig.get("speech_open") == 0.0)
	# Budget each observed phase separately. A slow lossless proof capture
	# (or lower framerate) must not spend the answer's time budget before its
	# actual first glyph. Preserve the same checks on the response and rig.
	var response_deadline := Time.get_ticks_msec() + 9000
	while b.dialogue_line == second and (b.dialogue_label.is_typing or not b.responses_menu.is_visible_in_tree()) and Time.get_ticks_msec() < response_deadline:
		await get_tree().process_frame
	assert(b.dialogue_line == second and b.responses_menu.is_visible_in_tree())
	var swap_deadline := Time.get_ticks_msec() + 2300
	while angel.is_opening_pose and Time.get_ticks_msec() < swap_deadline:
		await get_tree().process_frame
	assert(not angel.is_opening_pose and _pose_shift_count == 1)
	assert(angel.get_node("RigViewport").get_node_or_null("OpeningRig") == null and rig.visible)
	var camera := get_viewport().get_camera_3d()
	var anchor := camera.global_transform
	assert(rig == angel.get_rig() and view == angel.get_node("RigViewport"))
	assert(rig.get_layer_keys().size() == 12 and rig.rig_def.layers.filter(func(layer: SpriteRigLayer)->bool: return not layer.texture_path.is_empty()).size() == 9 and rig._bones["head"] == head)
	assert(material.get_shader_parameter("lip_center") == Vector2(314,217))
	var planted := (rig._bones["legs"] as Node2D).transform
	var settle_deadline := Time.get_ticks_msec() + 3300
	while float(rig.get("cheek_action_progress")) < .39 and Time.get_ticks_msec() < settle_deadline:
		await get_tree().process_frame
	assert(float(rig.get("cheek_action_progress")) >= .39 and float(rig.get("cheek_action_progress")) < 1.0)
	await _shot("11b-posture-mid")
	while float(rig.get("cheek_action_progress")) < 1.0 and Time.get_ticks_msec() < settle_deadline:
		await get_tree().process_frame
	assert(_pose_shift_count == 1 and camera.global_transform == anchor)
	assert(float(rig.get("cheek_action_progress")) == 1.0 and rig.get("speech_open") == 0.0)
	assert((rig._bones["legs"] as Node2D).transform == planted)
	_check_angelessa_finish(angel)
	await _shot("11c-posture-cheek")
	var record_deadline := Time.get_ticks_msec() + 3500
	while _capture_pose and not _pose_recorded and Time.get_ticks_msec() < record_deadline:
		await get_tree().process_frame
	print("DREAM1_QA ANGEL two poses: first two unique NPC lines, ", "click skip" if _question == 15 else "natural read",
		"; one shift, real lips and stable camera")


func _record_pose_shift() -> void:
	var base := Time.get_ticks_msec()
	var next := 0
	while next < 58:
		await RenderingServer.frame_post_draw
		if Time.get_ticks_msec() - base < int(float(next) * (1000.0 / 24.0)):
			continue
		var img := get_viewport().get_texture().get_image()
		img.resize(870, 720, Image.INTERPOLATE_LANCZOS)
		img.save_png(_out.path_join("pose-shift-%03d.png" % next))
		next += 1
	_pose_recorded = true


func _check_chair_grounding(wood_chair: Node3D) -> void:
	var min_y := INF
	var max_y := -INF
	var z_of_back := 0.0
	var n_back := 0
	for child in wood_chair.find_children("*", "MeshInstance3D", true, false):
		var model := child as MeshInstance3D
		for index in model.mesh.get_surface_count():
			var vertices: PackedVector3Array = model.mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]
			for point in vertices:
				var local := wood_chair.to_local(model.to_global(point))
				min_y = minf(local.y, min_y)
				max_y = maxf(local.y, max_y)
				if local.y > .77:
					z_of_back += local.z
					n_back += 1
	assert(absf(min_y) < .005 and absf(max_y - .91) < .006)
	assert(n_back > 0 and z_of_back / n_back > .15, "wooden backrest must be behind the seated player")
	print("DREAM1_QA chair fitted height ", max_y - min_y, "m; backrest faces +Z")


func _check_finale_flash(beat: StringName) -> void:
	assert(not beat in _flash_beats)
	_flash_beats.append(beat)
	var cam := get_viewport().get_camera_3d()
	match beat:
		&"forest":
			assert(_stage() == "MEMORY" and cam.name == "CutsceneCam")
			assert(not _d.get_node("AngelSprite").visible)
		&"transfer":
			assert(_stage() == "ANGEL" and cam.name == "CutsceneCam")
		&"seat":
			var room: Node3D = _d.get_node("FinaleVoid")
			assert(_stage() == "SEATED" and cam.name == "StoryCamera")
			assert(cam.global_position.distance_to(room.to_global(Vector3(0.0,1.12,.04))) < .003)
			assert(not room.get_node("ArmchairReveal").visible)
		_:
			assert(false, "unexpected finale flash")
	print("DREAM1_QA FLASH ", beat)


func _await_main_scene() -> bool:
	var end := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < end:
		# Fixed-FPS QA can otherwise exhaust several minutes of simulated
		# time while the worker is still reading the first scene from disk.
		if DisplayServer.get_name()=="headless" and _stage()=="END":
			OS.delay_msec(3)
		await get_tree().process_frame
		var scene := get_tree().current_scene
		if is_instance_valid(scene) and scene.scene_file_path == MAIN:
			return true
	return false


func _memory_confirm(headless: bool) -> void:
	if headless or _memory_keys:
		await _tap(KEY_ENTER)
	else:
		_mouse(true)
		Input.flush_buffered_events()
		await _ticks(2)
		_mouse(false)
		Input.flush_buffered_events()
		await _ticks(2)
		await get_tree().process_frame


func _mouse(pressed: bool) -> void:
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = pressed
	Input.parse_input_event(mouse)


func _balloon(filename: String) -> ConfessionBalloon:
	var scene := get_tree().current_scene
	if not is_instance_valid(scene):
		return null
	for node in scene.find_children("*","CanvasLayer",true,false):
		if node is ConfessionBalloon and node.dialogue_resource != null and node.dialogue_resource.resource_path.ends_with(filename):
			return node
	return null

func _route(points: Array[Vector3], expected: String, possible: String = "") -> bool:
	for point: Vector3 in points:
		var time := Time.get_ticks_msec()
		var floor := _p.global_position.y
		var previous_floor := floor
		if expected=="DIG":
			print("DREAM1_QA DIG footing start ",_p.global_position," on_floor=",_p.is_on_floor()," ground=",_p.get_last_slide_collision().get_collider().get_path() if _p.get_slide_collision_count()>0 else "no previous slide")
		var ok := false
		while Time.get_ticks_msec() - time < 14000:
			if _stage() != expected:
				Input.action_release("move_forward")
				return not possible.is_empty() and _stage() == possible
			var diff := point - _p.global_position
			diff.y = 0
			if diff.length() < .18:
				ok = true
				break
			_aim(_head.global_position + diff)
			Input.action_press("move_forward")
			await get_tree().physics_frame
			if _p.global_position.y < (previous_floor if expected == "WALK" else floor) - .30:
				Input.action_release("move_forward")
				push_error("floor seam dropped player: "+str(_p.global_position))
				return false
			previous_floor = _p.global_position.y
		Input.action_release("move_forward")
		await _ticks(2)
		if not ok:
			push_error("route stalled toward "+str(point)+" at "+str(_p.global_position)+" : "+_stage())
			return false
	return true

func _target(which: Node, x: float, y: float, z: float) -> bool:
	_aim(Vector3(x,y,z))
	await _ticks(2)
	_ray.force_raycast_update()
	var hit := _ray.get_collider()
	if hit != which:
		push_error("ray expected "+str(which)+" hit "+str(hit)+" from "+str(_head.global_position)+" aiming "+str(Vector3(x,y,z)))
	return hit == which

func _aim(target: Vector3) -> void:
	if _head.global_position.distance_squared_to(target) < .00001:
		return
	var d := (target-_head.global_position).normalized()
	_p.global_rotation.y = atan2(-d.x,-d.z)
	_head.rotation.x = asin(d.y)

func _ticks(count: int) -> void:
	for i in count:
		await get_tree().physics_frame

func _key(key: Key, pressed: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.physical_keycode = key
	e.pressed = pressed
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _tap(key: Key) -> void:
	_key(key,true)
	await _ticks(2)
	_key(key,false)
	await _ticks(2)
	await get_tree().process_frame

func _shot(tag: String) -> void:
	if "angel-shots" in OS.get_cmdline_user_args() and not tag in ["11-seated", "11b-posture-mid", "11c-posture-cheek", "12-drop-start"]:
		return
	if not _shots or not (tag.begins_with("0") and "day1-morning" in OS.get_cmdline_user_args() or tag in ["08-snow", "08-impact", "08b-under-tree", "09-memory", "09b-forest-angel", "10-void-arrival", "11-seated", "11b-posture-mid", "11c-posture-cheek", "12-drop-start", "13-drop-follow-angel", "14-drop-angel-above", "15-day1-pillow-rise"]):
		return
	var name_ := "dream1-branch%d-%s.png" % [_branch,tag]
	var result := await _mcp._send("runtime.screenshot",{
		"image_response_mode":"disk",
		"save_path":"user://screenshots/"+name_,
	})
	var path := str(result.get("path",""))
	if path.is_empty():
		_failures += 1
		print("DREAM1_QA SCREENSHOT FAILED ",tag," ",result)
		return
	var data := FileAccess.get_file_as_bytes(path)
	var output := FileAccess.open(_out.path_join(name_),FileAccess.WRITE)
	output.store_buffer(data)
	output.close()
	print("DREAM1_QA MCP screenshot ",name_," ",data.size()," bytes")
