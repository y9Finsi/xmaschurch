extends Node3D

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
const FALL_MEMORY := preload("res://assets/audio/story_a/tree_falling.wav")
const BREATH_MEMORY := preload("res://assets/audio/story_a/intro_breath.ogg")
const LAUGH_FOLEY := preload("res://assets/audio/sfx/it_laughs_at_you.wav")
const FOREST_RUSTLE := preload("res://assets/audio/foley_b/branch_lift.ogg")
const FOREST_WINGS := preload("res://assets/audio/foley_b/wind_gust.ogg")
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

@export var art_path: NodePath = ^"../../YardArt"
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
var _cook_state := 0 # 0 none, 1 poised, 2 speaking, 3 waiting, 4 taking
var _cook: Node3D
var _cook_threshold: Node3D
var _cook_reveal: Node3D
var _cook_wait: Node3D
var _talk: ConfessionBalloon
var _axe_memory_running := false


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
			_cook_state = 0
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
			_cook_state = 0
			if flag("encounter_seen") and not GameState.current_tasks.get("deliver_water", false):
				_cook_state = 3
				_water_call(&"restore_waiting")
			if flag("bucket_full"):
				_well_progress = 1.0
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


func _has_hands() -> bool:
	return is_instance_valid(_player) and not is_instance_valid(_player.held_item)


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
			return "[E] Передать воду" if cargo == &"Bucket" and _cook_state == 3 else ""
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
		swing.tween_property(_tool, "rotation:x", .67, .14)
		await swing.finished
	if not _valid_token(token):
		return
	if is_instance_valid(_tool):
		var reset := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		reset.tween_property(_tool, "rotation:x", 0.0, .22)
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
		GameState.complete_task("chop_wood")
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
	_player.hold_item(carrier)
	_cargo = carrier
	var art_item := _yard_call(&"make_held_item", [source]) as Node3D
	if art_item:
		carrier.add_child(art_item)
	_refresh()


func restore_cargo(id: StringName, carrier: Node3D) -> void:
	if _cargo != carrier:
		return
	_cargo = null
	if id == &"Bucket" and _cook_state == 1:
		_cook_state = 0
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
		_tool.queue_free()
	_tool = null
	_tool_id = id
	if id.is_empty() or not _has_hands():
		return
	_tool = _yard_call(&"make_held_item", [id]) as Node3D
	if _tool:
		_player.hand_slot.add_child(_tool)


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
	_present_tool = maxf(0.0, _present_tool - delta)
	if _cook_state == 1 and _cargo_key() == &"Bucket" and _player.can_move and _see_cook():
		_water_scare()
	if not _locked:
		_update_objective_and_tools()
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
	var snow_near := _nearest(pos, [&"Snow1", &"Snow2", &"Snow3", &"DriftOuter", &"DriftInner"], true)
	var branch_near := _nearest(pos, [&"Branch1", &"Branch2", &"Branch3", &"Branch4"], true)
	var wood_near := _distance(pos, &"ChopBlock")
	var well_near := _distance(pos, &"Well")
	var next := "[TAB] Открыть журнал"
	var auto_tool: StringName = &""
	if not _task_done("clean_yard"):
		if snow_near < 5.5 and (snow_near < branch_near or _count("small") + _count("large") == 4):
			next = "Убрать территорию храма" if flag("shovel") else "Найти лопату"
			if snow_near < 2.85 and flag("shovel"):
				auto_tool = &"Shovel"
		elif branch_near < 5.5:
			next = "Собрать ветки в одну кучу" if _count("large") < 2 else "Убрать оставшиеся ветки"
		if _distance(pos, &"Shovel") < 4.1 and not flag("shovel"):
			next = "Найти лопату"
	if not _task_done("chop_wood") and wood_near < 4.8 and (wood_near < snow_near or _task_done("clean_yard")):
		next = "Нарубить дрова для бани"
		if wood_near < 2.9 and flag("axe"):
			auto_tool = &"Axe"
	if not _task_done("deliver_water") and well_near < 4.5:
		next = "Набрать воды из колодца"
	_goal(next)
	if _present_tool <= 0.0 and not _split_pending():
		_equip_tool(auto_tool)


func _do_proximity_thoughts() -> void:
	if not is_instance_valid(_player) or _player.has_active_hint() or _player.is_world_hud_masked() or GameState.day1_routine.get("reading_feedback", false):
		return
	var pos: Vector3 = _player.global_position
	if not flag("shovel") and not _task_done("clean_yard") and _nearest(pos, [&"Snow1",&"Snow2",&"Snow3",&"DriftOuter",&"DriftInner"], true) < 3.15:
		if _thought_once("snow_thought", "Вот это намело, стоит поискать лопату", 2.3):
			return
	if _count("large") < 2 and not _task_done("clean_yard") and _nearest(pos, [&"Branch1",&"Branch2",&"Branch3",&"Branch4"], true) < 3.0:
		if _thought_once("branch_thought", "Большие ветки стоит собрать в одну кучу рядом с инвентарём", 2.65):
			return
	if not flag("bucket_full") and not _task_done("deliver_water") and _distance(pos, &"Well") < 3.25:
		if _thought_once("well_thought", "Надо набрать воды для кухни", 2.15):
			return
	if not flag("axe") and not _task_done("chop_wood") and _distance(pos, &"ChopBlock") < 4.0:
		_thought_once("wood_thought", "Сколько ещё пахать... Нужно взять топор", 2.33)


func _thought_once(key: String, words: String, duration: float, _immediate := false) -> bool:
	if flag(key) or not is_instance_valid(_player) or _player.has_active_hint() or _player.is_world_hud_masked() or GameState.day1_routine.get("reading_feedback", false):
		return false
	_state[key] = true
	_player.show_temp_hint(words, duration)
	return true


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
	for id: StringName in ids:
		if only_present:
			if id in _list("snow") or id in _list("small") or id in _list("large"):
				continue
			if (id == &"DriftOuter" and _drift() > 0) or (id == &"DriftInner" and _drift() > 1):
				continue
		best = minf(best, _distance(point, id))
	return best


func _fixture_position(id: StringName) -> Vector3:
	var fixture := _registry.get(id) as Node3D
	return fixture.global_position if fixture else global_position


func _start_well() -> void:
	if not is_instance_valid(_well_eye) or not is_instance_valid(_well_bottom) or not is_instance_valid(_well_rim) or not _has_hands():
		return
	_well_mode = 1
	_lock_control(false)
	_equip_tool(&"")
	_player.set_scripted_interaction(_registry[&"Well"])
	_well_laugh_played = false
	_set_well_progress(0)
	_update_well_view()
	_water_call(&"return_through_side_door")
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
	if _cook_state != 0 or not is_instance_valid(_cook) or flag("encounter_seen") or _cargo_key() != &"Bucket":
		return
	# The acquisition point is out of sight & far from this doorway. For a
	# future alternate path, never move the leaf through a nearby player.
	if is_instance_valid(_kitchen_door) and _kitchen_door.is_open and _player.global_position.distance_to(_kitchen_door.global_position) > 4.2:
		_kitchen_door.set_open_immediate(false)
	_cook_state = 1
	_water_call(&"prepare_encounter")


func _see_cook() -> bool:
	if not is_instance_valid(_cook) or not is_instance_valid(_cook_threshold) or not _cook.is_visible_in_tree():
		return false
	if _player.global_position.distance_to(_cook_threshold.global_position) > 2.7:
		return false
	if is_instance_valid(_kitchen_door) and not _kitchen_door.is_open and _player.global_position.x < _kitchen_door.global_position.x:
		return false
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return false
	var face := _marker(_cook, ^"Face")
	var center := face.global_position if face else _cook.global_position + Vector3.UP * 1.60
	if camera.is_position_behind(center):
		return false
	var screen := camera.unproject_position(center)
	var screen_rect := get_viewport().get_visible_rect().grow(-12.0)
	if not screen_rect.has_point(screen):
		return false
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, center, 1, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty()


func _water_scare() -> void:
	if _cook_state != 1 or flag("encounter_seen"):
		return
	_state["encounter_seen"] = true
	_cook_state = 2
	_lock_control(true)
	Cues.scare(self,1.06)
	_sfx(FRIGHT_FOLEY, _cook.global_position + Vector3.UP * 1.34, -14., .91)
	water_face_visible.emit()
	var token := _token
	var balloon := Balloon.instantiate() as ConfessionBalloon
	balloon.name = "WaterDialogue"
	_talk = balloon
	add_child(balloon)
	balloon.start(Dialogue, "water", [self])
	await balloon.tree_exited
	_talk = null
	if not _valid_token(token):
		return
	if is_instance_valid(_water_art) and _water_art.has_method("step_back_cook"):
		await _water_art.step_back_cook()
	if not _valid_token(token):
		return
	_cook_state = 3
	_restore_control()
	_refresh()


func _transfer_water() -> void:
	if _cook_state != 3 or _cargo_key() != &"Bucket":
		return
	_cook_state = 4
	_lock_control(true)
	_put_down_cargo()
	# The well cannot duplicate water even if a callback yields during handoff.
	_state["bucket_delivering"] = true
	_refresh()
	_sfx(WATER_FOLEY, _fixture_position(&"Cook"), -17.0, 1.12)
	var token := _token
	if is_instance_valid(_water_art) and _water_art.has_method("finish_water"):
		await _water_art.finish_water()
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
	_cook_state = 0
	_restore_control()
	GameState.complete_task("deliver_water")
	_refresh()


func woman_seen_in_yard() -> bool:
	return bool(GameState.day1_routine.get("woman_yard_seen", false))


func shrug_cook() -> void:
	_water_call(&"shrug")


func _flashback() -> void:
	if flag("axe_taken") or _axe_memory_running:
		return
	_state["axe_taken"] = true
	_axe_memory_running = true
	_lock_control(true)
	var token := _token
	var exterior := get_tree().get_nodes_in_group("world_wind")
	var wind: AudioStreamPlayer3D = exterior.front() if not exterior.is_empty() else get_node_or_null("%Ветер") as AudioStreamPlayer3D
	var original := wind.volume_db if wind else 0.0
	if wind:
		wind.volume_db = original - 22.0
	var memory := Flash.new()
	add_child(memory)
	var origin: Vector3 = _player.head.global_position
	_sfx(FALL_MEMORY, origin + Vector3.UP * .75, -9.0, 1.04)
	await memory.play()
	if wind:
		var swell := create_tween()
		swell.tween_property(wind, "volume_db", original, .4)
	if not _valid_token(token):
		return
	_sfx(BREATH_MEMORY, origin, -12.0, 1.0)
	_axe_memory_running = false
	_restore_control()
	_player.show_temp_hint("Этот топор…", 2.25)
	_refresh()


func _forest_answer(near: bool) -> void:
	var token := _token
	await _wait(.45 if near else .57)
	if not _valid_token(token):
		return
	var away: Vector3 = _fixture_position(&"ChopBlock") + Vector3(7.5, .28, -5.9)
	if near:
		var camera := get_viewport().get_camera_3d()
		away = _player.global_position + (camera.global_basis.z if camera else Vector3.BACK) * 4.6 + Vector3.UP * .42
	else:
		_sfx(FOREST_WINGS, away + Vector3.UP * 2.7, -13.0, 1.18, 24.0)
	_sfx(FOREST_RUSTLE, away, -12.0 if near else -15.0, .94 if near else 1.13, 22.0)
	if near:
		await _wait(.63)
		if _valid_token(token):
			_player.show_temp_hint("Эй! Есть кто?", 2.65)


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
