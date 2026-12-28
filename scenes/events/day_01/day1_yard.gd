extends Node3D

const Stranger := preload("res://scenes/events/day_01/day1_stranger.gd")
const Cues := preload("res://scripts/game_cues.gd")
## The three Day 1 jobs are independent. Physics, camera and held cargo have a
## single owner. The yard and kitchen art never award progress.

signal water_face_visible

const Fixture := preload("res://scenes/events/day_01/day1_yard_fixture.gd")
const Cargo := preload("res://scenes/events/day_01/day1_cargo.gd")
const Balloon := preload("res://scenes/ui/confession_balloon.tscn")
const Dialogue := preload("res://data/dialogues/day1_breakfast_v2.dialogue")
const SNOW_FOLEY := preload("res://assets/audio/foley_b/shovel_snow.ogg")
const BRANCH_FOLEY := preload("res://assets/audio/foley_b/branch_lift.ogg")
const WATER_FOLEY := preload("res://assets/audio/foley_b/wash_loop.ogg")
const FRIGHT_FOLEY := preload("res://assets/audio/foley_b/pendant_impact.ogg")
const AXE_FOLEY := [
	preload("res://assets/audio/story_a/tree_axe_1.wav"),
	preload("res://assets/audio/story_a/tree_axe_2.wav"),
]
const BREATH_MEMORY := preload("res://assets/audio/story_a/intro_breath.ogg")
const LAUGH_FOLEY := preload("res://assets/audio/sfx/it_laughs_at_you.wav")
const FOREST_RUSTLE := preload("res://assets/audio/foley_b/branch_lift.ogg")
# Fixed in the east windbreak, not behind whichever way the player is facing.
const FOREST_FAR := Vector3(32.3, 2.35, -26.4)
const FOREST_NEAR := Vector3(26.2, .82, -22.35)
const FOREST_WOMAN := Vector3(26.87, -.2, -23.27)
const FOREST_COVER := Vector3(28.42, -.25, -24.53)
const FOREST_CROW_PATH := "res://assets/audio/day1_v2/forest_crow.ogg"
const Flash := preload("res://scenes/events/day_01/day1_axe_memory.gd")
const WOOD_FOLEY := preload("res://assets/audio/foley_b/stool_move.ogg")
const TARGETS := {
	&"Shovel": [^"Shovel", Vector3(0, .45, 0), Vector3(.38, .90, .40)],
	&"Snow1": [^"Snow1", Vector3(0, .22, 0), Vector3(1.35, .48, 1.0)],
	&"Snow2": [^"Snow2", Vector3(0, .22, 0), Vector3(1.30, .48, 1.08)],
	&"Snow3": [^"Snow3", Vector3(0, .22, 0), Vector3(1.38, .48, 1.18)],
	&"Branch1": [^"Branch1", Vector3(0, .11, 0), Vector3(.82, .26, .64)],
	&"Branch2": [^"Branch2", Vector3(0, .11, 0), Vector3(.82, .26, .64)],
	&"Branch3": [^"Branch3", Vector3(0, .13, 0), Vector3(1.04, .31, .72)],
	&"Branch4": [^"Branch4", Vector3(0, .13, 0), Vector3(1.04, .31, .72)],
	&"BranchPile": [^"BranchPile", Vector3(0, .24, 0), Vector3(1.18, .56, .90)],
	&"Axe": [^"Axe", Vector3(0, .23, 0), Vector3(.38, .60, .36)],
	&"Log1": [^"Logs/Log1", Vector3(0, .14, 0), Vector3(.35, .31, .53)],
	&"Log2": [^"Logs/Log2", Vector3(0, .14, 0), Vector3(.35, .31, .53)],
	&"Log3": [^"Logs/Log3", Vector3(0, .14, 0), Vector3(.35, .31, .53)],
	&"Log4": [^"Logs/Log4", Vector3(0, .14, 0), Vector3(.35, .31, .53)],
	&"ChopBlock": [^"ChopBlock", Vector3(0, .47, 0), Vector3(.51, .36, .49)],
	&"Well": [^"Well/Rim", Vector3(0, .05, 0), Vector3(.92, .36, .92)],
}
const DRIFT_GEOMETRY := {
	&"DriftOuter": [^"EastDriftOuter", Vector3(0, .225, 0), Vector3(1.65, .45, .65)],
	&"DriftInner": [^"EastDriftInner", Vector3(0, .29, 0), Vector3(1.65, .58, .65)],
}
const WELL_RAISE_TIME := 3.35

@export var art_path: NodePath = ^"../../../../Двор/SharedStoryYard"
@export var water_art_path: NodePath = ^"../../WaterArt"
@export var outer_door_path: NodePath = ^"%Здание/Structure/Doors/EastExitDoor"
@export var kitchen_door_path: NodePath = ^"%Здание/Structure/Doors/KitchenDoor"

var _registry: Dictionary = {}
var _state: Dictionary = {}
var _art: Node3D
var _water_art: Node3D
var _player
var _east_door
var _kitchen_door
var _cargo: Node3D
var _tool: Node3D
var _tool_id: StringName = &""
var _present_tool := 0.0
var _last_goal := ""
var _registered := false
var _was_day := false
var _prior_east_lock := false
var _prior_east_prompt := ""
var _door_owned := false
var _token := 0
var _locked := false
var _prior_move := true
var _prior_look := true
var _prior_hidden := false
var _well_mode := 0 # 0 free, 1 raising, 2 recovering
var _well_progress := 0.0
var _well_laugh_played := false
var _well_eye: Node3D
var _well_bottom: Node3D
var _well_rim: Node3D
var _well_camera: PhantomCamera3D
var _old_pcam: PhantomCamera3D
var _old_tween := 0.0
var _returning_camera := false
var _crank: AudioStreamPlayer3D
enum CookBeat { NONE, POISED, APPROACHING, WAITING, TAKING, COMPOSED, SPEAKING }
var _cook_state := CookBeat.NONE
var _cook: Node3D
var _cook_threshold: Node3D
var _cook_reveal: Node3D
var _cook_wait: Node3D
var _east_fence: StaticBody3D
var _forest_woman: Sprite3D
var _forest_view := 0.0
var _forest_clock := 0.0
var _talk: ConfessionBalloon
var _axe_memory_running := false
var _thought_queue: Array[Dictionary] = []
var _active_yard_thought := ""
var _wood_reply_due := false
var _cook_view := 0.0
const SNOW_FIXTURES := [&"Snow1", &"Snow2", &"Snow3", &"DriftOuter", &"DriftInner"]
const BRANCH_FIXTURES := [&"Branch1", &"Branch2", &"Branch3", &"Branch4"]
var _next_proximity_thought := 0.0
var _yard_story_time := 0.0
var _forest_quiet_at := 0.0


func _ready() -> void:
	# Art siblings and doors may still be in their own _ready calls.
	_bind.call_deferred()


func _bind() -> void:
	add_to_group("day1_yard")
	_art = get_node_or_null(art_path) as Node3D
	_water_art = get_node_or_null(water_art_path) as Node3D
	_player = get_tree().get_first_node_in_group("player")
	_east_door = get_node_or_null(outer_door_path)
	_kitchen_door = get_node_or_null(kitchen_door_path)
	_cook = _marker(_water_art, ^"Cook")
	_cook_threshold = _marker(_water_art, ^"WaterThreshold")
	_cook_reveal = _marker(_water_art, ^"CookReveal")
	_cook_wait = _marker(_water_art, ^"CookStepBack")
	_east_fence = _player.get_parent().get_node_or_null("Двор/Ограда/Colliders") as StaticBody3D if _player else null
	_forest_woman = Stranger.figure("DemonessInWindbreak")
	add_child(_forest_woman)
	_forest_woman.rotation.y = -1.26
	_well_eye = _marker(_art, ^"Well/Aim")
	_well_bottom = _marker(_art, ^"Well/Bottom")
	_well_rim = _marker(_art, ^"Well/Rim")
	for id: StringName in TARGETS:
		var spec: Array = TARGETS[id]
		_make_fixture(id, _marker(_art, spec[0]), spec[1], spec[2])
	for id: StringName in DRIFT_GEOMETRY:
		var spec: Array = DRIFT_GEOMETRY[id]
		_make_fixture(id, _marker(_art, spec[0]), spec[1], spec[2])
	_make_fixture(&"Cook", _cook_wait, Vector3(0, 1.04, 0), Vector3(.66, 1.62, .58))
	_well_camera = PhantomCamera3D.new()
	_well_camera.name = "WellCamera"
	_well_camera.tween_duration = .34
	_well_camera.tween_transition = PhantomCameraTween.TransitionType.SINE
	_well_camera.tween_ease = PhantomCameraTween.EaseType.EASE_IN_OUT
	add_child(_well_camera)
	_registered = true
	GameState.state_changed.connect(_on_state_changed)
	_on_state_changed()


func _marker(parent: Node3D, path: NodePath) -> Node3D:
	return parent.get_node_or_null(path) as Node3D if is_instance_valid(parent) else null


func _make_fixture(id: StringName, point: Node3D, offset: Vector3, size: Vector3) -> void:
	if not is_instance_valid(point):
		return
	var fixture := Fixture.new()
	fixture.name = id
	fixture.routine = self
	fixture.fixture = id
	fixture.collision_layer = 0
	fixture.collision_mask = 0
	add_child(fixture)
	fixture.global_position = point.global_position + offset
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	fixture.add_child(col)
	_registry[id] = fixture


func _active() -> bool:
	return _daytime() and bool(GameState.day1_routine.get("schedule_read", false))


func _daytime() -> bool:
	return GameState.day == 1 and GameState.phase == GameState.Phase.DAY


func _on_state_changed() -> void:
	if not _registered:
		return
	if GameState.day == 1:
		if not GameState.day1_routine.has("yard"):
			GameState.day1_routine["yard"] = {}
		_state = GameState.day1_routine["yard"]
	else:
		_state = {}
	_water_call(&"set_water_visible", [GameState.day == 1])
	if not _daytime():
		if _was_day:
			_token += 1
			_well_mode = 0
			_cook_state = CookBeat.NONE
			_cook_view = 0.0
			if _axe_memory_running and is_instance_valid(_player):
				_player.mask_world_hud(false, get_instance_id())
			_axe_memory_running = false
			_yard_story_time = 0.0
			_forest_quiet_at = 0.0
			_forest_woman.hide()
			_forest_clock = 0.0
			_forest_view = 0.0
			_thought_queue.clear()
			_active_yard_thought = ""
			_wood_reply_due = false
			if is_instance_valid(_talk):
				_talk.queue_free()
			_water_call(&"reset_encounter")
			_stop_crank()
			_restore_control()
			_equip_tool(&"")
			_goal("")
		_was_day = false
	else:
		if not _was_day:
			_was_day = true
			_state.erase("split_pending")
			_state.erase("bucket_delivering")
			_cook_state = CookBeat.NONE
			if flag("encounter_seen") and not GameState.current_tasks.get("deliver_water", false):
				_cook_state = CookBeat.WAITING
				_water_call(&"restore_waiting")
			if flag("bucket_full"):
				_well_progress = 1.0
			if _count("split") == 4 and not _task_done("chop_wood"):
				# Restore the final thought if saved after the split but before
				# the line finished; the four physical logs are already gone.
				_queue_wood_reply()
	_refresh()


func flag(key: String) -> bool:
	return bool(_state.get(key, false))


func _list(key: String) -> Array:
	return _state.get(key, [])


func _mark_unique(key: String, id: StringName) -> bool:
	var values := _list(key)
	if id in values:
		return false
	values.append(id)
	_state[key] = values
	return true


func _count(key: String) -> int:
	return _list(key).size()


func _drift() -> int:
	return int(_state.get("drift", 0))


func _block_log() -> StringName:
	return StringName(_state.get("block_log", ""))


func _snow_total() -> int:
	return _count("snow") + int(_drift() >= 2)


func _cargo_key() -> StringName:
	if is_instance_valid(_cargo):
		return _cargo.source
	return &""


func show_bucket_drop_prompt() -> bool:
	# At the jamb the generic belt/cargo prompt is misleading and
	# obscures the reveal; the separate real Cook target still shows E.
	# Only the hint changes. Holding E still uses the same drop action.
	return not is_instance_valid(_player) or not is_instance_valid(_cook_threshold) \
		or _player.global_position.distance_squared_to(_cook_threshold.global_position) > 3.6 * 3.6


func _has_hands() -> bool:
	return is_instance_valid(_player) and _player.hands_available(self)


func _task_done(task: String) -> bool:
	return bool(GameState.current_tasks.get(task, false))


func _refresh() -> void:
	if GameState.day == 1 and GameState.day1_routine.get("schedule_read", false):
		GameState.report_task_progress("clean_yard", (_count("snow") + .5 * _drift() + _count("small") + _count("large")) / 8.)
		GameState.report_task_progress("chop_wood", _count("split") / 4.)
		if flag("bucket_full"):
			GameState.report_task_progress("deliver_water", .5)
	_refresh_drifts()
	for id: StringName in _registry:
		if id in [&"DriftOuter", &"DriftInner"]:
			continue
		var node: StaticBody3D = _registry[id]
		node.set_deferred("collision_layer", 2 if not fixture_prompt(id).is_empty() else 0)
	if not is_instance_valid(_art) or GameState.day != 1:
		return
	for i in range(1, 4):
		_yard_call(&"set_snow_remaining", [i, 0 if StringName("Snow%d" % i) in _list("snow") else 1])
	_yard_call(&"set_snow_remaining", [4, maxi(0, 2 - _drift())])
	for i in range(1, 5):
		var branch := StringName("Branch%d" % i)
		var found: bool = branch in _list("small") or branch in _list("large") or _cargo_key() == branch
		_yard_call(&"set_source_visible", [branch, not found])
		var log_id := StringName("Log%d" % i)
		var taken: bool = log_id in _list("split") or _block_log() == log_id or _cargo_key() == log_id
		_yard_call(&"set_source_visible", [log_id, not taken])
	_yard_call(&"set_source_visible", [&"Shovel", not flag("shovel")])
	_yard_call(&"set_source_visible", [&"Axe", not flag("axe")])
	_yard_call(&"set_branch_pile", [_count("large")])
	_yard_call(&"set_split_count", [_count("split")])
	_yard_call(&"set_block_log", [not _block_log().is_empty()])
	_yard_call(&"set_bucket_visible", [_cargo_key() != &"Bucket" and not flag("bucket_delivering") and not _task_done("deliver_water")])
	if _well_mode == 0:
		_yard_call(&"set_well_progress", [1.0])


func _refresh_drifts() -> void:
	if not is_instance_valid(_east_door):
		return
	if _daytime() and _drift() < 2:
		if not _door_owned:
			_door_owned = true
			_prior_east_lock = _east_door.is_locked
			_prior_east_prompt = _east_door.locked_prompt
			_east_door.is_locked = true
			_east_door.locked_prompt = "Дверь завалена снегом"
	else:
		if _door_owned:
			_door_owned = false
			_east_door.is_locked = _prior_east_lock
			_east_door.locked_prompt = _prior_east_prompt
	for id in [&"DriftOuter", &"DriftInner"]:
		var node := _registry.get(id) as StaticBody3D
		if node == null:
			continue
		var present := _daytime() and _drift() < (1 if id == &"DriftOuter" else 2)
		# Layers are separate: before the notebook the drift remains a physical
		# barrier; after it, only the next stage is a raycast E target.
		var interactive: bool = present and _active() and (id == &"DriftOuter" or _drift() == 1)
		node.set_deferred("collision_layer", 3 if interactive else (1 if present else 0))


func fixture_prompt(id: StringName) -> String:
	if not _active():
		return "Дверь завалена снегом" if _daytime() and _drift() < 2 and id in [&"DriftOuter", &"DriftInner"] else ""
	var cargo := _cargo_key()
	var hands_free := _has_hands()
	match id:
		&"Shovel":
			return "[E] Взять лопату" if not flag("shovel") and hands_free and not _task_done("clean_yard") else ""
		&"Snow1", &"Snow2", &"Snow3", &"DriftOuter", &"DriftInner":
			if _task_done("clean_yard") or id in _list("snow") or (id == &"DriftOuter" and _drift() != 0) or (id == &"DriftInner" and _drift() != 1):
				return ""
			if not hands_free:
				return ""
			return "[Удерживать E] Убрать снег" if flag("shovel") else ("Дверь завалена снегом" if id in [&"DriftOuter", &"DriftInner"] else "Нужна лопата")
		&"Branch1", &"Branch2":
			return "[Удерживать E] Убрать ветку" if hands_free and id not in _list("small") and not _task_done("clean_yard") else ""
		&"Branch3", &"Branch4":
			return "[E] Взять ветку" if hands_free and id not in _list("large") and not _task_done("clean_yard") else ""
		&"BranchPile":
			return "[E] Положить в кучу" if cargo in [&"Branch3", &"Branch4"] else ""
		&"Axe":
			return "[E] Взять топор" if hands_free and not flag("axe") and not _task_done("chop_wood") else ""
		&"Log1", &"Log2", &"Log3", &"Log4":
			if not hands_free or id in _list("split") or _block_log() == id or _task_done("chop_wood"):
				return ""
			return "[E] Взять полено" if flag("axe") else "Нужен топор"
		&"ChopBlock":
			if _task_done("chop_wood"):
				return ""
			if String(cargo).begins_with("Log"):
				return "[E] Поставить полено" if _block_log().is_empty() else "На колоде уже лежит полено"
			if hands_free and flag("axe") and not _block_log().is_empty() and not _split_pending() and not _axe_memory_running:
				return "[E] Разрубить полено"
			return ""
		&"Well":
			if not hands_free or _well_mode == 2 or flag("bucket_delivering") or _task_done("deliver_water"):
				return ""
			if _well_mode == 1:
				if _well_progress < .40:
					return "[Удерживать E] Опустить ведро"
				if _well_progress < .51:
					return "[Удерживать E] Набрать воды"
				return "[Удерживать E] Поднять ведро"
			return "[E] Взять полное ведро" if flag("bucket_full") else "[Удерживать E] Набрать воды"
		&"Cook":
			return "[E] Передать воду" if cargo == &"Bucket" and _cook_state == CookBeat.WAITING else ""
	return ""


func fixture_uses_hold(id: StringName) -> bool:
	return "[Удерживать E]" in fixture_prompt(id)


func fixture_hold_time(id: StringName) -> float:
	match id:
		&"Well": return WELL_RAISE_TIME
		&"DriftOuter", &"DriftInner": return 1.68
		&"ChopBlock": return 1.12
		&"Branch1", &"Branch2": return .90
		_: return 1.32


func fixture_tap(id: StringName, player: Node) -> void:
	if player != _player or not fixture_prompt(id).begins_with("[E]"):
		return
	match id:
		&"Shovel":
			_state["shovel"] = true
			_present_tool = 1.35
			_equip_tool(&"Shovel")
			_sfx(SNOW_FOLEY, _fixture_position(id), -17.5)
		&"Axe":
			_state["axe"] = true
			_present_tool = 1.35
			_equip_tool(&"Axe")
			_sfx(WOOD_FOLEY, _fixture_position(id), -17.0)
			_flashback()
		&"Log1", &"Log2", &"Log3", &"Log4", &"Branch3", &"Branch4":
			_take_cargo(id)
			_sfx(BRANCH_FOLEY if String(id).begins_with("Branch") else WOOD_FOLEY, _fixture_position(id), -17.0)
		&"BranchPile":
			var branch := _cargo_key()
			_put_down_cargo()
			_mark_unique("large", branch)
			_sfx(BRANCH_FOLEY, _fixture_position(id), -12.5)
			_maybe_complete_yard()
		&"ChopBlock":
			var log_id := _cargo_key()
			if log_id.is_empty():
				_equip_tool(&"Axe")
				_split_log()
			else:
				_put_down_cargo()
				_state["block_log"] = log_id
				_sfx(WOOD_FOLEY, _fixture_position(id), -13.0)
		&"Well":
			_take_cargo(&"Bucket")
			_arm_cook()
		&"Cook":
			_transfer_water()
	_refresh()


func fixture_hold_begin(id: StringName) -> void:
	if not fixture_uses_hold(id):
		return
	if id == &"Well" and _well_mode == 0:
		_start_well()

	elif id in [&"Snow1", &"Snow2", &"Snow3", &"DriftOuter", &"DriftInner"]:
		_equip_tool(&"Shovel")


func fixture_hold_update(id: StringName, progress: float) -> void:
	if id == &"Well" and _well_mode == 1:
		_set_well_progress(progress)

	elif id in [&"Snow1", &"Snow2", &"Snow3", &"DriftOuter", &"DriftInner"] and _tool_id == &"Shovel" and is_instance_valid(_tool):
		_tool.rotation.x = sin(clampf(progress, 0.0, 1.0) * TAU) * .12


func fixture_hold_end(id: StringName) -> void:
	if id == &"Well" and _well_mode == 1:
		_end_well(false)
	elif is_instance_valid(_tool):
		_tool.rotation.x = 0.0


func fixture_hold_finish(id: StringName) -> void:
	if not fixture_uses_hold(id):
		return
	match id:
		&"Snow1", &"Snow2", &"Snow3":
			_mark_unique("snow", id)
			_sfx(SNOW_FOLEY, _fixture_position(id), -10.5)
			_maybe_complete_yard()
			if not _task_done("clean_yard"):
				Cues.snow(self)
		&"DriftOuter", &"DriftInner":
			_state["drift"] = _drift() + 1
			_sfx(SNOW_FOLEY, _fixture_position(id), -10.0)
			_maybe_complete_yard()
			if not _task_done("clean_yard"):
				Cues.snow(self)
		&"Branch1", &"Branch2":
			_mark_unique("small", id)
			_sfx(BRANCH_FOLEY, _fixture_position(id), -14.0)
			_maybe_complete_yard()
		&"Well":
			if _well_mode == 1:
				_end_well(true)
	if is_instance_valid(_tool) and id != &"ChopBlock":
		_tool.rotation.x = 0.0
	_refresh()


func _maybe_complete_yard() -> void:
	if _snow_total() == 4 and _count("small") == 2 and _count("large") == 2:
		GameState.complete_task("clean_yard")


func _split_log() -> void:
	var landed := _block_log()
	if landed.is_empty() or _split_pending():
		return
	_state["split_pending"] = true
	var token := _token
	if is_instance_valid(_tool):
		var swing := create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		swing.tween_method(Callable(_art,"axe_swing_step").bind(_tool,_tool.transform),0.0,1.0,.14)
		await swing.finished
	if not _valid_token(token):
		return
	if is_instance_valid(_tool):
		var reset := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		reset.tween_property(_tool, "transform", Transform3D.IDENTITY, .22)
	_mark_unique("split", landed)
	_state["block_log"] = &""
	match _count("split"):
		3: _forest_answer(false)
		4: _forest_answer(true)
	_sfx(AXE_FOLEY[(_count("split") - 1) % AXE_FOLEY.size()], _fixture_position(&"ChopBlock"), -11.0)
	_refresh()
	await _wait(.24)
	_state.erase("split_pending")
	if _valid_token(token) and _count("split") == 4:
		_equip_tool(&"")
		# Award the task only when the story thought has fully played.
		_wood_reply_due = true
	_refresh()


func _split_pending() -> bool:
	return flag("split_pending")


func _take_cargo(source: StringName) -> void:
	if not _has_hands() or is_instance_valid(_cargo):
		return
	var carrier := Cargo.new()
	carrier.routine = self
	carrier.source = source
	carrier.item_id = "day1_bucket" if source == &"Bucket" else ("day1_branch" if String(source).begins_with("Branch") else "day1_log")
	_equip_tool(&"")
	if not _player.hold_item(carrier):
		carrier.free()
		return
	_cargo = carrier
	var art_item := _yard_call(&"make_held_item", [source]) as Node3D
	if art_item:
		carrier.add_child(art_item)
	_refresh()


func restore_cargo(id: StringName, carrier: Node3D) -> void:
	if _cargo != carrier:
		return
	_cargo = null
	if id == &"Bucket" and _cook_state in [CookBeat.POISED, CookBeat.APPROACHING, CookBeat.COMPOSED]:
		# Before a single line was spoken, stop the retreat/pause if water
		# was set down. The next pickup returns to the same concealed mark.
		_cook_state = CookBeat.NONE
		_water_call(&"reset_encounter")
	_refresh()


func _put_down_cargo() -> void:
	if is_instance_valid(_cargo) and _player.held_item == _cargo:
		_player.consume_held_item()
	_cargo = null


func _equip_tool(id: StringName) -> void:
	if id == _tool_id and (id.is_empty() or is_instance_valid(_tool)):
		return
	if is_instance_valid(_tool):
		_tool.hide()
		_tool.queue_free()
	_tool = null
	_tool_id = id
	if is_instance_valid(_player):
		_player.release_scripted_hands(self)
	if id.is_empty() or not _has_hands() or not _player.claim_scripted_hands(self):
		return
	_tool = _yard_call(&"make_held_item", [id]) as Node3D
	if _tool:
		_player.hand_slot.add_child(_tool)
	else:
		_player.release_scripted_hands(self)


func _exit_tree() -> void:
	_equip_tool(&"")


func journal_progress(task_id: String) -> Array[String]:
	match task_id:
		"clean_yard":
			return ["Сугробы: %d/4" % _snow_total(), "Мелкие ветки: %d/2" % _count("small"), "Большие ветки: %d/2" % _count("large")]
		"chop_wood":
			return ["Расколотые поленья: %d/4" % _count("split")]
		"deliver_water":
			return ["Ведро набрано" if flag("bucket_full") else "Ведро ещё не набрано"]
	return []


func _physics_process(delta: float) -> void:
	if not _registered or not is_instance_valid(_player):
		return
	if _well_mode != 0:
		_update_well_view()
	if not _active():
		return
	_yard_story_time += delta
	_present_tool = maxf(0.0, _present_tool - delta)
	_update_forest_woman(delta)
	_update_cook(delta)
	if not _locked:
		_update_objective_and_tools()
		_update_story_thoughts()
		# Only incidental proximity narration can wait 100 ms. Camera, tools,
		# objective, actor motion and completion-critical hint timing do not.
		if _yard_story_time >= _next_proximity_thought and _thought_queue.is_empty() and not _wood_reply_due and _cook_state != CookBeat.POISED:
			_next_proximity_thought = _yard_story_time + .10
			_do_proximity_thoughts()


func _update_objective_and_tools() -> void:
	var cargo := _cargo_key()
	if cargo == &"Bucket":
		_goal("Отнести воду на кухню")
		_equip_tool(&"")
		return
	if cargo in [&"Branch3", &"Branch4"]:
		_goal("Собрать ветки в одну кучу")
		_equip_tool(&"")
		return
	if String(cargo).begins_with("Log"):
		_goal("Нарубить дрова для бани")
		_equip_tool(&"")
		return
	var pos: Vector3 = _player.global_position
	var clean_done := _task_done("clean_yard")
	var snow_near := INF
	var next := "[TAB] Открыть журнал"
	var auto_tool: StringName = &""
	if not clean_done:
		snow_near = _nearest(pos, SNOW_FIXTURES, true)
		var branch_near := _nearest(pos, BRANCH_FIXTURES, true)
		if snow_near < 5.5 and (snow_near < branch_near or _count("small") + _count("large") == 4):
			next = "Убрать территорию храма" if flag("shovel") else "Найти лопату"
			if snow_near < 2.85 and flag("shovel"):
				auto_tool = &"Shovel"
		elif branch_near < 5.5:
			next = "Собрать ветки в одну кучу" if _count("large") < 2 else "Убрать оставшиеся ветки"
		if not flag("shovel") and _distance(pos, &"Shovel") < 4.1:
			next = "Найти лопату"
	if not _task_done("chop_wood"):
		var wood_near := _distance(pos, &"ChopBlock")
		if wood_near < 4.8 and (clean_done or wood_near < snow_near):
			next = "Нарубить дрова для бани"
			if wood_near < 2.9 and flag("axe"):
				auto_tool = &"Axe"
	if not _task_done("deliver_water") and _distance(pos, &"Well") < 4.5:
		next = "Набрать воды из колодца"
	_goal(next)
	if _present_tool <= 0.0 and not _split_pending():
		_equip_tool(auto_tool)


func _do_proximity_thoughts() -> void:
	if not is_instance_valid(_player) or _player.has_active_hint() or _player.is_world_hud_masked() or GameState.day1_routine.get("reading_feedback", false):
		return
	var pos: Vector3 = _player.global_position
	if not flag("shovel") and not _task_done("clean_yard") and _nearest(pos, SNOW_FIXTURES, true) < 3.15:
		if _thought_once("snow_thought", "Вот это намело, стоит поискать лопату", 2.3):
			return
	if _count("large") < 2 and not _task_done("clean_yard") and _nearest(pos, BRANCH_FIXTURES, true) < 3.0:
		if _thought_once("branch_thought", "Большие ветки стоит собрать в одну кучу рядом с инвентарём", 2.65):
			return
	if not flag("bucket_full") and not _task_done("deliver_water") and _distance(pos, &"Well") < 3.25:
		if _thought_once("well_thought", "Надо набрать воды для кухни", 2.15):
			return
	if not flag("axe") and not _task_done("chop_wood") and _distance(pos, &"ChopBlock") < 4.0:
		_thought_once("wood_thought", "Сколько ещё пахать... Нужно взять топор", 2.33)


func _thought_once(key: String, words: String, duration: float) -> bool:
	if flag(key) or not is_instance_valid(_player) or _player.has_active_hint() or _player.is_world_hud_masked() or GameState.day1_routine.get("reading_feedback", false):
		return false
	_state[key] = true
	_player.show_temp_hint(words, duration)
	return true


func _queue_wood_reply() -> void:
	_wood_reply_due = true
	_thought_queue.append({"key": "wood_reply", "text": "Эй! Есть кто?", "duration": 2.65})


func _update_story_thoughts() -> void:
	if _player.has_active_hint() or _player.is_world_hud_masked() or not _player.can_move or _player.is_fading or GameState.day1_routine.get("reading_feedback", false):
		return
	if _active_yard_thought == "wood_reply":
		_active_yard_thought = ""
		_wood_reply_due = false
		_qa_mark("wood-reply-finished")
		GameState.complete_task("chop_wood")
		return
	_active_yard_thought = ""
	if _thought_queue.is_empty():
		return
	var line: Dictionary = _thought_queue.pop_front()
	_active_yard_thought = line.key
	_player.show_temp_hint(line.text, line.duration)
	_qa_mark(line.key)


func _goal(text: String) -> void:
	if text == _last_goal or not is_instance_valid(_player):
		return
	_last_goal = text
	_player.set_routine_objective(text)


func _distance(point: Vector3, id: StringName) -> float:
	var fixture := _registry.get(id) as Node3D
	if not is_instance_valid(fixture):
		return INF
	var offset := fixture.global_position - point
	return Vector2(offset.x, offset.z).length() if absf(offset.y) < 3.0 else INF


func _nearest(point: Vector3, ids: Array, only_present: bool) -> float:
	var best := INF
	var snow := _list("snow") if only_present else []
	var small := _list("small") if only_present else []
	var large := _list("large") if only_present else []
	var drift := _drift() if only_present else 0
	for id: StringName in ids:
		if only_present:
			if id in snow or id in small or id in large:
				continue
			if (id == &"DriftOuter" and drift > 0) or (id == &"DriftInner" and drift > 1):
				continue
		best = minf(best, _distance(point, id))
	return best


func _fixture_position(id: StringName) -> Vector3:
	var fixture := _registry.get(id) as Node3D
	return fixture.global_position if fixture else global_position


func _start_well() -> void:
	_qa_mark("well-controls")
	if not is_instance_valid(_well_eye) or not is_instance_valid(_well_bottom) or not is_instance_valid(_well_rim) or not _has_hands():
		return
	_well_mode = 1
	_lock_control(false)
	_equip_tool(&"")
	_player.set_scripted_interaction(_registry[&"Well"])
	_well_laugh_played = false
	_set_well_progress(0)
	_update_well_view()
	_well_camera.force_update_transform()
	_well_camera.priority = 29
	var crank_path := "res://assets/audio/day1_v2/crank.ogg"
	var crank_sfx := load(crank_path) as AudioStream if ResourceLoader.exists(crank_path) else WOOD_FOLEY
	_crank = _sfx(crank_sfx, _well_eye.global_position, -12.0)


func _set_well_progress(progress: float) -> void:
	_well_progress = clampf(progress, 0.0, 1.0)
	var physical := 1.0
	if _well_progress < .40:
		physical = 1.0 - smoothstep(0.0, .40, _well_progress)
	else:
		physical = smoothstep(.51, 1.0, _well_progress)
	_yard_call(&"set_well_progress", [physical])
	if _well_mode == 1 and _well_progress >= .58 and not _well_laugh_played:
		_well_laugh_played = true
		_sfx(LAUGH_FOLEY, _well_bottom.global_position - Vector3.UP * .35, -32.0, .91)


func _update_well_view() -> void:
	if not is_instance_valid(_well_eye) or not is_instance_valid(_well_bottom) or not is_instance_valid(_well_rim) or not is_instance_valid(_well_camera):
		return
	var depth := .57 + .43 * smoothstep(.62, 1.0, _well_progress)
	var target := _well_bottom.global_position.lerp(_well_rim.global_position, depth)
	var eye := _well_eye.global_position
	# Let the near lip and farther side frame the shaft; the lens never moves
	# through the stone body when the bucket reaches the rim.
	if (target - eye).length_squared() >= .02:
		_well_camera.global_transform = Transform3D(Basis.IDENTITY, eye).looking_at(target, Vector3.UP)


func _end_well(raised: bool) -> void:
	if _well_mode != 1:
		return
	_well_mode = 2
	var token := _token
	_stop_crank()
	if raised:
		_set_well_progress(1.0)
		_state["bucket_full"] = true
		_sfx(WATER_FOLEY, _well_rim.global_position, -19.0, 1.10)
		await _wait(.13)
	else:
		var slide := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		slide.tween_method(_set_well_progress, _well_progress, 0.0, .42)
		await slide.finished
	if not _valid_token(token):
		return
	await _leave_well_camera()
	if not _valid_token(token):
		return
	_well_mode = 0
	_restore_control()
	if raised:
		_take_cargo(&"Bucket")
		_qa_mark("well-bucket-raised")
		_arm_cook()
	else:
		_refresh()


func _leave_well_camera() -> void:
	_old_pcam = _player.get_node_or_null("Head/PlayerPhantomCamera") as PhantomCamera3D
	if is_instance_valid(_old_pcam):
		_old_tween = _old_pcam.tween_duration
		_old_pcam.tween_duration = .38
		_returning_camera = true
	_well_camera.priority = 0
	await _wait(.42)
	_reset_camera_tween()


func _reset_camera_tween() -> void:
	if _returning_camera and is_instance_valid(_old_pcam):
		_old_pcam.tween_duration = _old_tween
	_returning_camera = false


func _stop_crank() -> void:
	if is_instance_valid(_crank):
		_crank.stop()
		_crank.queue_free()
	_crank = null


func _arm_cook() -> void:
	if _cook_state != CookBeat.NONE or not is_instance_valid(_cook) or flag("encounter_seen") or _cargo_key() != &"Bucket":
		return
	# Do not move a door or the player for the scene. An already-open or
	# backward entrance uses the same physical jamb and an alternate timing.
	_cook_state = CookBeat.POISED
	_water_call(&"prepare_encounter")


func _update_cook(delta: float) -> void:
	if not is_instance_valid(_cook) or not _player.can_move or _cargo_key() != &"Bucket":
		return
	if _cook_state == CookBeat.POISED:
		var feet: Vector3 = _player.global_position
		if not is_instance_valid(_cook_threshold) or feet.distance_to(_cook_threshold.global_position) > 3.45 or absf(feet.y) > .42:
			_cook_view = 0.0
			return
		var hall_side := feet.x < 8.96
		# A cold resume, or closing the door from inside, may put the
		# player in the kitchen with the leaf shut behind them.
		if hall_side and (not is_instance_valid(_kitchen_door) or not _kitchen_door.is_open):
			_cook_view = 0.0
			return
		# On the normal entrance, watch the empty aperture for a beat. An
		# inside/sideways arrival gets her step out, not a forced jump cut.
		var at := _cook_threshold.global_position + Vector3(.93, 1.51, 0.0)
		var camera := get_viewport().get_camera_3d()
		var target := _cook_wait.global_position + Vector3.UP * 1.44 if not hall_side else at
		if hall_side and (not Stranger.gazing(camera, target, .67) or not _clear_cook_ray(target)):
			_cook_view = 0.0
			return
		if not _path_clear_for_cook(feet):
			_cook_view = 0.0
			return
		if _cook_view == 0.0:
			_qa_mark("cook-empty-doorway")
		_cook_view += delta
		if _cook_view >= (.23 if hall_side else .16):
			_stage_cook(hall_side)
	elif _cook_state == CookBeat.COMPOSED and not _player.has_active_hint() and not _player.is_world_hud_masked():
		var face := _cook.global_position + Vector3.UP * 1.45
		if _player.global_position.distance_to(_cook.global_position) < 3.0 and _clear_cook_ray(face) \
				and Stranger.gazing(get_viewport().get_camera_3d(), face, .66):
			_speak_with_cook()


func _path_clear_for_cook(feet: Vector3) -> bool:
	if not is_instance_valid(_cook_reveal) or not is_instance_valid(_cook_wait):
		return false
	var a := _cook.global_position
	var b := _cook_reveal.global_position
	var c := _cook_wait.global_position
	feet.y = a.y
	return Geometry3D.get_closest_point_to_segment(feet, a, b).distance_to(feet) > .47 and \
		Geometry3D.get_closest_point_to_segment(feet, b, c).distance_to(feet) > .47


func _clear_cook_ray(center: Vector3) -> bool:
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return false
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, center, 1, [_player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _stage_cook(peek: bool) -> void:
	_cook_state = CookBeat.APPROACHING
	var token := _token
	_qa_mark("cook-reveal")
	_water_call(&"peek_from_jamb")
	await _wait(.30)
	if not _valid_token(token) or _cook_state != CookBeat.APPROACHING:
		return
	var face := _cook.global_position + Vector3.UP * 1.51
	if peek and _player.global_position.distance_to(_cook.global_position) < 1.95 \
			and Stranger.gazing(get_viewport().get_camera_3d(), face, .71) and _clear_cook_ray(face):
		Cues.scare(self, .70)
		_sfx(FRIGHT_FOLEY, face, -17.0, .98)
		_qa_mark("cook-stinger")
		water_face_visible.emit()
	_water_call(&"recoil_and_retreat")
	_qa_mark("cook-recoil")
	await _wait(.76)
	if not _valid_token(token) or _cook_state != CookBeat.APPROACHING:
		return
	_cook_state = CookBeat.COMPOSED
	_qa_mark("cook-composed")


func _speak_with_cook() -> void:
	_cook_state = CookBeat.SPEAKING
	_lock_control(true)
	var token := _token
	var balloon := Balloon.instantiate() as ConfessionBalloon
	balloon.name = "WaterDialogue"
	_talk = balloon
	add_child(balloon)
	_qa_mark("cook-line")
	balloon.start(Dialogue, "water", [self])
	await balloon.tree_exited
	_talk = null
	if not _valid_token(token):
		return
	_state["encounter_seen"] = true
	_cook_state = CookBeat.WAITING
	_restore_control()
	_refresh()


func _transfer_water() -> void:
	if _cook_state != CookBeat.WAITING or _cargo_key() != &"Bucket":
		return
	_cook_state = CookBeat.TAKING
	_lock_control(true)
	# Preserve the exact bucket while the player's carry socket empties.
	_state["bucket_delivering"] = true
	var bucket: Node3D = _cargo.get_child(0) as Node3D if _cargo.get_child_count() > 0 else null
	var staged: bool = is_instance_valid(bucket) and is_instance_valid(_water_art) and _water_art.has_method("finish_water")
	if staged:
		bucket.reparent(_water_art, true)
	_put_down_cargo()
	_refresh()
	var token := _token
	if staged:
		_qa_mark("cook-bucket-transfer")
		_sfx(WATER_FOLEY, _fixture_position(&"Cook"), -21.0, 1.12)
		await _water_art.finish_water(bucket)
	elif is_instance_valid(_water_art):
		_water_call(&"resume_cooking")
	if not _valid_token(token):
		return
	if GameState.day1_routine.get("woman_kitchen_seen", false) or woman_seen_in_yard():
		var balloon := Balloon.instantiate() as ConfessionBalloon
		balloon.name = "WaterDialogue"
		_talk = balloon
		add_child(balloon)
		balloon.start(Dialogue, "water_woman", [self])
		await balloon.tree_exited
		_talk = null
		if not _valid_token(token):
			return
	_water_call(&"resume_cooking")
	_state.erase("bucket_delivering")
	_cook_state = CookBeat.NONE
	_restore_control()
	GameState.complete_task("deliver_water")
	_refresh()


func woman_seen_in_yard() -> bool:
	return bool(GameState.day1_routine.get("woman_yard_seen", false)) or bool(GameState.day1_routine.get("woman_forest_seen", false))


func shrug_cook() -> void:
	_water_call(&"shrug")


func _flashback() -> void:
	if flag("axe_taken") or _axe_memory_running:
		return
	_state["axe_taken"] = true
	_axe_memory_running = true
	_lock_control(true)
	# Pause an already visible thought behind this full-screen insert,
	# then let it finish before the thought about the axe is shown.
	_player.mask_world_hud(true, get_instance_id())
	var token := _token
	var exterior := get_tree().get_nodes_in_group("world_wind")
	var wind: AudioStreamPlayer3D = exterior.front() if not exterior.is_empty() else get_node_or_null("%Ветер") as AudioStreamPlayer3D
	var original := wind.volume_db if wind else 0.0
	if wind:
		wind.volume_db = original - 22.0
	var memory := Flash.new()
	add_child(memory)
	await memory.play()
	if is_instance_valid(_player):
		_player.mask_world_hud(false, get_instance_id())
	if is_instance_valid(wind):
		var swell := create_tween()
		swell.tween_property(wind, "volume_db", original, .4)
	if not _valid_token(token):
		return
	_axe_return_breath()
	_axe_memory_running = false
	_restore_control()
	_thought_queue.append({"key": "axe_memory", "text": "Этот топор…", "duration": 2.25})
	_refresh()


func _axe_return_breath() -> void:
	# A sharp intake from the first portion of the existing CC0 human
	# breath recording; not the full inhale/exhale used on waking.
	var gasp := AudioStreamPlayer.new()
	gasp.name = "AxeMemorySharpInhale"
	gasp.stream = BREATH_MEMORY
	gasp.volume_db = -10.0
	gasp.pitch_scale = 1.29
	add_child(gasp)
	gasp.play(.068)
	_qa_mark("axe-memory-inhale")
	var short := gasp.create_tween()
	short.tween_interval(.45)
	short.tween_property(gasp, "volume_db", -44.0, .13)
	short.tween_callback(gasp.queue_free)


func _forest_answer(near: bool) -> void:
	var token := _token
	if not near:
		# Leave a clean pause even if the player stages and hits the final
		# log immediately. Keep both replies in the same eastern woods.
		_forest_quiet_at = _yard_story_time + 2.44
	await _wait(maxf(.45, _forest_quiet_at - _yard_story_time + .31) if near else .57)
	if not _valid_token(token):
		return
	var source := FOREST_NEAR if near else FOREST_FAR
	if near and not GameState.day1_routine.get("woman_forest_seen", false):
		_forest_clock = .001
		_forest_view = 0.0
		_forest_woman.global_position = FOREST_WOMAN
		_forest_woman.show()
		_qa_mark("forest-woman-visible")
	var db := -7.0 if near else -10.0
	# Geometry between the player and woods softens the sound. Don't
	# teleport it onto the listener side of buildings/fence obstructions.
	var ray := PhysicsRayQueryParameters3D.create(_player.head.global_position, source, 1, [_player.get_rid()])
	var occluded := not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()
	if occluded:
		db -= 4.0
	if not near and ResourceLoader.exists(FOREST_CROW_PATH):
		var crow := load(FOREST_CROW_PATH) as AudioStream
		if crow:
			_sfx(crow, source + Vector3.UP * 2.7, db + 3.0, 1.04, 32.0)
			_qa_mark("forest-far-crows")
	_qa_mark("forest-near-reply" if near else "forest-far-rustle")
	_sfx(FOREST_RUSTLE, source, db, .94 if near else 1.13, 30.0)
	if near:
		await _wait(.63)
		if _valid_token(token):
			_queue_wood_reply()


func _update_forest_woman(delta: float) -> void:
	if not _forest_woman.visible:
		return
	_forest_clock += delta
	if _forest_clock >= 2.8:
		var step := smoothstep(2.8, 4.02, _forest_clock)
		_forest_woman.global_position = FOREST_WOMAN.lerp(FOREST_COVER, step)
		_forest_woman.rotation.y = lerpf(-1.26, -.57, step)
		if _forest_clock >= 4.02:
			_forest_woman.hide()
		return
	var camera := get_viewport().get_camera_3d()
	var at := _forest_woman.global_position + Vector3.UP * 1.26
	if _player.can_move and not _player.is_fading and _player.global_position.distance_to(at) < 19.0 \
			and Stranger.gazing(camera, at) and Stranger.visible_from(get_world_3d(), camera.global_position, at, _player.get_rid(), _east_fence):
		_forest_view += delta
		if _forest_view >= .31 and not GameState.day1_routine.get("woman_forest_seen", false):
			GameState.day1_routine["woman_forest_seen"] = true
			_qa_mark("forest-woman-seen")
	else:
		_forest_view = 0.0


func _lock_control(hide_prompt: bool) -> void:
	if _locked or not is_instance_valid(_player):
		return
	_locked = true
	_prior_move = _player.can_move
	_prior_look = _player._look_enabled
	_prior_hidden = _player._interaction_hidden
	_player.can_move = false
	_player.velocity = Vector3.ZERO
	_player.set_look_enabled(false)
	if hide_prompt:
		_player.set_interaction_hidden(true)
	_player.set_scripted_pause_allowed(true)


func _restore_control() -> void:
	if not _locked:
		return
	_locked = false
	if is_instance_valid(_well_camera) and _well_camera.priority != 0:
		_well_camera.priority = 0
	_reset_camera_tween()
	if is_instance_valid(_player):
		_player.set_scripted_interaction(null)
		_player.set_scripted_pause_allowed(false)
		_player.lock_interact_until_released()
		_player.set_interaction_hidden(_prior_hidden)
		_player.set_look_enabled(_prior_look)
		_player.can_move = _prior_move


func _valid_token(token: int) -> bool:
	return token == _token and _active() and is_instance_valid(_player)


func _yard_call(method: StringName, args := []) -> Variant:
	if is_instance_valid(_art) and _art.is_node_ready() and _art.has_method(method):
		return _art.callv(method, args)
	return null


func _water_call(method: StringName, args := []) -> void:
	if is_instance_valid(_water_art) and _water_art.is_node_ready() and _water_art.has_method(method):
		_water_art.callv(method, args)


func _sfx(stream: AudioStream, where: Vector3, volume: float, pitch := 1.0, reach := 8.0) -> AudioStreamPlayer3D:
	var sound := AudioStreamPlayer3D.new()
	sound.stream = stream
	sound.volume_db = volume
	sound.pitch_scale = pitch
	sound.max_distance = reach
	sound.unit_size = 1.7
	add_child(sound)
	sound.global_position = where
	sound.finished.connect(sound.queue_free)
	sound.play()
	return sound


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func _qa_mark(label: String) -> void:
	if OS.get_environment("XMAS_QA_CAPTURE") == "1":
		print("QA_MARK ", Engine.get_process_frames(), " ", label)
