extends "res://scenes/dreams/dream_base.gd"
## Сон 1 keeps its original red room and internal dream_1.tscn route.
## Both real telephone interactions converge only at the verified scene handoff.
const Copy := preload("res://data/dialogues/dream_2_phone_lines.gd")
const UI := preload("res://scenes/ui/tape_ui.gd")
const Phone := preload("res://scenes/dreams/dream_1_phone.gd")
const Ring := preload("res://assets/audio/dream_2/rotary_ring.wav")
const Busy := preload("res://assets/audio/dream_2/rotary_busy.wav")
const Line := preload("res://assets/audio/dream_2/rotary_line.wav")
const Ambience := preload("res://assets/audio/story_a/dream_2_red_room.ogg")
const Click := preload("res://assets/audio/foley_b/cassette_click.ogg")
const SeatCreak := preload("res://assets/audio/foley_b/pew_creak.ogg")
const Arrival := preload("res://assets/audio/story_a/dream_angel_arrives.wav")
const Cloth := preload("res://assets/audio/foley_b/cloth_layers.ogg")
const Breath := preload("res://assets/audio/dream_2/handset_breath.ogg")
const Chuckle := preload("res://assets/audio/dream_2/handset_chuckle.ogg")
const Laugh := preload("res://assets/audio/dream_2/handset_laugh.ogg")
const DarkLaugh := preload("res://assets/audio/sfx/it_laughs_at_you.wav")
const Apartment := preload("res://assets/audio/dream_2/handset_apartment.ogg")
const Drop := preload("res://assets/audio/foley_b/wind_gust.ogg")
const Demoness := preload("res://scenes/characters/demon_identity.gd")
const Drapes := preload("res://scenes/dreams/red_room_curtain.gd")
const CurtainSurface := preload("res://assets/materials/finish_library/red_room_cloth.tres")
const SeatedAngel := preload("res://scenes/characters/angelessa/angelessa_3d.gd")

const RING_SECONDS := 2.40
const RING_LIMIT := 5
const STARTED_KEY := "dream1_ring_started_msec"
const RESULT_KEY := "dream1_phone_answered"
const PORTAL_Z := 2.64
const FACE_POINTS := [Vector3(.66, 1.69, 6.98),Vector3(-.95, 1.69, -6.98)]
const WEST_SLIT := Vector3(-5.49,1.18,-.024)
const SEAT_EYE := 1.17
const STANDING_EYE := 1.70
const SLIT_CLOSED := Color("#0a0307")
const SLIT_OPEN := Color("#331319")
const INTRO_READ_TIME := 1.46
const LOOK_WINDOW := 4.6
const DEPARTURE_TRIES := 3
const DEPARTURE_RETRY_GOAL := "Не удалось проснуться. [E] Повторить переход"
var _handset_hold := Transform3D(Basis.from_euler(Vector3(-.35,.05,-1.13)),Vector3(.42,-.28,-.42))

enum Sighting { NONE, DAY, NIGHT, BOTH }
enum Seam { CLOSED, EYE, OPEN, GRIN, SLAM, DARK }
enum Stage { FIRST_RING, FAMILY_CALL, ANGEL_REVEAL, CHAIR, SEATING, QUESTION_MENU, TOPIC, WARNING,
	SECOND_RING, STRANGER_CALL, TURN, IGNORE, DEPARTURE }

var stage := Stage.FIRST_RING
var second_ring_count := 0
var asked_topics: Dictionary = {}
var face_seen := false
var silhouette_played := false
var portal_passes := 0

var _decision_elapsed := 0.
var _turn_elapsed := 0.
var _question_buttons: Dictionary = {}
var _choice_panel: Control
var _answer_audio: AudioStreamPlayer3D
var _room_audio: AudioStreamPlayer
var _phone_audio: AudioStreamPlayer3D
var _band_audio: AudioStreamPlayer3D
var _family_audio: AudioStreamPlayer3D
var _curtain_cover: ColorRect
var _drop_streaks: ColorRect
var _turn_start_yaw := 0.
var _turn_caption_closed := false
var _face_beat_done := false
var _seam_beat := Seam.CLOSED
var _seam_black: ColorRect
var _intro_started := false
var _intro_readable := 0.
var _angel_speaking := false
var _clock := 0.
var _passing := false
var _curtains: Array[MeshInstance3D] = []
var _slit_face: Marker3D
var _faces: Array[Marker3D] = []
var _peek_card: MeshInstance3D
var _face_lips: Dictionary = {}
var _face_backings: Dictionary = {}
var _seat_exception := false
var _angel_pose: Tween
var _slit_shadow: Sprite3D
var _west_lip: MeshInstance3D
var _west_backing: StandardMaterial3D
var _shadow_anchor: Marker3D
var _game_camera: Camera3D
var _head: Node3D
var _ring_started_msec := 0
var _closing := false
var _answered := false
var _departing := false
var _departure_retry_ready := false
var _fall_camera: Camera3D
var _room_environment: Environment
var _fall_reveals: Dictionary = {}

@onready var phone: Phone = $TableSet/Phone
@onready var phone_target: StaticBody3D = $TableSet/PhoneInteract
@onready var chair_target: StaticBody3D = $HeroChair
@onready var _angel: SeatedAngel = $AngelChair/Angelessa
@onready var _angel_voice: Marker3D = $AngelChair/VoiceAnchor
@onready var _key: SpotLight3D = $TableSet/PhonePractical
@onready var _angel_lighting: Node3D = $AngelChair/AngelLighting
@onready var _seat_center: Marker3D = $HeroChair/SeatCenter
@onready var _seat_apron: Marker3D = $HeroChair/SeatApron


func _ready() -> void:
	super._ready()
	_ring_started_msec = int(GameState.day1_routine.get(STARTED_KEY, 0))
	GameState.day1_routine.erase(STARTED_KEY)
	_player.set_dream_conventions(true, true)
	_player.set_hud_suppressed(false)
	_player.set_scripted_pause_allowed(true)
	_player.lock_interact_until_released()
	_head = _player.head
	_game_camera = _player.get_node("Camera3D")
	_game_camera.global_transform = _head.global_transform
	_game_camera.make_current()
	_game_camera.fov = 68.
	_angel.hide()
	_angel_lighting.hide()
	# Keep the bright table practical/general rake off the actor card, while
	# retaining the shared environment, existing chair and local red bounce.
	var angel_card := _angel.get_node("Quad") as MeshInstance3D
	angel_card.layers = 2
	_prepare_ui()
	_prepare_curtains()
	_prepare_audio()
	# Reuse the bedroom ring's actual sample position, not just its pitch.
	var offset := 0. if _ring_started_msec == 0 else fposmod((Time.get_ticks_msec()-_ring_started_msec)*.001,RING_SECONDS)
	_phone_audio.stream = _loop(Ring)
	_phone_audio.play(offset)
	_room_audio.play()
	create_tween().tween_property(_room_audio,"volume_db",-23.,1.1)
	_start_caption.call_deferred()


func _start_caption() -> void:
	while SceneHandoff.busy and is_inside_tree():
		await get_tree().process_frame
	if is_inside_tree():
		_ensure_intro()


func _ensure_intro() -> void:
	if _intro_started or stage not in [Stage.FIRST_RING,Stage.FAMILY_CALL]:
		return
	_intro_started = true
	say(Copy.INTRO,3.6)


func _leave_intro_room_to_read() -> void:
	# Accept E and start the whole lift/reception beat immediately. Only the
	# first new caption has to wait, and only if the thought was still typing.
	while _player.has_active_hint() and _intro_readable < INTRO_READ_TIME:
		await get_tree().process_frame


func _prepare_audio() -> void:
	_room_audio = AudioStreamPlayer.new()
	_room_audio.name = "RedRoomMemory"
	_room_audio.stream = _loop(Ambience)
	_room_audio.volume_db = -50.
	add_child(_room_audio)
	_phone_audio = _emitter("TelephoneBell",phone,Vector3(0,.12,0),2.8,14.,-5.)
	_answer_audio = _emitter("HandsetVoice",phone.receiver,Vector3(.13,-.015,0),.55,4.,-11.)
	_band_audio = _emitter("HandsetLine",phone.receiver,Vector3(.13,-.015,0),.54,4.,-20.)
	_family_audio = _emitter("HandsetApartment",phone.receiver,Vector3(.13,-.015,0),.68,4.,-14.)


func _emitter(label: String, parent: Node3D, at: Vector3, unit: float, reach: float, level: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.name = label
	player.position = at
	player.unit_size = unit
	player.max_distance = reach
	player.volume_db = level
	parent.add_child(player)
	return player


func _loop(sample: AudioStream) -> AudioStream:
	var stream := sample.duplicate() as AudioStream
	if stream is AudioStreamWAV:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = roundi(stream.get_length()*stream.mix_rate)
	elif stream is AudioStreamOggVorbis:
		stream.loop = true
	return stream


func _play(player: AudioStreamPlayer3D, sample: AudioStream, level: float, repeat := false) -> void:
	player.stop()
	player.stream = _loop(sample) if repeat else sample
	player.volume_db = level
	player.play()


func _room_cue(parent: Node3D, sample: AudioStream, level: float, reach := 8., shift := 1.) -> AudioStreamPlayer3D:
	var cue := _emitter("Foley",parent,Vector3.ZERO,1.5,reach,level)
	cue.stream = sample
	cue.pitch_scale = shift
	cue.finished.connect(cue.queue_free,CONNECT_ONE_SHOT)
	cue.play()
	return cue


func _fade_out(sound: Node, seconds: float) -> void:
	if not is_instance_valid(sound) or not sound.playing:
		return
	var t := create_tween().set_trans(Tween.TRANS_SINE)
	t.tween_property(sound,"volume_db",-60.,seconds)
	await t.finished
	if is_instance_valid(sound):
		sound.stop()


func _tail(sample: AudioStream, level: float, pitch := 1.) -> AudioStreamPlayer:
	var sound := AudioStreamPlayer.new()
	sound.stream = sample
	sound.volume_db = level
	sound.pitch_scale = pitch
	add_child(sound)
	sound.play()
	return sound


func _prepare_ui() -> void:
	# A turn during typing may finish before the player dismisses the line.
	# Drop the set to black *below* the player's caption layer in that case.
	var seam_layer := CanvasLayer.new()
	seam_layer.name = "CurtainBlackBelowCaptions"
	seam_layer.layer = 0
	add_child(seam_layer)
	_seam_black = ColorRect.new()
	_seam_black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seam_layer.add_child(_seam_black)
	_seam_black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_seam_black.color = Color.BLACK
	_seam_black.hide()
	var layer := CanvasLayer.new()
	layer.name = "DreamPhoneCovers"
	layer.layer = 21
	add_child(layer)
	_curtain_cover = ColorRect.new()
	_curtain_cover.name = "OpaqueCurtainCover"
	_curtain_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_curtain_cover)
	_curtain_cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_curtain_cover.color = Color(0,0,0,0)
	_drop_streaks = ColorRect.new()
	_drop_streaks.name = "FallingThroughDark"
	_drop_streaks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_drop_streaks)
	_drop_streaks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var air := ShaderMaterial.new()
	air.shader = preload("res://assets/shaders/dream_1_fall_streaks.gdshader")
	air.set_shader_parameter("intensity",0.)
	_drop_streaks.material = air
	_drop_streaks.hide()

	var menu := CanvasLayer.new()
	menu.name = "QuestionsUI"
	menu.layer = 13
	add_child(menu)
	_choice_panel = Control.new()
	_choice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.add_child(_choice_panel)
	_choice_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_choice_panel.hide()


func _prepare_curtains() -> void:
	for n in [$PleatsBack,$PleatsLeft,$PleatsRight,$PleatsReturn]:
		_curtains.append(n)
	for side: float in [-1.,1.]:
		var x := side*5.22
		var y_turn := -side*PI*.5
		_cloth_strip("PassageInner",Vector3(x,0,PORTAL_Z-.75),y_turn,.96,2.1)
		_cloth_strip("PassageOuter",Vector3(x,0,PORTAL_Z+.76),y_turn,.95,4.5)
		_seam_dark(Vector3(side*5.31,2.56,PORTAL_Z),y_turn,.59,5.12)

	# Whichever side the caller approached, the second handset cue uses
	# the more distant eyeline. Both openings are part of the room.
	for i in FACE_POINTS.size():
		var mouth: Vector3 = FACE_POINTS[i]
		var wall_sign := signf(mouth.z)
		var yaw := PI if wall_sign > 0. else 0.
		var lip_z := mouth.z-wall_sign*.073
		var left := _cloth_strip("FaceSlitLeft",Vector3(mouth.x-.595,0,lip_z),yaw,1.2,.41)
		var right := _cloth_strip("FaceSlitRight",Vector3(mouth.x+.595,0,lip_z),yaw,1.2,2.21)
		var backing := _seam_dark(Vector3(mouth.x,2.60,mouth.z+wall_sign*.21),yaw,1.93,5.20)
		# Only the selected opening gets the actor. These are sound/eyeline
		# markers, not rival copies of the demoness.
		var face := Marker3D.new()
		face.name = "CurtainGaze"
		face.position = mouth
		face.rotation.y = yaw
		left.extra_cull_margin = .45
		right.extra_cull_margin = .45
		face.hide()
		add_child(face,true)
		_faces.append(face)
		_face_lips[face] = [left,right]
		_face_backings[face] = backing
	_slit_face = _faces[0]
	_peek_card = Demoness.curtain_card()
	_peek_card.hide()
	add_child(_peek_card)

	# Keep the rim light and passing figure physically behind the west seam.
	_cloth_strip("WestSlitLeft",Vector3(-5.40,0,-.66),PI*.5,.90,4.6)
	_west_lip = _cloth_strip("WestSlitRight",Vector3(-5.40,0,.64),PI*.5,.91,6.1)
	_west_backing = _seam_dark(Vector3(-5.61,2.60,-.024),PI*.5,.76,5.20)
	_shadow_anchor = Marker3D.new()
	_shadow_anchor.name = "WestCurtainVoice"
	_shadow_anchor.position = WEST_SLIT
	add_child(_shadow_anchor)
	_slit_shadow = Sprite3D.new()
	_slit_shadow.name = "FigureBehindCurtain"
	_slit_shadow.position = Vector3(-5.50,1.09,-.91)
	_slit_shadow.rotation.y = PI*.5
	_slit_shadow.pixel_size = 1.74 / float(Demoness.CURTAIN_SILHOUETTE.get_height())
	_slit_shadow.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_slit_shadow.texture = Demoness.CURTAIN_SILHOUETTE
	_slit_shadow.set_meta(&"character_id", Demoness.ID)
	preload("res://addons/sprite_rig/live/cutout.gd").attach(_slit_shadow, .48, Demoness.plate_profile(false))
	_slit_shadow.modulate = Color(.27,.20,.22,.92)
	_slit_shadow.hide()
	add_child(_slit_shadow)

func _cloth_strip(label: String, at: Vector3, yaw: float, width: float, folds: float) -> MeshInstance3D:
	var c := Drapes.new() as MeshInstance3D
	c.name = label
	c.position = at
	c.rotation.y = yaw
	c.set("span", width)
	c.set("fold_phase", folds)
	c.set("articulated_seam", label.begins_with("FaceSlit"))
	c.material_override = CurtainSurface
	add_child(c,true)
	return c


func _seam_dark(at: Vector3, yaw: float, width: float, height: float) -> StandardMaterial3D:
	var panel := MeshInstance3D.new()
	panel.name = "UnlitClothOverlap"
	var quad := QuadMesh.new()
	quad.size = Vector2(width,height)
	panel.mesh = quad
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color("#0a0307")
	panel.material_override = mat
	panel.position = at
	panel.rotation.y = yaw
	add_child(panel,true)
	return mat


func _process(delta: float) -> void:
	_clock += delta
	if _closing:
		return
	if _intro_started and _intro_readable < INTRO_READ_TIME and _player.has_active_hint():
		var intro: Label = _player.hint_label
		if intro.visible and intro.visible_ratio >= 1.:
			_intro_readable += delta
	# Slow cloth breath moves along its own normal without changing the weave
	# or the existing backing geometry.
	for i in range(_curtains.size()):
		_curtains[i].rotation.x = .0035*sin(_clock*.58+i*1.65)
	$StrobeLight.light_energy = 1.24 + .10*sin(_clock*.89)
	if _angel.visible:
		var speaking: bool = _angel_speaking and _player.hint_label.visible_characters < _player.hint_label.get_total_character_count()
		_angel.set_mouth_open(.45+.43*sin(_clock*24.) if speaking else 0.)


func _physics_process(delta: float) -> void:
	if _seat_exception and _player.can_move and _clear_of_chair():
		_ignore_only_hero_chair(false)
	if stage == Stage.SECOND_RING:
		_decision_elapsed += delta
		second_ring_count = mini(RING_LIMIT,floori((_decision_elapsed+.0001)/RING_SECONDS))
		if second_ring_count == RING_LIMIT:
			stage = Stage.IGNORE
			_ignore_call.call_deferred()
	if stage == Stage.TURN:
		_update_turn(delta)
	if stage in [Stage.FIRST_RING,Stage.CHAIR,Stage.SECOND_RING] and not _passing and _player.can_move:
		var p: Vector3 = _player.global_position
		var v: Vector3 = _player.velocity
		if absf(p.z-PORTAL_Z) < .54 and absf(p.x) > 5.22 and p.x*v.x > 1.:
			_passing = true
			_cross_curtain.call_deferred(signf(p.x))


func _cross_curtain(side: float) -> void:
	_room_cue(_player,Cloth,-15.,3.)
	await _cover(.96,.16)
	if not _player.can_move:
		_passing = false
		await _cover(0.,.16)
		return
	_player.global_position = Vector3(-side*5.10,.018,PORTAL_Z)
	_player.rotation.y = -side*PI*.5
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()
	portal_passes += 1
	await _cover(0.,.27)
	_passing = false


func _cover(alpha: float, seconds: float) -> void:
	var t := create_tween().set_trans(Tween.TRANS_SINE)
	t.tween_property(_curtain_cover,"color:a",alpha,seconds)
	await t.finished


func interaction_prompt(kind: String) -> String:
	if _passing:
		return ""
	if kind == "phone" and stage in [Stage.FIRST_RING,Stage.SECOND_RING] \
			and _head.global_position.distance_to(phone.receiver.global_position) < 2.30:
		return "[E] Снять трубку"
	if kind == "chair" and stage == Stage.CHAIR:
		# Front, left diagonal or right diagonal; the rear/arms aren't an
		# entrance. The normal Player ray must already hit the fixture.
		var here := chair_target.to_local(_player.global_position)
		if absf(here.x) < 1.11 and here.z >= .34 and here.z < 1.39 and absf(here.y) < .10:
			return "[E] Сесть"
	return ""


func use_fixture(kind: String) -> void:
	if interaction_prompt(kind).is_empty():
		return
	_player.lock_interact_until_released()
	if kind == "chair":
		stage = Stage.SEATING
		_take_seat.call_deferred()
	elif stage == Stage.FIRST_RING:
		stage = Stage.FAMILY_CALL
		_first_call.call_deferred()
	elif stage == Stage.SECOND_RING:
		stage = Stage.STRANGER_CALL
		_second_call.call_deferred()


func _controls(move: bool, look: bool, interaction: bool, visible_cursor := false) -> void:
	_player.can_move = move
	_player.set_look_enabled(look)
	_player.set_interaction_hidden(not interaction)
	_player.crosshair.visible = interaction and TapePreferences.aim
	if not move:
		_player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if visible_cursor else Input.MOUSE_MODE_CAPTURED


func _delay(seconds: float) -> void:
	await get_tree().create_timer(seconds,false,true).timeout


func _look_reaches(target: Vector3, cone: float) -> bool:
	var eye := _head.global_position
	if (-_head.global_basis.z).dot((target-eye).normalized()) < cone:
		return false
	var actor := _player as CharacterBody3D
	var query := PhysicsRayQueryParameters3D.create(eye,target,1,[actor.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _lift() -> void:
	_controls(false,true,false)
	_fade_out(_phone_audio,.09)
	_room_cue(phone,Click,-7.5,4.)
	# Only the prop moves. The capsule and player's look stay where the
	# ordinary raycast accepted E, even on the far side of the table.
	await phone.lift_to(_head,_handset_hold)


func _rest_receiver() -> void:
	phone.receiver.reparent(phone,true)
	await phone.put_down()
	_room_cue(phone,Click,-12.,4.,.9)


func _at_foot_height(marker: Marker3D) -> Vector3:
	var result := marker.global_position
	result.y = _player.global_position.y
	return result


func _seat_leg(goal: Vector3, seconds: float, eye_height: float, face_angel: bool) -> bool:
	var actor := _player as CharacterBody3D
	var from := actor.global_position
	var from_eye := _head.position.y
	var from_yaw := actor.rotation.y
	var from_pitch := _head.rotation.x
	var offset := _angel_voice.global_position - (goal + Vector3.UP*eye_height)
	var end_yaw := atan2(-offset.x,-offset.z)
	var end_pitch := atan2(offset.y,Vector2(offset.x,offset.z).length())
	var motion := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	motion.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	motion.tween_method(func(t: float):
		# Move the real capsule through physical sweeps rather than teleporting
		# or animating an independent camera. All other fixtures stay solid.
		var step := from.lerp(goal,t)-actor.global_position
		if step.length_squared() > .00000004:
			actor.move_and_collide(step,false,.001)
		_head.position.y = lerpf(from_eye,eye_height,t)
		if face_angel:
			actor.rotation.y = lerp_angle(from_yaw,end_yaw,t)
			_head.rotation.x = lerpf(from_pitch,end_pitch,t)
	,0.,1.,seconds)
	await motion.finished
	return actor.global_position.distance_to(goal) < .016


func _ignore_only_hero_chair(ignore: bool) -> void:
	if ignore == _seat_exception:
		return
	if ignore:
		_player.add_collision_exception_with(chair_target)
	else:
		_player.remove_collision_exception_with(chair_target)
	_seat_exception = ignore


func _clear_of_chair() -> bool:
	# Chair half-extents plus standing player radius and a small margin.
	var here := chair_target.to_local(_player.global_position)
	return absf(here.x) > .75 or absf(here.z) > .72


func _leave_seat() -> void:
	# The reserve apron remains empty while this menu owns all movement.
	# Restore normal chair collision only after clearing the box and capsule.
	var apron := _at_foot_height(_seat_apron)
	if not await _seat_leg(apron,.54,STANDING_EYE,false):
		await _seat_leg(apron,.32,STANDING_EYE,false)
	# If a later level edit obstructs the apron, never re-enable a collider
	# around the avatar. Let them stand up and step free around the arm.
	if _clear_of_chair():
		_ignore_only_hero_chair(false)
	_player.lock_interact_until_released()


func _line(line: Array) -> void:
	_angel_speaking = line[0] == Copy.ANGEL
	await say_manual(line[1],line[0])
	_angel_speaking = false


func _lines(lines: Array) -> void:
	for line in lines:
		await _line(line)


func _first_call() -> void:
	_ensure_intro()
	await _lift()
	_play(_band_audio,Line,-20.,true)
	await _delay(.40)
	_play(_family_audio,Apartment,-45.,true)
	var reception := create_tween().set_parallel(true)
	reception.tween_property(_room_audio,"volume_db",-30.,1.20)
	reception.tween_property(_band_audio,"volume_db",-34.,1.45)
	reception.tween_property(_family_audio,"volume_db",-4.,1.55)
	await reception.finished
	await _leave_intro_room_to_read()
	for i in range(Copy.FAMILY.size()):
		if i == 6:
			await _delay(.56)
		await _line(Copy.FAMILY[i])
	_fade_out(_family_audio,.26)
	await _fade_out(_band_audio,.13)
	_room_cue(phone.receiver,Click,-8.,3.,1.15)
	_play(_band_audio,Busy,-11.5,true)
	await _delay(.86)
	await _lines(Copy.DISCONNECTED)
	stage = Stage.ANGEL_REVEAL
	_angel.show()
	_angel.set_arrival(1.)
	_angel_lighting.show()
	_fade_out(_band_audio,.24)
	_room_cue(_angel_voice,Arrival,-21.,8.)
	# Her voice sits at the actual chair. Let the player notice or turn
	# during the line, not after the camera has already shown them the answer.
	await _line(Copy.BEHIND)
	await _rest_receiver()
	create_tween().tween_property(_room_audio,"volume_db",-23.,.9)
	_controls(true,true,false)
	var elapsed := 0.
	var visible_time := 0.
	while elapsed < 3.4 and visible_time < .30:
		await get_tree().physics_frame
		var tick := get_physics_process_delta_time()
		elapsed += tick
		if _look_reaches(_angel_voice.global_position,.84):
			visible_time += tick
		else:
			visible_time = 0.
		if elapsed >= 1.3 and elapsed < 1.3 + tick and visible_time == 0.:
			_room_cue(_angel_voice,Cloth,-18.,8.)
	# If they still choose not to look, the conversation continues off-screen.
	await _lines(Copy.ARRIVAL)
	_invite()
	stage = Stage.CHAIR
	_player.lock_interact_until_released()
	_controls(true,true,true)

func _invite() -> void:
	var t := create_tween().set_trans(Tween.TRANS_SINE)
	t.tween_property(_angel,"rotation:z",-.063,.35)
	t.tween_property(_angel,"rotation:z",.0,.48)


func _take_seat() -> void:
	_controls(false,false,false)
	var local := chair_target.to_local(_player.global_position)
	var apron := _at_foot_height(_seat_apron)
	# Back out in the same outside lane if we approached near an arm. Align
	# ahead of the apron first; the diagonal won't clip the table or arm.
	var outer := chair_target.to_global(Vector3(local.x,local.y,maxf(local.z,_seat_apron.position.z)))
	if _player.global_position.distance_to(outer) > .03:
		if not await _seat_leg(outer,.21,STANDING_EYE,false):
			_cancel_seat()
			return
	if _player.global_position.distance_to(apron) > .03:
		if not await _seat_leg(apron,.31,STANDING_EYE,false):
			_cancel_seat()
			return
	_ignore_only_hero_chair(true)
	_room_cue(chair_target,SeatCreak,-13.,4.)
	if not await _seat_leg(_at_foot_height(_seat_center),.63,SEAT_EYE,true):
		await _leave_seat()
		_cancel_seat()
		return
	_show_topics()


func _cancel_seat() -> void:
	stage = Stage.CHAIR
	_player.lock_interact_until_released()
	_controls(true,true,true)


func _show_topics() -> void:
	stage = Stage.QUESTION_MENU
	_controls(false,false,false,true)
	for child in _choice_panel.get_children():
		_choice_panel.remove_child(child)
		child.queue_free()
	_question_buttons.clear()
	var lower := MarginContainer.new()
	lower.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lower.anchor_left = .19
	lower.anchor_right = .79
	lower.anchor_top = .94
	lower.anchor_bottom = .94
	lower.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_choice_panel.add_child(lower)
	var list := VBoxContainer.new()
	list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	list.add_theme_constant_override("separation",1)
	lower.add_child(list)
	var order: Array[Control] = []
	for key in Copy.TOPICS:
		if not asked_topics.has(key):
			order.append(_make_topic(list,key,Copy.TOPICS[key][0]))
	order.append(_make_topic(list,"continue",warning_option(GameState.day1_routine)))
	UI.vertical_navigation(order)
	_choice_panel.show()
	order[0].grab_focus()


func _make_topic(parent: VBoxContainer,key: String,label: String) -> Button:
	var button := Button.new()
	button.name = key.capitalize().replace(" ","")
	parent.add_child(button)
	UI.choice_button(button,label,0.,true)
	_question_buttons[key] = button
	button.pressed.connect(_choose_topic.bind(key))
	return button


func _choose_topic(key: String) -> void:
	if stage != Stage.QUESTION_MENU:
		return
	_choice_panel.hide()
	stage = Stage.TOPIC
	_controls(false,false,false)
	if key == "continue":
		_warning.call_deferred()
	elif Copy.TOPICS.has(key) and not asked_topics.has(key):
		asked_topics[key] = true
		_speak_topic.call_deferred(key)


func _angel_react(rotation: Vector3, lean: Vector3, duration: float) -> void:
	if _angel_pose and _angel_pose.is_running():
		_angel_pose.kill()
	_angel_pose = create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_angel_pose.tween_property(_angel,"rotation",rotation,duration)
	_angel_pose.tween_property(_angel,"position",Vector3(.039,.012,.559)+lean,duration)


func _speak_topic(key: String) -> void:
	if key == "why":
		_angel.relax_to_cheek()
	if key in ["body","search"]:
		# Don't use a faked mouth/expression frame; the original hand-to-cheek
		# rig has a real joint shift. Her shoulders turn and close in afterward.
		_angel.relax_to_cheek()
		_angel_react(Vector3(-.09,.10,.087),Vector3(-.042,.0,.041),.42)
	for word in Copy.TOPICS[key][1]:
		if key == "search" and word[1] == "Я не знаю.":
			_angel_react(Vector3(-.32,-.19,-.079),Vector3(.039,-.011,-.055),.50)
			await _delay(.52)
		await _line(word)
	if key in ["body","search"]:
		_angel_react(Vector3(-.20,0.,0.),Vector3.ZERO,.45)
	_show_topics()


static func sighting(flags: Dictionary) -> Sighting:
	# These keys require actual visibility in their source beat. A completed
	# investigation, a closed curtain, and any generic task do not count.
	var day_seen := bool(flags.get("woman_kitchen_seen",false)) or bool(flags.get("woman_forest_seen",false)) \
			or bool(flags.get("woman_yard_seen",false))
	var night_seen := bool(flags.get("woman_bedroom_distant_seen",false)) or bool(flags.get("woman_bedroom_seen",false))
	if day_seen:
		return Sighting.BOTH if night_seen else Sighting.DAY
	return Sighting.NIGHT if night_seen else Sighting.NONE


static func warning_option(flags: Dictionary) -> String:
	match sighting(flags):
		Sighting.BOTH: return Copy.CONTINUE_TOPIC
		Sighting.DAY: return Copy.WARN_DAY
		Sighting.NIGHT: return Copy.WARN_BED
	return Copy.CONTINUE_NEUTRAL


static func warning_lines(flags: Dictionary) -> Array:
	match sighting(flags):
		Sighting.BOTH: return [[Copy.HERO,Copy.CONTINUE_TOPIC],[Copy.HERO,Copy.WARN_DAY_AND_BED]]+Copy.WARNING
		Sighting.DAY: return [[Copy.HERO,Copy.WARN_DAY]]+Copy.WARNING
		Sighting.NIGHT: return [[Copy.HERO,Copy.WARN_BED]]+Copy.WARNING_NIGHT_START+Copy.WARNING.slice(4)
	return Copy.WARNING_UNSEEN


func _warning() -> void:
	stage = Stage.WARNING
	_angel.relax_to_cheek()
	_angel.set_mouth_open(0.)
	_angel_react(Vector3(-.09,.13,.073),Vector3(-.037,.0,.038),.48)
	for row in warning_lines(GameState.day1_routine):
		if row[0] == Copy.ANGEL and row[1].contains("ничего ей не обещай"):
			_angel_react(Vector3(-.23,-.24,-.086),Vector3(.033,-.008,.02),.47)
			await _delay(.48)
		await _line(row)
	await _fade_out(_room_audio,.52)
	await _delay(.38)
	_play(_phone_audio,Ring,-5.)
	await _delay(.20)
	for i in range(Copy.DONT_ANSWER.size()):
		if i == 3:
			await _delay(.55)
		await _line(Copy.DONT_ANSWER[i])
	await _leave_seat()
	await _fade_out(_phone_audio,.10)
	# Five complete repeating 2.40s cycles, counted only once control returns.
	# Holding the final caption's E cannot become an answer at the fixture.
	_decision_elapsed = 0.
	second_ring_count = 0
	_player.lock_interact_until_released()
	stage = Stage.SECOND_RING
	_controls(true,true,true)
	_play(_phone_audio,Ring,-4.7,true)


func _second_call() -> void:
	_answered = true
	await _lift()
	_play(_band_audio,Line,-31.,true)
	_play(_answer_audio,Breath,-1.)
	await _delay(1.02)
	await _line(Copy.STRANGER[0])
	await _fade_out(_answer_audio,.13)
	_play(_answer_audio,Chuckle,-3.5)
	await _delay(.88)
	await _line(Copy.STRANGER[1])
	await _fade_out(_answer_audio,.13)
	_play(_answer_audio,Laugh,-.8)
	await _delay(.71)

	# Arm the detector before the very first printed glyph. The post-caption
	# timer is a separate beat and never consumes the player's reading time.
	_turn_start_yaw = _player.rotation.y
	_slit_face = _faces[0]
	var gaze := -_head.global_basis.z
	for face in _faces:
		if gaze.dot((_head.global_position.direction_to(face.global_position))) \
				< gaze.dot(_head.global_position.direction_to(_slit_face.global_position)):
			_slit_face = face
	_turn_elapsed = 0.
	_turn_caption_closed = false
	_face_beat_done = false
	stage = Stage.TURN
	_room_cue(_slit_face,Cloth,-20.,13.,.82)
	var turn: Array = Copy.STRANGER[2]
	_player.show_manual_caption(turn[1],turn[0])
	await _player.wait_for_manual_caption()
	_turn_caption_closed = true


func _update_turn(delta: float) -> void:
	if not face_seen:
		var yaw := absf(angle_difference(_turn_start_yaw,_player.rotation.y))
		if yaw >= deg_to_rad(24.) and _look_reaches(_slit_face.global_position,.92):
			face_seen = true
			_face_after_turn.call_deferred()
	if not _turn_caption_closed:
		return
	if face_seen:
		if _face_beat_done:
			stage = Stage.DEPARTURE
			_end_dream.call_deferred(true,true)
	else:
		_turn_elapsed += delta
		if _turn_elapsed >= LOOK_WINDOW:
			stage = Stage.DEPARTURE
			_end_dream.call_deferred(true,false)


func _face_after_turn() -> void:
	var socket := _slit_face
	var backing := _face_backings[socket] as StandardMaterial3D
	# Follow the cloth edge with the near eye first. There is only one portrait
	# with a torso and head, and it never gets in front of either curtain lip.
	socket.show()
	_peek_card.show()
	var tucked := Vector4(-.146, -.036, -.375, .21)
	var eye_at := Vector4(-.035, -.005, -.157, .08)
	var lean_at := Vector4(-.014, -.020, -.133, -.06)
	var grin_at := Vector4(-.009, -.012, -.115, -.09)
	var one_eye := Vector2(.028,.046)
	var glimpse := Vector2(.076,.166)
	_place_peek(tucked, socket)
	_set_peek_lips(Vector2.ZERO, socket)
	_peek_expression(0.,.055)
	_seam_beat = Seam.EYE
	_room_cue(socket,Cloth,-14.,12.,.88)
	_fade_out(_answer_audio,.40)
	_fade_out(_band_audio,.22)
	var eye := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	eye.tween_method(_set_peek_lips.bind(socket),Vector2.ZERO,one_eye,.18)
	eye.tween_method(_place_peek.bind(socket),tucked,eye_at,.19)
	await eye.finished
	await _delay(.22)

	_seam_beat = Seam.OPEN
	var split := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	split.tween_method(_set_peek_lips.bind(socket),one_eye,glimpse,.26)
	split.tween_method(_place_peek.bind(socket),eye_at,lean_at,.26)
	split.tween_property(backing,"albedo_color",SLIT_OPEN,.26)
	await split.finished
	await _delay(.11)

	_seam_beat = Seam.GRIN
	var grin := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	grin.tween_method(_place_peek.bind(socket),lean_at,grin_at,.29)
	grin.tween_method(_peek_grin,0.,1.,.29)
	await grin.finished
	await _delay(.27)

	_seam_beat = Seam.SLAM
	_room_cue(socket,Cloth,-8.,12.,.71)
	var slam := create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	slam.tween_method(_place_peek.bind(socket),grin_at,tucked,.145).set_ease(Tween.EASE_OUT)
	slam.tween_method(_set_peek_lips.bind(socket),glimpse,Vector2.ZERO,.119).set_delay(.028)
	slam.tween_property(backing,"albedo_color",SLIT_CLOSED,.145)
	await slam.finished
	_peek_card.hide()
	socket.hide()
	_seam_black.show()
	_seam_beat = Seam.DARK
	_face_beat_done = true


func _place_peek(pose: Vector4, socket: Marker3D) -> void:
	_peek_card.position = socket.position + socket.basis * Vector3(pose.x,pose.y,pose.z)
	_peek_card.rotation = Vector3(0.,socket.rotation.y + pose.w,0.)


func _peek_expression(expression: float, head_roll: float) -> void:
	var art := _peek_card.material_override as ShaderMaterial
	art.set_shader_parameter("expression", expression)
	art.set_shader_parameter("head_roll", head_roll)


func _peek_grin(amount: float) -> void:
	_peek_expression(amount,lerpf(.055,-.192,amount))


func _set_peek_lips(opening: Vector2, socket: Marker3D) -> void:
	var lips: Array = _face_lips[socket]
	var side := signf(socket.basis.x.x)
	var left := lips[0] as MeshInstance3D
	var right := lips[1] as MeshInstance3D
	var left_gap := opening.x if side > 0 else opening.y
	var right_gap := opening.y if side > 0 else opening.x
	left.set_instance_shader_parameter(&"peek_seam",Vector4(-side*left_gap,1.2,left_gap*.34,1.72))
	right.set_instance_shader_parameter(&"peek_seam",Vector4(side*right_gap,1.2,right_gap*.34,1.75))


func _ignore_call() -> void:
	_fade_out(_phone_audio,.09)
	_answered = false
	_controls(true,true,false)
	await _delay(.45)
	_room_cue(_shadow_anchor,Cloth,-13.,16.,.82)
	var elapsed := 0.
	var watched := 0.
	while elapsed < 3.2:
		await get_tree().physics_frame
		var tick := get_physics_process_delta_time()
		elapsed += tick
		if _look_reaches(_shadow_anchor.global_position,.85):
			watched += tick
			if watched >= .16:
				await _shadow_passage()
				break
		else:
			watched = 0.
	# Off-axis players can follow the cloth cue or miss her altogether.
	# Either way the Angel speaks from her chair; there is no camera snap.
	_room_cue(_angel_voice,Cloth,-19.,12.,.93)
	await _lines(Copy.WAKE)
	await _end_dream(false,false)


func _shadow_passage() -> void:
	var lip_home := _west_lip.position.z
	var rim := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	rim.tween_property(_west_lip,"position:z",lip_home+.16,.30)
	rim.tween_property(_west_backing,"albedo_color",Color("#5b2834"),.33)
	await rim.finished
	_slit_shadow.show()
	silhouette_played = true
	_room_cue(_shadow_anchor,Cloth,-17.,11.,.88)
	var passage := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	passage.tween_property(_slit_shadow,"position:z",.02,.59)
	passage.tween_interval(.32)
	passage.tween_property(_slit_shadow,"position:z",.96,.58)
	await passage.finished
	_slit_shadow.hide()
	var close := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	close.tween_property(_west_lip,"position:z",lip_home,.32)
	close.tween_property(_west_backing,"albedo_color",Color("#0a0307"),.32)
	await close.finished


func _end_dream(answered: bool, saw_face: bool) -> void:
	if _closing:
		return
	_closing = true
	_answered = answered
	stage = Stage.DEPARTURE
	SceneHandoff.prepare(CHURCH_SCENE)
	_controls(false,false,false)
	_player.clear_temp_hint()
	if answered:
		# The cut for seeing her stays sharp; its audio edge is short but
		# not a waveform jump. The no-look cut is held and fades in place.
		var cut := .12 if saw_face else .31
		for sound in [_answer_audio,_band_audio,_room_audio]:
			_fade_out(sound,cut)
		await _cover(1.,cut)
		await _delay(.53 if saw_face else .66)
	else:
		await _fall()
	await _depart()

func _fall() -> void:
	for item in [$ReturnHemRake,$LinenRake,$CoolFloorBounce,$StrobeLight,_key,_angel_lighting,_angel]:
		_fall_reveals[item] = item.visible
		item.hide()
	var env: WorldEnvironment = $WorldEnvironment
	_room_environment = env.environment
	env.environment = env.environment.duplicate()
	env.environment.ambient_light_energy = .0
	env.environment.fog_enabled = false
	var fall := Camera3D.new()
	_fall_camera = fall
	fall.name = "DropCamera"
	fall.fov = _game_camera.fov
	add_child(fall)
	fall.global_transform = _head.global_transform
	fall.make_current()
	_drop_streaks.show()
	var wind := _tail(Drop,-10.,.78)
	var t := create_tween().set_parallel(true)
	var mat := _drop_streaks.material as ShaderMaterial
	t.tween_property(fall,"position:y",-5.50,.91).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(fall,"rotation:z",.18,.84)
	t.tween_property(fall,"rotation:x",minf(fall.rotation.x-.39,-.30),.82)
	t.tween_method(func(value: float): mat.set_shader_parameter("intensity",value),0.,.78,.28)
	t.tween_method(func(value: float): mat.set_shader_parameter("progress",value),0.,1.,.91)
	t.tween_property(_curtain_cover,"color:a",1.,.67)
	await t.finished
	_drop_streaks.hide()
	# Laughter begins in complete darkness, under the receding fall.
	# Let the source's decay finish before freeing the room on handoff.
	_fade_out(wind,.48)
	var laugh := _tail(DarkLaugh,-14.,.97)
	var end := DarkLaugh.get_length()/laugh.pitch_scale
	await _delay(maxf(.12,end-.34))
	await _fade_out(laugh,.29)


func _unhandled_input(event: InputEvent) -> void:
	if not _departure_retry_ready or _departing or event.is_echo() or not event.is_action_pressed(&"interact"):
		return
	get_viewport().set_input_as_handled()
	_departure_retry_ready = false
	_depart.call_deferred()


func _commit_departure() -> void:
	var scored := not GameState.day1_routine.has(RESULT_KEY)
	if scored:
		GameState.day1_routine[RESULT_KEY] = _answered
		GameState.temptation += int(_answered)
		GameState.faith += int(not _answered)
	if GameState.day == 1 and GameState.phase == GameState.Phase.NIGHT:
		# Publish the new day and the phone outcome together to observers.
		GameState.advance_phase()
	elif scored:
		GameState.state_changed.emit()


func _request_departure() -> Error:
	return await SceneHandoff.go(CHURCH_SCENE, SceneHandoff.MORNING, _commit_departure, true)


func _depart() -> void:
	if _departing:
		return
	_departing = true
	_departure_retry_ready = false
	_player.set_dream_objective("")
	_controls(false, false, false)
	if _curtain_cover.color.a < 1.0:
		await _cover(1., .22)
	for attempt in DEPARTURE_TRIES:
		var result := await _request_departure()
		if result == OK or not is_inside_tree() or get_tree().current_scene != self:
			return
		if result != ERR_BUSY or attempt == DEPARTURE_TRIES - 1:
			break
		# Only another in-flight cover is automatically retried; a broken
		# destination must return control and wait for an explicit new try.
		await _delay(.4)
	_departing = false
	if _room_environment != null:
		$WorldEnvironment.environment = _room_environment
		_room_environment = null
	for item in _fall_reveals:
		if is_instance_valid(item):
			item.visible = _fall_reveals[item]
	_fall_reveals.clear()
	if is_instance_valid(_fall_camera):
		_game_camera.make_current()
		_fall_camera.queue_free()
		_fall_camera = null
	_seam_black.hide()
	await _cover(0., .22)
	_controls(false, true, false)
	_player.lock_interact_until_released()
	_player.set_dream_objective(DEPARTURE_RETRY_GOAL)
	_departure_retry_ready = true
