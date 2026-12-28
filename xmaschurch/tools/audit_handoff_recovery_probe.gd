extends Node
## Isolated Dummy QA: normal/failed handoffs and their live recovery controls.
const DREAM1 := preload("res://scenes/dreams/dream_1.tscn")
const DREAM2 := preload("res://scenes/dreams/dream_2.tscn")
const ENDING := "res://scenes/ui/ending_screen.tscn"
const MISSING := "res://tools/no-such-audit-destination.tscn"
var _checks := 0
var _failures := 0
var _world_cache: PackedScene

class PhoneWake:
	extends "res://scenes/dreams/dream_1_flow.gd"
	var attempts := 0
	var fail := true

	func _request_departure() -> Error:
		attempts += 1
		if fail:
			return await SceneHandoff.go("res://tools/no-such-audit-destination.tscn", SceneHandoff.MORNING, _commit_departure, true)
		return await super._request_departure()

class PassiveRedController:
	extends "res://scenes/dreams/dream_2_cutscene.gd"

	func _ready() -> void:
		# The fixture resumes after the real conversation, at the wake request.
		pass

class FamilyEnd:
	extends "res://scenes/events/day_04/family.gd"
	var attempts := 0

	func _request_family_ending() -> Error:
		attempts += 1
		if attempts == 1:
			return await SceneHandoff.go("res://tools/no-such-audit-destination.tscn", SceneHandoff.NORMAL, func(): GameState.last_ending = "family", true)
		return await super._request_family_ending()


func _ready() -> void:
	get_tree().create_timer(110., true).timeout.connect(func():
		push_error("AUDIT_HANDOFF timed out after %d checks" % _checks)
		get_tree().quit(1))
	call_deferred("_run")


func _check(value: bool, label: String) -> void:
	_checks += 1
	_failures += int(not value)
	print("AUDIT_HANDOFF ", "PASS " if value else "FAIL ", label)


func _frames(count: int) -> void:
	for frame in count:
		await get_tree().physics_frame


func _tap(code: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		if code == KEY_E:
			# Player's scripted fixture polls the real action state in physics.
			Input.parse_input_event(event)
		else:
			# Debug and pause route key events, so dispatch directly into this
			# isolated viewport instead of depending on host keyboard buffering.
			get_viewport().push_input(event, true)
		await _frames(2)


func _run() -> void:
	# Keep the observer under root, independent from the outgoing scene.
	get_tree().current_scene = null
	# Warm real world dependencies once; the bounded retry fixture targets
	# transition control, not cold import/cache throughput.
	_world_cache = load("res://main.tscn") as PackedScene
	if _world_cache == null:
		push_error("AUDIT_HANDOFF actual next-day world could not load")
		get_tree().quit(1)
		return
	await _phone_departure()
	await _festival_chair()
	await _family_ending()
	print("AUDIT_HANDOFF RESULT checks=", _checks, " failures=", _failures)
	get_tree().quit(1 if _failures else 0)


func _phone_departure() -> void:
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.NIGHT
	var before := int(GameState.temptation)
	var dream := DREAM1.instantiate() as Node3D
	dream.set_script(PhoneWake)
	get_tree().root.add_child(dream)
	get_tree().current_scene = dream
	var rejected := SceneHandoff._change_scene_and_commit(get_tree(), PackedScene.new(), GameState.advance_phase)
	_check(rejected == ERR_CANT_CREATE and get_tree().current_scene == dream and GameState.day == 1,
		"Godot scene-instantiation refusal keeps the source and does not commit its day")
	await _frames(3)
	# Use real key routing and real debug/ordinary pause paths in a dream.
	if OS.is_debug_build():
		await _tap(KEY_F1)
		_check(DebugMenu._menu_open, "F1 opens debug menu in a debug build")
		await _tap(KEY_ESCAPE)
		_check(not DebugMenu._menu_open and not get_tree().paused, "Escape closes just the debug menu")
		await _tap(KEY_F7)
		_check(is_instance_valid(DebugMenu._dialogue_preview), "F7 debug preview remains available in a debug build")
		await _tap(KEY_F7)
		DebugTour._index = 0
		var cursor := Input.mouse_mode
		await _tap(KEY_F9)
		_check(DebugTour._ui.visible and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "F9 opens debug sound tour with pointer")
		await _tap(KEY_F9)
		_check(not DebugTour._ui.visible and DebugTour._previous_mouse == cursor, "F9 closes sound tour and records the prior pointer mode")
		if DisplayServer.get_name() == "headless":
			print("AUDIT_HANDOFF SKIP physical cursor restoration (no display)")
		else:
			_check(Input.mouse_mode == cursor, "closing sound tour restores the display pointer mode")
	await _tap(KEY_ESCAPE)
	_check(get_tree().paused, "normal Escape opens dream pause")
	await _tap(KEY_ESCAPE)
	_check(not get_tree().paused, "normal Escape closes dream pause")
	dream.stage = dream.Stage.DEPARTURE
	dream._answered = true
	dream._curtain_cover.color.a = 1.
	# Reserve a real opaque handoff that is going to reject its destination.
	# The dream must retry ERR_BUSY only, then stop after the first missing path.
	SceneHandoff.go(MISSING, SceneHandoff.NORMAL, Callable(), false, PackedScene.new())
	await dream._depart()
	await _frames(60)
	_check(dream.attempts in [2,3], "busy retries are bounded, missing load is not retried")
	_check(dream._departure_retry_ready and dream._curtain_cover.color.a < .01 and dream._player._look_enabled,
		"phone failure restores a visible view and deliberate retry")
	_check(GameState.day == 1 and GameState.temptation == before and not GameState.day1_routine.has(dream.RESULT_KEY),
		"failed load leaves phone choice, temptation and day uncommitted")
	dream.fail = false
	await _tap(KEY_E)
	for frame in 1800:
		if not SceneHandoff.busy and GameState.day == 2:
			break
		await _frames(1)
	if GameState.day != 2 and is_instance_valid(dream):
		print("AUDIT_HANDOFF PHONE DIAGNOSTIC attempts=", dream.attempts, " retry_ready=", dream._departure_retry_ready,
			" busy=", SceneHandoff.busy, " paused=", get_tree().paused)
	_check(GameState.day == 2 and GameState.phase == GameState.Phase.DAY and GameState.temptation == before + 1 and
		GameState.day1_routine.get("dream1_phone_answered", false), "E retry advances once and awards phone result once")
	_check(get_tree().current_scene != null and get_tree().current_scene.scene_file_path == "res://main.tscn",
		"phone retry entered the actual next-day world")


func _festival_chair() -> void:
	get_tree().unload_current_scene()
	await get_tree().process_frame
	GameState.day = 2
	GameState.phase = GameState.Phase.NIGHT
	# The red-room controller normally mounts this decor before the chair
	# conversation. Exercise the same fixture and actual Player without replaying it.
	var host := DREAM2.instantiate() as Node3D
	var controller := host.get_node("CutsceneController")
	controller.set_script(PassiveRedController)
	get_tree().root.add_child(host)
	get_tree().current_scene = host
	var audience = controller._mount_festive_room(host)
	if not is_instance_valid(audience):
		_check(false, "production controller mounted the festive room")
		return
	await _frames(2)
	var actor = host._player
	audience._actor = actor
	actor.global_position = audience.chair.to_global(Vector3(0., .1, 1.1))
	actor.can_move = false
	actor.set_look_enabled(false)
	actor.set_interaction_hidden(true)
	actor.crosshair.hide()
	var failure := await SceneHandoff.go(MISSING, SceneHandoff.MORNING, GameState.advance_phase)
	_check(failure != OK and GameState.day == 2, "festive load error does not advance night")
	audience.retry_wake()
	_check(audience.awaiting_hero and actor.can_move and actor._look_enabled and not actor._interaction_hidden and
		actor.crosshair.visible == TapePreferences.aim and audience.chair.get_prompt().contains("Повторить"),
		"rejected festive wake restores chair, look, movement, cursor and aim")
	audience.chair.interact(actor)
	await _frames(35)
	_check(not audience.awaiting_hero and not actor.can_move, "real chair consumes one retry and locks repeat input")
	host.request_wake()
	_check(await SceneHandoff.destination_revealed == "res://main.tscn", "festive retry request accepted")
	_check(GameState.day == 3 and GameState.red_room_answer == GameState.RedRoomAnswer.UNSET,
		"festive retry wakes once into Day 3 without inventing a choice")


func _family_ending() -> void:
	get_tree().unload_current_scene()
	await get_tree().process_frame
	GameState.day = 4
	GameState.phase = GameState.Phase.DAY
	var host := Node3D.new()
	var actor := (load("res://scenes/characters/player.tscn") as PackedScene).instantiate()
	host.add_child(actor)
	var family := FamilyEnd.new()
	family.player = actor
	host.add_child(family)
	family.gift = Node3D.new()
	family.add_child(family.gift)
	family.gift.position = Vector3(1., .3, -1.)
	family.gift.add_child(Node3D.new())
	var fall_shot := Camera3D.new()
	family.add_child(fall_shot)
	get_tree().root.add_child(host)
	get_tree().current_scene = host
	fall_shot.make_current()
	family.stage = "end"
	family._lock(true)
	actor.fade_rect.color.a = 1.
	actor.fade_rect.show()
	GameState.begin_family_ending_music()
	var score_id: int = GameState._family_ending_music.get_instance_id()
	await family._handoff_family_ending()
	var retry: Node = family._ending_retry_target
	_check(family.attempts == 1 and family.stage == "retry_end" and not actor.fade_rect.visible and
		actor._scripted_interaction == retry and not actor._interaction_hidden and fall_shot.current,
		"family failure preserves camera and restores scripted E at the open gift")
	_check(family.gift.get_child_count() == 1 and GameState.last_ending.is_empty() and
		GameState._family_ending_music.get_instance_id() == score_id, "failed credits preserve unpacked gift and original score instance")
	await _tap(KEY_E)
	for frame in 300:
		if not SceneHandoff.busy and GameState.last_ending == "family":
			break
		await _frames(1)
	var ending := get_tree().current_scene
	_check(is_instance_valid(ending) and ending.scene_file_path == ENDING and ending.title_label.text == "Дальше ты сам",
		"family E retry opens the actual credits with the committed outcome visible in _ready")
	_check(is_instance_valid(GameState._family_ending_music) and GameState._family_ending_music.get_instance_id() == score_id,
		"credits reuse the score that began at the gift")
