extends Node3D
## Author-facing Dream 3, distinct from the Red Room (dream_2.tscn).
## The only owner of subtitle timing, E prompts and route outcomes.
## ../StoryStage.apply_story_cue owns scenery, poses, light and spatial sound.

signal story_cue(cue: StringName)
signal phone_answered
signal father_sit_requested

const UI := preload("res://scenes/ui/tape_ui.gd")
const Lines := preload("res://scenes/dreams/dream_3_lines.gd")
const WakeMatch := preload("res://scenes/dreams/snow_road/dream3_wake_match.gd")
const MORNING := "res://main.tscn"
const ENDING_SCREEN := "res://scenes/ui/ending_screen.tscn"
const Swing := preload("res://scenes/dreams/snow_road/memory_swing.gd")
const FATHER_SIT_PROMPT := "[E] Сесть на качели"
const FATHER_SEAT := Vector3(.55, .465, 0.)
const FATHER_LOOK_RADIUS := 3.4
const FATHER_SEAT_RADIUS := 1.8

const MARKERS := [
	&"Entry", &"FirstApartment", &"Cube", &"Swing", &"BusStop", &"NewYear",
	&"PhoneRing", &"Phone", &"Cemetery", &"FirstDrink", &"Dinner", &"EmptyHall",
	&"Garages", &"GarageEnd", &"Glass", &"Demon", &"FatherEnd",
]
const PHONE_PROMPT := "[E] Снять трубку"
const CUBE_PROMPT := "[E] Подобрать кубик"
const GLASS_PROMPT := "[E] Приложить руку"
const RANGE := 2.35

enum Interaction { NONE, CUBE, PHONE, GLASS, FATHER_SEAT }
enum Outcome { NONE, CLARIFY, FATHER, FAMILY }

## Applied by DebugMenu.flags after ready, never written back to GameState.
## 0 uses the actual Red Room answer, 1 overrides to Angel, 2 to Demon.
@export_enum("По сюжету", "Доверял Ангелессе", "Доверял Демонице") var debug_red_room := 0

var _player: CharacterBody3D
var _head: Node3D
var _stage: Node
var _points: Dictionary = {}
var _seen: Dictionary = {}
var _phone_gate: StaticBody3D
var _memory_gate: StaticBody3D
var _memory_gate_position := Vector3.ZERO
var _chapter: StringName
signal caption_shown(speaker: String, words: String)
var _prompt := Interaction.NONE
var _outcome := Outcome.NONE
var _choice_ui: CanvasLayer
var _choice_mouse := Input.MOUSE_MODE_CAPTURED
var _cube_ready := false
var _phone_ready := false
var _glass_ready := false
var _locked := false
var _paused_look := true
var _trust_demon := false
var _play_fov := 75.0
var _cinema_lens: PhantomCamera3D
var _father_sit_ready := false
var _father_seen := false
var _father_gaze_time := 0.0


func _ready() -> void:
	# F1 applies late flags and Player raises the fade gate on a normal scene switch.
	set_physics_process(false)
	_start.call_deferred()


func _start() -> void:
	_player = get_parent().get_node_or_null("Player") as CharacterBody3D
	_stage = get_parent().get_node_or_null("StoryStage")
	if not is_instance_valid(_player):
		push_error("Dream 3: the staged scene must have a Player instance")
		return
	for marker in MARKERS:
		var anchor := get_node_or_null(NodePath(String(marker))) as Marker3D
		if anchor == null:
			push_error("Dream 3: missing story anchor " + String(marker))
			return
		_points[marker] = anchor
	_stage.memory_dissolving.connect(_memory_fade_started)
	_stage.memory_dissolved.connect(_memory_fade_finished)
	_head = _player.get_node_or_null("Head") as Node3D
	_player.set_dream_conventions(true, false)
	_player.clear_temp_hint()
	_install_phone_gate()
	set_physics_process(true)
	var tree := get_tree()
	while is_inside_tree() and is_instance_valid(_player) and (SceneHandoff.busy or tree.paused or bool(_player.get("is_fading"))):
		await tree.process_frame
	if is_inside_tree() and is_instance_valid(_player):
		await _walk_road()


func _cue(cue: StringName) -> void:
	if _seen.has(cue):
		return
	_seen[cue] = true
	if is_instance_valid(_stage) and _stage.has_method("apply_story_cue"):
		_stage.apply_story_cue(cue)
	story_cue.emit(cue)


func _point(id: StringName) -> Vector3:
	return (_points[id] as Marker3D).global_position


func _flat_distance(to: Vector3) -> float:
	var delta := _player.global_position - to
	return Vector2(delta.x, delta.z).length()


## Warm/dark tableaux line up along -Z. The real approach radius triggers each
## tableau; crossing its nearby longitudinal plane also counts on a sprint.
## The single sequential coroutine prevents multiple captions from competing.
func _approach(id: StringName, lead: float, width := 9.0) -> void:
	var pos := _point(id)
	await _approach_point(pos, lead, width)


func _approach_point(pos: Vector3, lead: float, width: float) -> void:
	while true:
		if not get_tree().paused and not SceneHandoff.busy:
			var from := _player.global_position - pos
			if absf(from.x) <= width and from.z <= lead and from.z >= minf(-6.0,lead-5.0):
				return
		await get_tree().physics_frame


func _at(id: StringName, radius: float) -> void:
	var pos := _point(id)
	while get_tree().paused or _flat_distance(pos) > radius:
		await get_tree().physics_frame


func _pause(seconds: float) -> void:
	if seconds > 0.0:
		await get_tree().create_timer(seconds, false).timeout


func _say(row: Array) -> void:
	while is_instance_valid(_memory_gate) and _player.global_position.z>_memory_gate_position.z+16.:
		await get_tree().physics_frame
	caption_shown.emit(String(row[0]),String(row[1]))
	if row.size() > 2:
		_cue(row[2])
		if row[2]==&"first_pour":get_tree().create_timer(.48,false).timeout.connect(_cue.bind(&"bottle_distant"))
	await _player.say_manual_line(String(row[1]), String(row[0]))


func _say_all(lines: Array, time_between := 0.0) -> void:
	for i in lines.size():
		await _say(lines[i])
		if i + 1 < lines.size():
			await _pause(time_between)


func _begin_memory(cue:StringName, marker:StringName, distance:float)->void:
	await _approach(marker,distance)
	_chapter=marker
	_memory_gate_position=_point(marker)
	_stop_at(_memory_gate_position.z+2.2)
	_cue(cue)
	await _pause(2.30 if marker==&"Swing" else 1.45) # First see the warm room opening in front of us, then read.

func _stop_at(z:float)->void:
	if not is_instance_valid(_memory_gate):
		_memory_gate=StaticBody3D.new()
		_memory_gate.name="UnfinishedMemoryThreshold"
		_memory_gate.collision_layer=1
		var c:=CollisionShape3D.new()
		var b:=BoxShape3D.new()
		b.size=Vector3(23,7,.20)
		c.shape=b
		_memory_gate.add_child(c)
		add_child(_memory_gate)
	_memory_gate.position=Vector3(0,2.25,z)

func _retire_story_gate(gate: StaticBody3D) -> void:
	if not is_instance_valid(gate):
		return
	# Remove collision on the cue, not at the later queued deletion.
	gate.collision_layer = 0
	gate.collision_mask = 0
	gate.queue_free()


func _release_memory_gate() -> void:
	_retire_story_gate(_memory_gate)
	_memory_gate = null


func _resolve_memory()->void:
	# Required action and travel threshold are independent from proximity.
	# The route opens even if the cast is still waiting on the left/right.
	while _stage.memory_action_pending(_chapter):
		await get_tree().physics_frame
	_release_memory_gate()
	_stage.finish_memory(_chapter)
	_chapter=&""


func _memory_fade_started(marker:StringName)->void:
	if marker==&"Cemetery":_cue(&"cemetery_fade")


func _memory_fade_finished(marker:StringName)->void:
	if marker==&"Swing":_cue(&"swing_empty")


func _walk_road() -> void:
	_cue(&"entered")
	await _begin_memory(&"apartment_start",&"FirstApartment",9.0)
	await _say_all(Lines.APARTMENT, .38)
	_cue(&"apartment_laugh")
	await _pause(.65)
	# Show the bounce while the player is still at the opening. The normal
	# threshold is removed once the cube lies ahead in the snow, not at E.
	_cue(&"cube_fall")
	await _pause(.91)
	_cue(&"cube_rest")
	_cube_ready = true
	await _resolve_memory()
	await _begin_memory(&"swing_start",&"Swing",9.0)
	await _say_all(Lines.SWING, .34)
	await _pause(1.05) # see another swing after the laugh, whether or not yet near
	await _resolve_memory()
	await _approach(&"Swing", -4.0)
	_cue(&"swing_passed")

	await _begin_memory(&"bus_stop_start",&"BusStop",9.0)
	await _say_all(Lines.BUS_STOP, .40)
	_cue(&"bus_stop_laugh")
	await _pause(.8)
	await _resolve_memory()

	await _begin_memory(&"new_year_start",&"NewYear",9.0)
	_cue(&"new_year_countdown")
	await _pause(.67)
	_cue(&"new_year_plant_star")
	await _pause(.72)
	_cue(&"new_year_star_set")
	await _pause(.28)
	await _say_all(Lines.NEW_YEAR)
	_cue(&"new_year_flash")
	await _pause(.36) # the room returns to its exposure before the first garland bulb
	_cue(&"new_year_garland")
	await _pause(.34)
	_cue(&"new_year_chimes")
	await _pause(.92)
	_cue(&"new_year_laughter")
	await _pause(3.52)
	_cue(&"warmth_end")
	await _resolve_memory()

	await _approach(&"PhoneRing", 0.0)
	_cue(&"phone_ring")
	_phone_ready = true
	await phone_answered
	await _last_call()

	await _walk_cemetery()

	await _begin_memory(&"first_drink_start",&"FirstDrink",9.0)
	await _say_all(Lines.FIRST_DRINK, .60)
	await _pause(.65)
	await _resolve_memory()

	await _begin_memory(&"dinner_start",&"Dinner",9.0)
	await _say_all(Lines.DINNER, .52)
	await _resolve_memory()
	await _begin_memory(&"empty_hall_start",&"EmptyHall",9.0)
	await _pause(4.0)
	await _resolve_memory()
	_cue(&"empty_hall_exit")

	await _approach(&"Garages", 5.0)
	_cue(&"garages_start")
	for i in Lines.GARAGES.size():
		var position_on_road:Vector3=_stage.garage_story_point(i)
		await _approach_point(position_on_road, 1.0, 8.0)
		_memory_gate_position=position_on_road
		_stop_at(position_on_road.z+.05)
		_cue(StringName("garage_voice_%d" % (i + 1)))
		await _say(Lines.GARAGES[i])
		_release_memory_gate()
		_cue(StringName("garage_line_done_%d" % (i + 1)))
	# The final steel-door beat is triggered by approach, not a second wall.
	_cue(&"garages_before_slam")
	_stage.arm_final_garage()
	var departure_z: float = _stage.garage_exit_trigger_z()
	while not _stage.garage_final_in_reach and (_player.global_position.z > departure_z or get_tree().paused):
		await get_tree().physics_frame
	_cue(&"garages_slam")
	if not _stage.garage_final_has_met:
		await _stage.garage_final_contact
	_cue(&"garages_contact")
	await _pause(4.1)
	_cue(&"bottle_reveal")

	await _at(&"Glass", 7.0)
	_cue(&"glass_ready")
	_glass_ready = true
	while _glass_ready:
		await get_tree().physics_frame
	await _touch_glass()
	await _last_temptation()


func _walk_cemetery() -> void:
	await _approach(&"Cemetery", 9.0)
	_chapter = &"Cemetery"
	_memory_gate_position = _point(_chapter)
	# Stay free to walk up beside the grave. The story threshold only
	# guards the far exit until the question and its nod have finished.
	_stop_at(_memory_gate_position.z - 5.0)
	_cue(&"cemetery_start")
	await _approach(&"Cemetery", 4.0)
	_cue(&"grief_question")
	await _say_all(Lines.AT_THE_GRAVE)
	await _resolve_memory()
	_cue(&"cemetery_exit_open")


func _install_phone_gate() -> void:
	# Curtain continues crosswise behind the table while the conversation
	# is unresolved. It stops shortcuts to later memories, not backtracking.
	_phone_gate = StaticBody3D.new()
	_phone_gate.name = "PhoneFogBoundary"
	_phone_gate.collision_layer = 1
	_phone_gate.collision_mask = 0
	add_child(_phone_gate)
	_phone_gate.global_position = _point(&"Phone") + Vector3(0, 2.0, -4.3)
	var boundary := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(28, 8, .24)
	boundary.shape = box
	_phone_gate.add_child(boundary)


func _can_reach(id: StringName) -> bool:
	if _flat_distance(_point(id)) > RANGE:
		return false
	if not is_instance_valid(_head):
		return true
	var aim := _point(id) - _head.global_position
	aim.y = 0.0
	var forward := -_head.global_basis.z
	forward.y = 0.0
	return aim.length_squared() < .07 or forward.normalized().dot(aim.normalized()) >= .48


func _physics_process(delta: float) -> void:
	if _player.get("is_fading") or _locked or SceneHandoff.busy:
		_set_prompt(Interaction.NONE)
		return
	if _father_sit_ready:
		_update_father_seat_prompt(delta)
		return
	# A visual reveal does not mean the player has reached the bottle.
	# Fade the score at hand range, even if they look away or do not press E.
	if _glass_ready and not _seen.has(&"bottle_reached") and _flat_distance(_point(&"Glass")) <= RANGE:
		_cue(&"bottle_reached")
	if _phone_ready and _can_reach(&"Phone"):
		_set_prompt(Interaction.PHONE)
	elif _glass_ready and _can_reach(&"Glass"):
		_set_prompt(Interaction.GLASS)
	elif _cube_ready and _can_reach(&"Cube"):
		_set_prompt(Interaction.CUBE)
	else:
		_set_prompt(Interaction.NONE)


func _set_prompt(next: Interaction) -> void:
	if _prompt == next:
		return
	_prompt = next
	_player.set_scripted_interaction(self if next != Interaction.NONE else null)
	if next != Interaction.NONE:
		# Holding E before entering range cannot pick up a second object
		# or roll through the first caption.
		_player.lock_interact_until_released()


func get_prompt() -> String:
	match _prompt:
		Interaction.CUBE:
			return CUBE_PROMPT
		Interaction.PHONE:
			return PHONE_PROMPT
		Interaction.GLASS:
			return GLASS_PROMPT
		Interaction.FATHER_SEAT:
			return FATHER_SIT_PROMPT
	return ""


func interact(actor: Node = null) -> void:
	if actor != _player or _locked or get_tree().paused:
		return
	match _prompt:
		Interaction.CUBE:
			if not _cube_ready or not _can_reach(&"Cube"):
				return
			_cube_ready = false
			_cue(&"cube_taken")
		Interaction.PHONE:
			if not _phone_ready or not _can_reach(&"Phone"):
				return
			_phone_ready = false
			_lock_player(true)
			_set_prompt(Interaction.NONE)
			phone_answered.emit()
			return
		Interaction.GLASS:
			if not _glass_ready or not _can_reach(&"Glass"):
				return
			_cue(&"bottle_reached")
			_glass_ready = false
			_lock_player(false)
		Interaction.FATHER_SEAT:
			if not _father_sit_ready or not _father_seen or not _near_father_seat():
				return
			_father_sit_ready = false
			_set_prompt(Interaction.NONE)
			_lock_player(false)
			father_sit_requested.emit()
			return
		_:
			return
	_set_prompt(Interaction.NONE)


func _lock_player(allow_look: bool) -> void:
	if not _locked:
		_paused_look = bool(_player.get("_look_enabled"))
	_locked = true
	_player.can_move = false
	_player.velocity = Vector3.ZERO
	_player.set_look_enabled(allow_look and _paused_look)
	_player.set_interaction_hidden(true)
	_player.crosshair.hide()
	_player.lock_interact_until_released()


func _unlock_player() -> void:
	_locked = false
	_player.set_look_enabled(_paused_look)
	_player.set_interaction_hidden(false)
	_player.can_move = true
	_player.crosshair.visible = TapePreferences.aim
	_player.lock_interact_until_released()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _look_at_mark(target: Vector3, duration: float) -> void:
	if not is_instance_valid(_head):
		return
	var ray := _head.global_position.direction_to(target)
	var tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var yaw := _player.rotation.y
	var pitch := _head.rotation.x
	var target_yaw := atan2(-ray.x, -ray.z)
	var target_pitch := atan2(ray.y, Vector2(ray.x, ray.z).length())
	_player.set_look_enabled(false)
	tween.tween_method(func(weight: float):
		_player.rotation.y = lerp_angle(yaw, target_yaw, weight)
		_head.rotation.x = lerpf(pitch, target_pitch, weight)
	, 0.0, 1.0, duration)
	await tween.finished


func _last_call() -> void:
	_cue(&"phone_pickup")
	await _stage.wait_for_phone_motion()
	await _say_all(Lines.PHONE)
	_cue(&"phone_hangup")
	await _stage.wait_for_phone_motion()
	_retire_story_gate(_phone_gate)
	_phone_gate = null
	_unlock_player()
	_cue(&"cemetery_reveal")


func _touch_glass() -> void:
	_cue(&"glass_touch")
	await _stage.settle_glass_reach(_player, _head)
	# Plant the feet and let the gaze fall from her eyes to her hand. Lead
	# with the elbow, then let the last fingers settle before the first line.
	await _pause(.18)
	_cue(&"glass_fingers")
	await _pause(1.15)
	await _say_all(Lines.DAUGHTER)
	await _pause(.65)
	await _say_all(Lines.GUILT)
	# The same authored 4.10 seconds alone with the shot: no new line,
	# auto-advance, or turn around. Peel the fingers away before the cut.
	await _pause(3.27)
	_cue(&"glass_release")
	await _pause(.83)


func _last_temptation() -> void:
	# One shared ticket, released if the player leaves or skips the lead-in.
	SceneHandoff.prepare(MORNING, 45_000_000)
	_trust_demon = debug_red_room == 2 or (debug_red_room == 0 and GameState.red_room_answer == GameState.RedRoomAnswer.TRUST_DEMON)
	_cue(&"demon_start_demon" if _trust_demon else &"demon_start_angel")
	# The authored board stays the same size. A short lens move and a
	# grounded step give a close shot, then the mouse is the owner's again.
	await _frame_demon(.86,31.)
	await _pause(.64 if _trust_demon else .24)
	await _say(Lines.DEMON_INTRO[0])
	await _pause(2.10 if _trust_demon else 1.24)
	_cue(&"demon_turn")
	await _say(Lines.DEMON_INTRO[1])
	await _pause(.77 if _trust_demon else .58)
	await _stage.wait_for_demon_turn()
	_cue(&"demon_approach")
	await _frame_demon(.90,32.)
	_cue(&"demon_close")
	await _say(Lines.DEMON_INTRO[2])
	await _pause(3.2 if _trust_demon else 2.15)
	await _say_all(Lines.DEMON_TEMPT, .57 if _trust_demon else .27)
	_cue(&"father_offer")
	await _pause(3.2)
	await _say_all(Lines.DEMON_OFFER, .64)

	var clarified := false
	while true:
		_present_choices(not clarified)
		while _outcome == Outcome.NONE:
			await get_tree().process_frame
		match _outcome:
			Outcome.CLARIFY:
				clarified = true
				await _ask_about_family()
			Outcome.FATHER:
				if await _go_to_father():
					return
			Outcome.FAMILY:
				if await _go_to_family():
					return


func _frame_demon(duration:float,target_fov:float)->void:
	if not is_instance_valid(_head) or not _stage.has_method("demon_shot_target"):
		return
	if not _cinema_lens:
		_cinema_lens=_head.get_node_or_null("PlayerPhantomCamera") as PhantomCamera3D
		if _cinema_lens:
			_play_fov=_cinema_lens.fov
			_cinema_lens.camera_3d_resource=_cinema_lens.camera_3d_resource.duplicate()
	var before_fov:=_cinema_lens.fov if _cinema_lens else _play_fov
	var yaw:=_player.rotation.y
	var tilt:=_head.rotation.x
	var pin:Vector3=_stage.demon_shot_eyes_local()
	_player.set_look_enabled(false)
	var move:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	move.tween_method(func(w:float):
		var center:Vector3=_stage.demon_shot_target(pin)
		var d:=_head.global_position.direction_to(center)
		_player.rotation.y=lerp_angle(yaw,atan2(-d.x,-d.z),w)
		_head.rotation.x=lerpf(tilt,atan2(d.y,Vector2(d.x,d.z).length()),w)
		if _cinema_lens:_cinema_lens.fov=lerpf(before_fov,target_fov,w)
	,0.,1.,duration)
	await move.finished
	_player.set_look_enabled(_paused_look)


func _release_close_lens()->void:
	if not _cinema_lens:return
	var ease:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	ease.tween_property(_cinema_lens,"fov",_play_fov,2.9)


func _present_choices(can_ask: bool) -> void:
	_outcome = Outcome.NONE
	_choice_mouse = Input.mouse_mode
	var rows: Array = []
	if can_ask:
		rows.append(["А дочь? Жена? Они там будут?", _select.bind(Outcome.CLARIFY)])
	rows.append(["Я хочу домой. К ним", _select.bind(Outcome.FAMILY)])
	rows.append(["Я хочу увидеть отца", _select.bind(Outcome.FATHER)])
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_choice_ui = UI.choices(self, "", rows, true, "ГГ")


func _select(outcome: Outcome) -> void:
	if not is_instance_valid(_choice_ui) or _outcome != Outcome.NONE or get_tree().paused:
		return
	_outcome = outcome
	_choice_ui.hide()
	_choice_ui.queue_free()
	_choice_ui = null
	Input.mouse_mode = _choice_mouse
	_player.lock_interact_until_released()


func _ask_about_family() -> void:
	_cue(&"demon_frown")
	await _pause(1.5)
	var pauses := [.40, 1.34, 2.06, .54, .38, .46, .32]
	for i in Lines.CLARIFY.size():
		await _say(Lines.CLARIFY[i])
		await _pause(pauses[i])
	_cue(&"demon_laugh")
	await _pause(1.45)


func _go_to_father() -> bool:
	_release_close_lens()
	_cue(&"father_ending")
	await _say_all(Lines.FATHER)
	if not bool(_stage.get("father_path_open")):
		await _stage.father_path_ready
	_unlock_player()
	_cue(&"father_path_walk")
	_father_sit_ready = true
	while is_inside_tree():
		await father_sit_requested
		if await _sit_father_swing():
			return true
		_father_sit_ready = true
		_unlock_player()
	return false


func _father_eye_target() -> Vector3:
	var playground := _stage.get("playground") as Node3D
	var father := playground.get_node_or_null(^"Father") as Node3D
	return father.to_global(Vector3.UP * 1.45) if is_instance_valid(father) else playground.to_global(Vector3(.5, 1.45, -.92))


func _near_father_seat() -> bool:
	var playground := _stage.get("playground") as Node3D
	var seat := playground.to_global(FATHER_SEAT)
	return _flat_distance(seat) <= FATHER_SEAT_RADIUS and absf(_player.global_position.y - seat.y) < 1.15


func _update_father_seat_prompt(delta: float) -> void:
	if not _father_seen:
		var target := _father_eye_target()
		var toward := target - _head.global_position
		if toward.length() <= FATHER_LOOK_RADIUS and (-_head.global_basis.z).dot(toward.normalized()) >= .86:
			_father_gaze_time += delta
		else:
			_father_gaze_time = 0.0
		if _father_gaze_time >= .22:
			_father_seen = true
			_cue(&"father_seen")
	_set_prompt(Interaction.FATHER_SEAT if _father_seen and _near_father_seat() else Interaction.NONE)


func _sit_father_swing() -> bool:
	var playground := _stage.get("playground") as Node3D
	var seat := playground.to_global(FATHER_SEAT)
	var eye := seat + Vector3.UP * .72
	var target := _father_eye_target()
	var forward := eye.direction_to(target)
	var from_position := _player.global_position
	var from_yaw := _player.rotation.y
	var from_head := _head.position
	var from_pitch := _head.rotation.x
	var end_position := Vector3(seat.x, from_position.y, seat.z)
	var end_head := from_head + Vector3.UP * (eye.y - _head.global_position.y)
	var end_yaw := atan2(-forward.x, -forward.z)
	var end_pitch := atan2(forward.y, Vector2(forward.x, forward.z).length())
	var swing: Node3D
	for child in playground.get_children():
		if child.get_script() == Swing:
			swing = child as Node3D
			break
	var hinge: Node3D
	var swing_was_processing := false
	var start_hinge := 0.0
	if is_instance_valid(swing):
		var pivots: Array = swing.get("pivots")
		if pivots.size() >= 2:
			hinge = pivots[1] as Node3D
			start_hinge = hinge.rotation.x
			swing_was_processing = swing.is_processing()
			swing.set_process(false)
	var sit := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	sit.tween_property(_player, "global_position", end_position, .72)
	sit.tween_property(_player, "rotation:y", from_yaw + angle_difference(from_yaw, end_yaw), .72)
	sit.tween_property(_head, "position", end_head, .72)
	sit.tween_property(_head, "rotation:x", end_pitch, .72)
	if is_instance_valid(hinge):
		sit.tween_property(hinge, "rotation:x", 0., .72)
	var creak := swing.get("creak") as AudioStreamPlayer3D if is_instance_valid(swing) else null
	if is_instance_valid(creak):
		sit.tween_callback(creak.play).set_delay(.43)
	await sit.finished
	_cue(&"father_sits")
	await _pause(.42)
	var previous_choice := GameState.snow_road_choice
	var previous_ending := GameState.last_ending
	var remember := func():
		GameState.snow_road_choice = GameState.SnowRoadChoice.FATHER
		GameState.last_ending = "father"
	var result := await SceneHandoff.go(ENDING_SCREEN, SceneHandoff.NORMAL, remember)
	if result == OK:
		return true
	GameState.snow_road_choice = previous_choice
	GameState.last_ending = previous_ending
	_player.global_position = from_position
	_player.rotation.y = from_yaw
	_head.position = from_head
	_head.rotation.x = from_pitch
	if is_instance_valid(hinge):
		hinge.rotation.x = start_hinge
		swing.set_process(swing_was_processing)
	return false

func _go_to_family() -> bool:
	await _say_all(Lines.FAMILY, .65)
	await _pause(.22)
	var look_before: bool = _player.get("_look_enabled")
	_lock_player(false)
	if _seen.has(&"family_ending"):_stage.begin_family_departure()
	else:_cue(&"family_ending")
	if await _wake_after_last_shot():
		return true
	_stage.cancel_family_departure()
	_player.set_look_enabled(look_before)
	return false


func _wake_after_last_shot() -> bool:
	var matcher := WakeMatch.new(_player, _head, _cinema_lens)
	var play_match := func(audio: Node):
		await matcher.family(_stage, audio)
	var written := GameState.wake_after_snow_road.bind(GameState.SnowRoadChoice.FAMILY)
	var result := await SceneHandoff.go_snow_road(MORNING, false, play_match, written)
	if result != OK:
		matcher.cancel()
	return result == OK
