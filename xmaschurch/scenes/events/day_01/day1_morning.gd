extends Node3D
## Day 1 morning's state machine. DayFlow still owns arrival, time and phases.
signal schedule_unlocked

const Action := preload("res://scenes/events/day_01/day1_interaction.gd")
const Note := preload("res://scenes/ui/note_ui.gd")
const UI := preload("res://scenes/ui/tape_ui.gd")
const Balloon := preload("res://scenes/ui/confession_balloon.tscn")
const Dialogue := preload("res://data/dialogues/day1_breakfast_v2.dialogue")
const Cargo := preload("res://scenes/events/day_01/day1_cargo.gd")
const KitchenBeat := preload("res://scenes/events/day_01/day1_kitchen_beat.gd")
const DISHES := [&"plate", &"cup", &"saucer"]
const DISH_CLINK := preload("res://assets/audio/day1_v2/spoon.ogg")
const CHAIR_SOUND := preload("res://assets/audio/foley_b/stool_move.ogg")
const DREAM_0 := "res://scenes/dreams/dream_0.tscn"
const SEAT_TIME := 1.04
const STAND_TIME := .94

@export var art_path: NodePath = ^"../../MorningArt"
@export var door_path: NodePath = ^"%Здание/Structure/Doors/KitchenDoor"

const GOALS := {
	"find_kitchen": "Найти кухню",
	"sit": "Сесть за стол",
	"eat": "Съесть завтрак",
	"tea": "Выпить чай",
	"dishes": "Убрать посуду",
	"kitchen_lamp": "Осмотреться на кухне",
	"find_schedule": "Прочитать записку на столе",
}

var _player
var _art: Node3D
var _threshold: Node3D
var _seat: Node3D
var _stand: Node3D
var _food: Node3D
var _cook: Node3D
var _chair_action: StaticBody3D
var _meal_action: StaticBody3D
var _tea_action: StaticBody3D
var _sink_action: StaticBody3D
var _dish_actions: Dictionary = {}
var _dishes_positioned := false
var _cargo: Node3D
var _kitchen_beat: Node3D
var _schedule_action: StaticBody3D
var _note: CanvasLayer
var _seat_camera: PhantomCamera3D
var _player_pcam: PhantomCamera3D
var _prior_player_camera_tween := 0.0
var _temporary_camera_settings := false
var _audio: AudioStreamPlayer
var _balloon: ConfessionBalloon
var _notice: CanvasLayer
var _notice_tween: Tween
var _registered := false
var _owned := false
var _prior_move := true
var _prior_look := true
var _prior_hidden := false
var _generation := 0
var _was_active := false
var _follow_farewell := false


func _ready() -> void:
	add_to_group("day1_morning")
	_art = get_node_or_null(art_path) as Node3D
	if _art == null:
		_art = get_node_or_null("../MorningArt") as Node3D
	_threshold = _marker(^"Threshold")
	_seat = _marker(^"SeatEye")
	_stand = _marker(^"Stand")
	_food = _marker(^"Breakfast/FoodLook")
	_cook = _marker(^"Cook")
	_chair_action = _new_action(&"SeatAction", &"sit", _marker(^"Chair"), Vector3(.54, .84, .46))
	_tea_action = _new_action(&"TeaAction", &"tea", null, Vector3.ZERO)
	_meal_action = _new_action(&"MealAction", &"eat", null, Vector3.ZERO)
	_schedule_action = _new_action(&"ScheduleAction", &"schedule", _marker(^"Schedule"), Vector3(.45, .21, .35))
	_sink_action = _new_action(&"SinkAction", &"sink", _marker(^"SinkDrop"), Vector3(.67, .24, .40))
	for id: StringName in DISHES:
		_dish_actions[id] = _new_action(StringName("Dish_" + String(id)), id, null, Vector3(.107, .15, .11) if id == &"cup" else Vector3(.21, .13, .21))
	_kitchen_beat = KitchenBeat.new()
	add_child(_kitchen_beat)
	_kitchen_beat.resolved.connect(_on_kitchen_beat_resolved)
	_audio = AudioStreamPlayer.new()
	_audio.name = "MorningFoley"
	add_child(_audio)
	_note = Note.new()
	_note.name = "ScheduleSheet"
	_note.document_type = "ЗАПИСКА КУХАРКИ"
	_note.dramatic_reveal = false
	add_child(_note)
	_note.closed.connect(_closed_schedule)
	_seat_camera = PhantomCamera3D.new()
	_seat_camera.name = "BreakfastCamera"
	_seat_camera.tween_duration = SEAT_TIME
	_seat_camera.tween_transition = PhantomCameraTween.TransitionType.SINE
	_seat_camera.tween_ease = PhantomCameraTween.EaseType.EASE_IN_OUT
	add_child(_seat_camera)
	GameState.state_changed.connect(_on_state_changed)
	_registered = true
	# The editor-gated art is a sibling and may become ready after this node.
	_on_state_changed.call_deferred()


func _marker(path: NodePath) -> Node3D:
	return _art.get_node_or_null(path) as Node3D if is_instance_valid(_art) else null


func _new_action(node_name: StringName, action: StringName, marker: Node3D, size: Vector3) -> StaticBody3D:
	var fixture := Action.new()
	fixture.name = node_name
	fixture.routine = self
	fixture.action = action
	fixture.collision_layer = 0
	fixture.collision_mask = 0
	add_child(fixture)
	if marker:
		fixture.global_position = marker.global_position
	if size != Vector3.ZERO:
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = size
		col.shape = box
		fixture.add_child(col)
	return fixture


func morning_step() -> String:
	return str(GameState.day1_routine.get("morning_step", ""))


func schedule_read() -> bool:
	return bool(GameState.day1_routine.get("schedule_read", false))


func current_objective() -> String:
	if not _active():
		return ""
	return str(GOALS.get(morning_step(), ""))


func _active() -> bool:
	return GameState.day == 1 and GameState.phase == GameState.Phase.DAY


func _stored_dishes() -> Array:
	return GameState.day1_routine.get("dishes_at_sink", [])


func _on_state_changed() -> void:
	if not _registered or (is_instance_valid(_art) and not _art.is_node_ready()):
		return
	if not _dishes_positioned:
		for id: StringName in DISHES:
			var dish := _art_call(&"dish", [id]) as Node3D
			if dish:
				(_dish_actions[id] as Node3D).global_position = dish.global_position + Vector3.UP * .065
		_dishes_positioned = true
	_art_call(&"set_morning_visible", [GameState.day == 1])
	if not _active():
		if GameState.day == 1:
			_art_call(&"apply_morning_finished")
		if _was_active:
			_generation += 1
			if is_instance_valid(_balloon):
				_balloon.queue_free()
			if _note.is_open:
				_note.close()
			_restore_controls()
			if is_instance_valid(_player):
				_player.set_routine_objective("")
		_was_active = false
		_refresh_actions()
		return
	_player = get_tree().get_first_node_in_group("player")
	if not _was_active:
		_was_active = true
		var stored := morning_step()
		if schedule_read():
			_set_step("ready")
			_art_call(&"apply_morning_finished")
		elif stored in ["dishes", "kitchen_lamp", "find_schedule"]:
			var all_placed := _stored_dishes().size() == DISHES.size()
			if all_placed:
				_set_step("find_schedule" if GameState.day1_routine.get("kitchen_lamp_fallen", false) else "kitchen_lamp")
				if morning_step() == "kitchen_lamp":
					_arm_kitchen_beat.call_deferred()
			else:
				_set_step("dishes")
			_art_call(&"apply_morning_finished")
			for id: StringName in _stored_dishes():
				_art_call(&"stack_dish", [id])
		elif stored in ["sit", "sitting", "at_table", "tea", "farewell", "eat", "eating"]:
			_set_step("sit")
			_art_call(&"prepare_kitchen")
			_art_call(&"turn_cook")
		else:
			_art_call(&"prepare_kitchen")
			_set_step("awaiting_dawn" if SceneHandoff.coming_from(DREAM_0) else "find_kitchen")
		if schedule_read():
			for id: StringName in _stored_dishes():
				_art_call(&"stack_dish", [id])
	_refresh_actions()


func _refresh_actions() -> void:
	if not is_instance_valid(_chair_action):
		return
	var step := morning_step()
	var active := _active()
	_chair_action.set_deferred("collision_layer", 2 if active and step == "sit" else 0)
	_schedule_action.set_deferred("collision_layer", 2 if active and step in ["find_schedule", "ready"] else 0)
	_art_call(&"set_schedule_available", [active and step in ["find_schedule", "ready"], active and step in ["farewell", "eat", "eating", "dishes", "kitchen_lamp", "find_schedule", "ready"]])
	for id: StringName in _dish_actions:
		var target := _dish_actions[id] as StaticBody3D
		target.set_deferred("collision_layer", 2 if not action_prompt(id).is_empty() else 0)
	_sink_action.set_deferred("collision_layer", 2 if not action_prompt(&"sink").is_empty() else 0)
	if active and is_instance_valid(_player) and step != "ready":
		_player.set_routine_objective(current_objective())


func _set_step(next: String) -> void:
	GameState.day1_routine["morning_step"] = next
	_refresh_actions()


func begin_after_dawn() -> void:
	if not _active() or morning_step() != "awaiting_dawn":
		return
	_set_step("intro")
	var generation := _generation
	await _thought("Так вот что это за место…", 1.75)
	if not _live(generation):
		return
	await _thought("Четыре дня…", 1.65)
	if not _live(generation):
		return
	var rumble := _play("hunger.ogg", -15.0)
	await _wait(clampf(rumble, .6, 1.75))
	if not _live(generation):
		return
	await _thought("Надо бы чем-нибудь перекусить.", 1.75)
	if _live(generation):
		_set_step("find_kitchen")


func _physics_process(_delta: float) -> void:
	if not _active() or morning_step() != "find_kitchen" or not is_instance_valid(_player):
		return
	if not is_instance_valid(_threshold) or not is_instance_valid(_cook):
		return
	if not _player.can_move or _player.is_fading or _player.is_world_hud_masked():
		return
	# Inner side of the door; also accept the player who walked in while the
	# two post-title thoughts were still finishing. This is not an E trigger.
	var p: Vector3 = _player.global_position
	var mark := _threshold.global_position
	if p.x >= mark.x and p.x < 14.75 and absf(p.z - mark.z) <= 2.65 and absf(p.y - mark.y) < 0.82:
		_start_kitchen()


func _start_kitchen() -> void:
	_set_step("conversation")
	_lock_controls()
	var generation := _generation
	var aim := _cook.global_position + Vector3.UP * 1.60
	await _face_while_standing(aim)
	await _wait(.58)
	if not _live(generation):
		return
	await _speak("breakfast")
	if not _live(generation):
		return
	_restore_controls()
	_set_step("sit")


func turn_cook() -> void:
	_art_call(&"turn_cook")


func remember_sleep(choice: String) -> void:
	GameState.day1_routine["sleep_answer"] = choice


func start_washing() -> void:
	if is_instance_valid(_art):
		await _art.start_washing()
		await _reframe_cook()


func pause_at_pavel() -> void:
	if is_instance_valid(_art):
		await _art.pause_at_pavel()


func action_prompt(action: StringName) -> String:
	if not _active():
		return ""
	match action:
		&"sit":
			return "[E] Сесть за стол" if morning_step() == "sit" else ""
		&"tea":
			return "[E] Выпить чай" if morning_step() == "tea" else ""
		&"plate", &"cup", &"saucer":
			if morning_step() != "dishes" or not is_instance_valid(_player) or not _player.hands_available() or action in _stored_dishes():
				return ""
			return {&"plate": "[E] Взять тарелку", &"cup": "[E] Взять кружку", &"saucer": "[E] Взять блюдце"}[action]
		&"sink":
			return "[E] Положить в раковину" if morning_step() == "dishes" and is_instance_valid(_cargo) else ""
		&"eat":
			return "[Удерживать E] Съесть завтрак" if morning_step() == "eat" else ""
		&"schedule":
			return "[E] Прочитать записку" if morning_step() in ["find_schedule", "ready"] else ""
	return ""


func take_action(action: StringName, player: Node) -> void:
	if player != _player or action_prompt(action).is_empty():
		return
	match action:
		&"sit":
			_sit()
		&"tea":
			_drink_tea()
		&"plate", &"cup", &"saucer":
			_take_dish(action)
		&"sink":
			_put_dish()
		&"schedule":
			_open_schedule()


func _sit() -> void:
	if not is_instance_valid(_seat) or not is_instance_valid(_food) or not is_instance_valid(_stand):
		return
	_set_step("sitting")
	_lock_controls()
	var generation := _generation
	_seat_camera.global_transform = _seat.global_transform.looking_at(_food.global_position, Vector3.UP)
	_seat_camera.force_update_transform()
	_seat_camera.priority = 28
	_audio.stream = CHAIR_SOUND
	_audio.pitch_scale = .98
	_audio.volume_db = -14.0
	_audio.play()
	await _wait(SEAT_TIME + 0.06)
	if not _live(generation):
		return
	_set_step("at_table")
	if is_instance_valid(_art):
		await _art.join_breakfast(_seat_camera.global_position)
	if not _live(generation):
		return
	await _reframe_cook()
	if not _live(generation):
		return
	await _speak("at_table")
	if not _live(generation):
		return
	_set_step("tea")
	_offer_seated(_tea_action)


func _offer_seated(action: StaticBody3D) -> void:
	_player.lock_interact_until_released()
	_player.set_interaction_hidden(false)
	_player.set_scripted_interaction(action)


func _drink_tea() -> void:
	if not _owned or morning_step() != "tea":
		return
	_set_step("farewell")
	_player.set_scripted_interaction(null)
	_player.set_interaction_hidden(true)
	var generation := _generation
	var drink := _seat_camera.global_transform.looking_at(_food.global_position, Vector3.UP)
	var look := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	look.tween_property(_seat_camera, "global_transform", drink, .38)
	await look.finished
	if not _live(generation):
		return
	if is_instance_valid(_art):
		await _art.sip_tea(_seat_camera.global_position)
	_play("spoon.ogg", -24.0)
	await _reframe_cook()
	if not _live(generation):
		return
	await _speak("farewell")
	if not _live(generation):
		return
	var door := get_node_or_null(door_path)
	if door and not door.is_open and not door.is_locked:
		door.interact()
	_follow_farewell = true
	if is_instance_valid(_art) and _art.has_method("leave_kitchen"):
		await _art.leave_kitchen(_open_side_exit)
	var side := get_node_or_null("%Здание/Structure/Doors/EastExitDoor")
	if side and side.is_open:
		side.set_ajar(0.0, .62)
	_follow_farewell = false
	if not _live(generation):
		return
	_set_step("eat")
	var food := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	food.tween_property(_seat_camera, "global_transform", drink, .46)
	await food.finished
	if _live(generation):
		_offer_seated(_meal_action)


func _open_side_exit() -> void:
	var side := get_node_or_null("%Здание/Structure/Doors/EastExitDoor")
	if side:
		side.set_ajar(86.0, .65)


func _reframe_cook() -> void:
	if is_instance_valid(_cook):
		var target := _cook.global_position + Vector3.UP * 1.52
		var desired := _seat_camera.global_transform.looking_at(target, Vector3.UP)
		var look := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		look.tween_property(_seat_camera, "global_transform", desired, .65)
		await look.finished


func finish_meal() -> void:
	if not _active() or morning_step() != "eat" or not _owned:
		return
	_set_step("eating")
	_player.set_scripted_interaction(null)
	_player.set_interaction_hidden(true)
	var generation := _generation
	_play("spoon.ogg", -15.0)
	_art_call(&"finish_breakfast")
	await _wait(.4)
	if not _live(generation):
		return
	await _stand_up()
	if not _live(generation):
		return
	_restore_controls()
	_set_step("dishes")


func _take_dish(id: StringName) -> void:
	var item := _art.dish(id) as Node3D
	if item == null or is_instance_valid(_cargo):
		return
	var carrier := Cargo.new()
	carrier.routine = self
	carrier.source = id
	carrier.item_id = "day1_dish"
	if not _player.hold_item(carrier):
		carrier.free()
		return
	_cargo = carrier
	item.reparent(carrier, false)
	item.position = Vector3.ZERO
	item.rotation = Vector3(0.08, 0.0, -.08)
	_foley(DISH_CLINK, _dish_actions[id].global_position, -23.0)
	_refresh_actions()


func restore_cargo(id: StringName, carrier: Node3D) -> void:
	if _cargo != carrier:
		return
	_art_call(&"reset_dish", [id])
	_cargo = null
	_refresh_actions()


func _put_dish() -> void:
	if not is_instance_valid(_cargo) or _player.held_item != _cargo:
		return
	var id: StringName = _cargo.source
	# Move the actual prop first; consuming the hand item frees its children.
	_art_call(&"stack_dish", [id])
	_player.consume_held_item()
	_cargo = null
	var placed: Array = _stored_dishes()
	if id not in placed:
		placed.append(id)
	GameState.day1_routine["dishes_at_sink"] = placed
	_foley(DISH_CLINK, _sink_action.global_position, -17.0)
	if placed.size() == DISHES.size():
		_set_step("kitchen_lamp")
		_arm_kitchen_beat()
	else:
		_refresh_actions()


func _arm_kitchen_beat() -> void:
	if _active() and morning_step() == "kitchen_lamp" and not _kitchen_beat.arm():
		# A missing fixture must never keep the schedule or yard locked.
		_on_kitchen_beat_resolved()


func _on_kitchen_beat_resolved() -> void:
	if _active() and morning_step() == "kitchen_lamp":
		_set_step("find_schedule")


func _foley(stream: AudioStream, point: Vector3, db: float) -> void:
	var voice := AudioStreamPlayer3D.new()
	voice.stream = stream
	voice.unit_size = 1.4
	voice.max_distance = 11.0
	voice.volume_db = db
	add_child(voice)
	voice.global_position = point
	voice.finished.connect(voice.queue_free)
	voice.play()


func _process(delta: float) -> void:
	if not _follow_farewell or not is_instance_valid(_cook):
		return
	var aim := _cook.global_position + Vector3.UP * 1.58
	var from := _seat_camera.global_transform
	var to := from.looking_at(aim, Vector3.UP)
	_seat_camera.global_transform = from.interpolate_with(to, 1.0 - exp(-4.2 * delta))


func _stand_up() -> void:
	if not is_instance_valid(_stand) or not is_instance_valid(_player):
		_seat_camera.priority = 0
		return
	_player.velocity = Vector3.ZERO
	_player.global_position = _stand.global_position
	_player.rotation.y = _stand.global_rotation.y
	_player.head.rotation.x = 0.0
	_player.reset_physics_interpolation()
	_player_pcam = _player.get_node_or_null("Head/PlayerPhantomCamera") as PhantomCamera3D
	if is_instance_valid(_player_pcam):
		_player_pcam.force_update_transform()
		_prior_player_camera_tween = _player_pcam.tween_duration
		_player_pcam.tween_duration = STAND_TIME
		_temporary_camera_settings = true
	_seat_camera.priority = 0
	await _wait(STAND_TIME + .05)
	_restore_player_camera_settings()


func _face_while_standing(aim: Vector3) -> void:
	var direction: Vector3 = aim - _player.head.global_position
	if direction.length_squared() < .02:
		return
	var horizontal := Vector2(direction.x, direction.z).length()
	var yaw := atan2(-direction.x, -direction.z)
	var angle := clampf(atan2(direction.y, horizontal), -.78, .54)
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var y_start: float = _player.rotation.y
	tween.tween_method(func(a: float): _player.rotation.y = lerp_angle(y_start, yaw, a), 0.0, 1.0, .40)
	tween.tween_property(_player.head, "rotation:x", angle, .40)
	await tween.finished


func _speak(cue: String) -> void:
	var balloon := Balloon.instantiate() as ConfessionBalloon
	balloon.name = "BreakfastDialogue"
	_balloon = balloon
	add_child(balloon)
	balloon.start(Dialogue, cue, [self])
	await balloon.tree_exited
	_balloon = null


func _open_schedule() -> void:
	if _note.is_open or _owned:
		return
	_lock_controls(false)
	var lines: Array[String] = [
		"Батюшка, на сегодня",
		"— Расчистить двор от снега и веток.",
		"— Нарубить дров для бани.",
		"— Принести воды из колодца.",
		"— Вечером принять прихожан.",
		"Лопата и топор у сарая. Ведро оставила возле колодца.",
		"Храни вас Господь.",
	]
	_note.open(lines)


func _closed_schedule() -> void:
	_restore_controls()
	if not _active() or schedule_read():
		return
	GameState.day1_routine["schedule_read"] = true
	_set_step("ready")
	_player.set_routine_objective("")
	GameState.state_changed.emit()
	GameState.day1_routine["reading_feedback"] = true
	schedule_unlocked.emit()
	var generation := _generation
	await _notify_schedule()
	if not _live(generation):
		return
	await _thought("Придётся пахать как чёрт…", 2.15)
	GameState.day1_routine.erase("reading_feedback")


func _notify_schedule() -> void:
	_notice = CanvasLayer.new()
	_notice.name = "ScheduleUpdated"
	_notice.layer = 17
	add_child(_notice)
	var label := RichTextLabel.new()
	label.name = "Notice"
	label.bbcode_enabled = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	label.offset_top = -110.0
	label.offset_bottom = -66.0
	UI.rich(label, 21, UI.INK)
	label.text = "[center]Журнал событий обновлён!  [b][lb]TAB[rb] Открыть журнал[/b][/center]"
	label.modulate.a = 0.0
	_notice.add_child(label)
	# Make overlays own this notification too, with no new modal.
	var player := _player as Node
	_notice_tween = create_tween()
	_notice_tween.tween_property(label, "modulate:a", 1.0, .25)
	_notice_tween.tween_interval(1.63)
	_notice_tween.tween_property(label, "modulate:a", 0.0, .30)
	while is_instance_valid(label) and _notice_tween.is_running():
		label.visible = _active() and is_instance_valid(player) and not player.is_world_hud_masked()
		await get_tree().process_frame
	if is_instance_valid(_notice):
		_notice.queue_free()
	_notice = null


func _lock_controls(pause_allowed := true) -> void:
	if _owned or not is_instance_valid(_player):
		return
	_owned = true
	_prior_move = _player.can_move
	_prior_look = _player._look_enabled
	_prior_hidden = _player._interaction_hidden
	_player.can_move = false
	_player.velocity = Vector3.ZERO
	_player.set_look_enabled(false)
	_player.set_interaction_hidden(true)
	_player.set_scripted_pause_allowed(pause_allowed)
	_player.clear_temp_hint()


func _restore_player_camera_settings() -> void:
	if _temporary_camera_settings and is_instance_valid(_player_pcam):
		_player_pcam.tween_duration = _prior_player_camera_tween
	_temporary_camera_settings = false


func _restore_controls() -> void:
	if not _owned:
		return
	_owned = false
	_follow_farewell = false
	if is_instance_valid(_seat_camera) and _seat_camera.priority != 0:
		_seat_camera.priority = 0
	_restore_player_camera_settings()
	if not is_instance_valid(_player):
		return
	_player.set_scripted_interaction(null)
	_player.set_scripted_pause_allowed(false)
	_player.lock_interact_until_released()
	_player.set_interaction_hidden(_prior_hidden)
	_player.set_look_enabled(_prior_look)
	_player.can_move = _prior_move


func _thought(line: String, duration: float) -> void:
	if not is_instance_valid(_player):
		return
	_player.show_temp_hint(line, duration, false, UI.HERO_THOUGHT)
	while _active() and is_instance_valid(_player) and _player.has_active_hint():
		await get_tree().physics_frame


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func _live(token: int) -> bool:
	return token == _generation and _active() and is_instance_valid(_player)


func _play(file_name: String, volume: float) -> float:
	var path := "res://assets/audio/day1_v2/" + file_name
	if not ResourceLoader.exists(path):
		return 0.0
	_audio.stream = load(path) as AudioStream
	if _audio.stream == null:
		return 0.0
	_audio.pitch_scale = 1.0
	_audio.volume_db = volume
	_audio.play()
	return _audio.stream.get_length()


func _art_call(method: StringName, args: Array = []) -> Variant:
	if is_instance_valid(_art) and _art.has_method(method):
		return _art.callv(method, args)
	return null
