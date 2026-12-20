extends "res://scenes/dreams/dream_base.gd"
## Сон 1 keeps its original red room and internal dream_2.tscn route.
## Both real telephone interactions converge only at the verified scene handoff.
const Copy := preload("res://data/dialogues/dream_2_phone_lines.gd")
const UI := preload("res://scenes/ui/tape_ui.gd")
const Phone := preload("res://scenes/dreams/dream_2_phone.gd")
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
const FaceArt := preload("res://assets/characters/demon_girl/reference.png")
const WomanShape := preload("res://assets/characters/demon/base.png")
const Drapes := preload("res://scenes/dreams/red_room_curtain.gd")
const CurtainSurface := preload("res://assets/materials/finish_library/red_room_cloth.tres")
const SeatedAngel := preload("res://scenes/characters/angelessa/angelessa_3d.gd")

const RING_SECONDS := 2.40
const RING_LIMIT := 5
const STARTED_KEY := "dream1_ring_started_msec"
const RESULT_KEY := "dream1_phone_answered"
const PORTAL_Z := 2.64
const BEHIND_FACE := Vector3(.66, 1.61, 7.13)
const SEAT_EYE := 1.17

enum Stage { FIRST_RING, FAMILY_CALL, ANGEL_REVEAL, CHAIR, QUESTION_MENU, TOPIC, WARNING,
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
var _turn_start := Vector3.ZERO
var _angel_speaking := false
var _clock := 0.
var _passing := false
var _curtains: Array[MeshInstance3D] = []
var _slit_face: Sprite3D
var _slit_shadow: Sprite3D
var _game_camera: Camera3D
var _head: Node3D
var _ring_started_msec := 0
var _closing := false
var _answered := false

@onready var phone: Phone = $TableSet/Phone
@onready var phone_target: StaticBody3D = $TableSet/PhoneInteract
@onready var chair_target: StaticBody3D = $HeroChair
@onready var _angel: SeatedAngel = $AngelChair/Angelessa
@onready var _angel_voice: Marker3D = $AngelChair/VoiceAnchor
@onready var _key: SpotLight3D = $TableSet/PhonePractical
@onready var _angel_key: OmniLight3D = $AngelChair/AngelFill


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
	_angel_key.hide()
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
	if is_inside_tree() and stage == Stage.FIRST_RING:
		say(Copy.INTRO,3.6)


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


func _room_cue(parent: Node3D, sample: AudioStream, level: float, reach := 8., shift := 1.) -> void:
	var cue := _emitter("Foley",parent,Vector3.ZERO,1.5,reach,level)
	cue.stream = sample
	cue.pitch_scale = shift
	cue.finished.connect(cue.queue_free,CONNECT_ONE_SHOT)
	cue.play()


func _prepare_ui() -> void:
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

	_cloth_strip("ReturnSlitLeft",Vector3(BEHIND_FACE.x-.45,0,7.08),PI,.78,.41)
	_cloth_strip("ReturnSlitRight",Vector3(BEHIND_FACE.x+.44,0,7.08),PI,.77,2.21)
	_seam_dark(Vector3(BEHIND_FACE.x,2.60,7.52),PI,.29,5.20)
	# Read only fragments of the same established woman. No named reveal.
	_slit_face = Sprite3D.new()
	_slit_face.name = "FaceBetweenCurtains"
	_slit_face.position = BEHIND_FACE
	_slit_face.rotation.y = PI
	_slit_face.pixel_size = .0027
	_slit_face.shaded = false
	_slit_face.texture = FaceArt
	_slit_face.region_enabled = true
	_slit_face.region_rect = Rect2(146,48,104,116)
	_slit_face.modulate = Color(.41,.30,.32,.0)
	_slit_face.hide()
	add_child(_slit_face)

	# The wider opening is across from the protagonist's chair, in the same
	# eyeline as Angelessa. The front cloth occludes most of the silhouette.
	_cloth_strip("WestSlitLeft",Vector3(-5.45,0,-.60),PI*.5,.78,4.6)
	_cloth_strip("WestSlitRight",Vector3(-5.45,0,.55),PI*.5,.78,6.1)
	_seam_dark(Vector3(-5.58,2.60,-.024),PI*.5,.43,5.20)
	_slit_shadow = Sprite3D.new()
	_slit_shadow.name = "FigureBehindCurtain"
	_slit_shadow.position = Vector3(-5.50,.99,-.52)
	_slit_shadow.rotation.y = PI*.5
	_slit_shadow.pixel_size = .0201
	_slit_shadow.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_slit_shadow.texture = WomanShape
	_slit_shadow.modulate = Color(.25,.14,.18,.82)
	_slit_shadow.hide()
	add_child(_slit_shadow)


func _cloth_strip(label: String, at: Vector3, yaw: float, width: float, folds: float) -> void:
	var c := Drapes.new() as MeshInstance3D
	c.name = label
	c.position = at
	c.rotation.y = yaw
	c.set("span", width)
	c.set("fold_phase", folds)
	c.material_override = CurtainSurface
	add_child(c,true)


func _seam_dark(at: Vector3, yaw: float, width: float, height: float) -> void:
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


func _process(delta: float) -> void:
	_clock += delta
	if _closing:
		return
	# Slow cloth breath moves along its own normal without changing the weave
	# or the existing backing geometry.
	for i in range(_curtains.size()):
		_curtains[i].rotation.x = .0035*sin(_clock*.58+i*1.65)
	$StrobeLight.light_energy = 1.24 + .10*sin(_clock*.89)
	if _angel.visible:
		var speaking: bool = _angel_speaking and _player.hint_label.visible_characters < _player.hint_label.get_total_character_count()
		_angel.set_mouth_open(.45+.43*sin(_clock*24.) if speaking else 0.)


func _physics_process(delta: float) -> void:
	if stage == Stage.SECOND_RING:
		_decision_elapsed += delta
		second_ring_count = mini(RING_LIMIT,floori((_decision_elapsed+.0001)/RING_SECONDS))
		if second_ring_count == RING_LIMIT:
			stage = Stage.IGNORE
			_ignore_call.call_deferred()
	if stage == Stage.TURN:
		_turn_elapsed += delta
		var gaze := -_head.global_basis.z.normalized()
		var to_face := (_slit_face.global_position-_head.global_position).normalized()
		if not face_seen and gaze.dot(_turn_start) < .30 and gaze.dot(to_face) > .85:
			face_seen = true
			stage = Stage.STRANGER_CALL
			_face_after_turn.call_deferred()
		elif _turn_elapsed >= 4.4:
			stage = Stage.DEPARTURE
			_end_dream.call_deferred(true,false)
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
	if kind == "phone" and stage in [Stage.FIRST_RING,Stage.SECOND_RING] 			and _head.global_position.distance_to(phone.receiver.global_position) < 2.30:
		return "[E] Снять трубку"
	if kind == "chair" and stage == Stage.CHAIR 			and _head.global_position.distance_to(chair_target.global_position+Vector3.UP*.68) < 2.2:
		return "[E] Сесть"
	return ""


func use_fixture(kind: String) -> void:
	if interaction_prompt(kind).is_empty():
		return
	_player.lock_interact_until_released()
	if kind == "chair":
		stage = Stage.TOPIC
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


func _frame(foot: Vector3, eye: float, target: Vector3, time: float) -> void:
	var offset := target - (foot + Vector3.UP*eye)
	var yaw := atan2(-offset.x,-offset.z)
	var pitch := atan2(offset.y,Vector2(offset.x,offset.z).length())
	var t := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_property(_player,"global_position",foot,time)
	t.tween_property(_player,"rotation:y",_player.rotation.y+angle_difference(_player.rotation.y,yaw),time)
	t.tween_property(_head,"rotation:x",pitch,time)
	t.tween_property(_head,"position:y",eye,time)
	await t.finished


func _look_to(target: Vector3,seconds: float) -> void:
	await _frame(_player.global_position,_head.position.y,target,seconds)


func _lift(first: bool) -> void:
	_controls(false,false,false)
	_player.clear_temp_hint()
	_phone_audio.stop()
	var at := phone.global_position+Vector3(0,.145,0)
	if first:
		await _frame(Vector3(-.68,.012,.62),1.61,at,.53)
	else:
		await _frame(Vector3(.40,.012,.99),1.60,at,.48)
	_room_cue(phone,Click,-7.5,4.)
	# Head-relative receiver is held by the side of the frame, not attached
	# to a static sound on the table. It follows a later free player turn.
	var in_hand := Transform3D(Basis.from_euler(Vector3(-.35,.05,-1.13)),Vector3(.42,-.28,-.42))
	await phone.ease_receiver_to(_head.global_transform * in_hand,.32)
	phone.receiver.reparent(_head,true)
	# Raise the listening posture a little without snapping the frame.
	var level := phone.global_position + Vector3.UP*.38
	await _look_to(level,.34)


func _rest_receiver() -> void:
	phone.receiver.reparent(phone,true)
	await phone.put_down()
	_room_cue(phone,Click,-12.,4.,.9)


func _line(line: Array) -> void:
	_angel_speaking = line[0] == Copy.ANGEL
	await say_manual(line[1],line[0])
	_angel_speaking = false


func _lines(lines: Array) -> void:
	for line in lines:
		await _line(line)


func _first_call() -> void:
	await _lift(true)
	_play(_band_audio,Line,-20.,true)
	await _delay(.40)
	_play(_family_audio,Apartment,-45.,true)
	var reception := create_tween().set_parallel(true)
	reception.tween_property(_room_audio,"volume_db",-30.,1.20)
	reception.tween_property(_band_audio,"volume_db",-34.,1.45)
	reception.tween_property(_family_audio,"volume_db",-4.,1.55)
	await reception.finished
	for i in range(Copy.FAMILY.size()):
		if i == 6:
			await _delay(.56)
		await _line(Copy.FAMILY[i])
	_family_audio.stop()
	_room_cue(phone.receiver,Click,-8.,3.,1.15)
	_play(_band_audio,Busy,-11.5,true)
	await _delay(.86)
	await _lines(Copy.DISCONNECTED)
	_band_audio.stop()
	stage = Stage.ANGEL_REVEAL
	_angel.show()
	_angel.set_arrival(1.)
	_angel_key.show()
	_room_cue(_angel_voice,Arrival,-23.,5.)
	# She speaks from the chair while the player is still facing the set.
	# Do not reveal her with a forced cut before the line.
	await _line(Copy.BEHIND)
	await _rest_receiver()
	create_tween().tween_property(_room_audio,"volume_db",-23.,.9)
	_controls(false,true,false)
	var elapsed := 0.
	while elapsed < 3.25:
		var aim := -_head.global_basis.z
		var toward := (_angel_voice.global_position-_head.global_position).normalized()
		if aim.dot(toward) > .73:
			break
		await _delay(.10)
		elapsed += .10
	_controls(false,false,false)
	await _look_to(_angel_voice.global_position,.63)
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
	var point := chair_target.global_position
	_room_cue(chair_target,SeatCreak,-13.,4.)
	await _frame(point+Vector3(-.29,.016,.09),1.48,_angel_voice.global_position,.34)
	await _frame(point+Vector3(-.02,.016,.05),SEAT_EYE,_angel_voice.global_position,.54)
	_show_topics()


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
	order.append(_make_topic(list,"continue",Copy.CONTINUE_TOPIC))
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


func _speak_topic(key: String) -> void:
	if key == "why":
		_angel.relax_to_cheek()
	for word in Copy.TOPICS[key][1]:
		if key == "search" and word[1] == "Я не знаю.":
			var shift := create_tween().set_trans(Tween.TRANS_SINE)
			shift.tween_property(_angel,"rotation:x",-.29,.46)
			await _delay(.52)
		await _line(word)
	if key == "search":
		create_tween().tween_property(_angel,"rotation:x",-.20,.45)
	_show_topics()


static func warning_detail(flags: Dictionary) -> String:
	var day_seen := bool(flags.get("woman_kitchen_seen",false)) or bool(flags.get("woman_yard_seen",false))
	if not day_seen:
		return Copy.WARN_BED
	return Copy.WARN_DAY_AND_BED if flags.get("woman_bedroom_seen",false) else Copy.WARN_DAY


func _warning() -> void:
	stage = Stage.WARNING
	await _line([Copy.HERO,Copy.CONTINUE_TOPIC])
	await _line([Copy.HERO,warning_detail(GameState.day1_routine)])
	_angel.set_mouth_open(0.)
	var serious := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	serious.tween_property(_angel,"rotation:z",.05,.49)
	serious.tween_property(_angel,"rotation:y",.19,.49)
	for i in range(Copy.WARNING.size()):
		if i == 4:
			create_tween().tween_property(_angel,"rotation:y",-.32,.46)
			await _delay(.50)
		await _line(Copy.WARNING[i])
	_room_audio.stop()
	await _delay(.64)
	_play(_phone_audio,Ring,-5.)
	await _delay(.20)
	for i in range(Copy.DONT_ANSWER.size()):
		if i == 3:
			await _delay(.55)
		await _line(Copy.DONT_ANSWER[i])
	var next := chair_target.global_position+Vector3(-.82,.014,.01)
	await _frame(next,1.70,phone.global_position+Vector3.UP*.14,.59)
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
	await _lift(false)
	_play(_band_audio,Line,-31.,true)
	_play(_answer_audio,Breath,-1.)
	await _delay(1.02)
	await _line(Copy.STRANGER[0])
	_play(_answer_audio,Chuckle,-3.5)
	await _delay(.34)
	await _delay(.54)
	await _line(Copy.STRANGER[1])
	_play(_answer_audio,Laugh,-.8)
	await _delay(.71)
	_turn_start = -_head.global_basis.z.normalized()
	_controls(false,true,false)
	await _line(Copy.STRANGER[2])
	stage = Stage.TURN
	_turn_elapsed = 0.


func _face_after_turn() -> void:
	_controls(false,false,false)
	_slit_face.show()
	_slit_face.modulate.a = .91
	_room_cue(_slit_face,Cloth,-15.,8.,.83)
	await _delay(.83)
	await _end_dream(true,true)


func _ignore_call() -> void:
	_phone_audio.stop()
	_answered = false
	_controls(false,false,false)
	await _delay(.64)
	_slit_shadow.show()
	silhouette_played = true
	var passage := create_tween().set_trans(Tween.TRANS_LINEAR)
	passage.tween_property(_slit_shadow,"position:z",.54,1.18)
	passage.tween_callback(_slit_shadow.hide)
	_room_cue(_slit_shadow,Cloth,-17.,7.)
	# Keep camera's existing eyeline on the room, then come back to her.
	if _head.global_position.distance_to(_angel_voice.global_position) > .50:
		await _look_to(_angel_voice.global_position,.55)
	await _lines(Copy.WAKE)
	await _end_dream(false,false)


func _end_dream(answered: bool, saw_face: bool) -> void:
	if _closing:
		return
	_closing = true
	_answered = answered
	stage = Stage.DEPARTURE
	_controls(false,false,false)
	_player.clear_temp_hint()
	for sound in [_phone_audio,_answer_audio,_band_audio,_family_audio,_room_audio]:
		sound.stop()
	if answered:
		# The no-turn branch also cuts in place: it does not force the camera
		# around or surface the face after the player refused.
		if saw_face:
			_slit_face.hide()
		_curtain_cover.color = Color.BLACK
		await _delay(.48)
	else:
		await _fall()
	await _depart()


func _fall() -> void:
	for lamp in [$ReturnHemRake,$LinenRake,$CoolFloorBounce,$StrobeLight,_key,_angel_key]:
		lamp.hide()
	var env: WorldEnvironment = $WorldEnvironment
	env.environment = env.environment.duplicate()
	env.environment.ambient_light_energy = .0
	env.environment.fog_enabled = false
	_angel.hide()
	var fall := Camera3D.new()
	fall.name = "DropCamera"
	fall.fov = _game_camera.fov
	add_child(fall)
	fall.global_transform = _head.global_transform
	fall.make_current()
	_drop_streaks.show()
	_room_cue(fall,Drop,-8.,4.,.78)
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
	_room_cue(fall,DarkLaugh,-14.,5.,.91)
	await _delay(1.05)


func _depart() -> void:
	var commit := func():
		if not GameState.day1_routine.has(RESULT_KEY):
			GameState.day1_routine[RESULT_KEY] = _answered
			GameState.apply_deltas(int(_answered),int(not _answered))
		# Only advance the originating night, never advance again if the
		# handoff is retried after its callback already ran.
		if GameState.day == 1 and GameState.phase == GameState.Phase.NIGHT:
			GameState.advance_phase()
	var result := await SceneHandoff.go(CHURCH_SCENE, SceneHandoff.MORNING,commit,true)
	if result != OK and is_inside_tree():
		# A competing cover may be finishing. Retry from opaque without
		# replaying ring, fall or score; the callback is idempotent.
		await _delay(.4)
		_depart.call_deferred()
