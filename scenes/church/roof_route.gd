extends Node3D

enum Stage { IDLE, MOUNT, REVEAL, CLIMB, DISMOUNT, DESCEND }

const UI := preload("res://scenes/ui/tape_ui.gd")
const StepMix := preload("res://scripts/player_step_mix.gd")
const BOARD_CREAK := preload("res://assets/audio/foley_b/roof_beam.ogg")
const RUNG_RISE := 1.42
const STEP_GAP := .18
const HOLD_DELAY := .42
const HOLD_STEP_GAP := .32
const STALL_CUE_TIME := 2.8
const LOOK_DOWN_TIME := .80
const LOOK_FORWARD := Vector3(0, 0.27, 1)
const LOOK_DOWN := Vector3(0, -0.28, 1)
const REVEAL_TIME := 1.58

@onready var player: CharacterBody3D = $"%Игрок"
@onready var bath_lantern: OmniLight3D = $"../Сруб/Фонарь"
@onready var beats = $"../../События двора"
@onready var foot: Marker3D = $ScaffoldFoot
@onready var ladder_line: Marker3D = $LadderLine
@onready var top: Marker3D = $ScaffoldRidge

var stage := Stage.IDLE
var reveal_seen := false
var _open := false
var _roof_reached := false
var _beam_was_occupied := false
var _original_lantern_energy := 0.0
var _lamp_target := -1.0
var _lamp_transition: Tween
var _start := Vector3.ZERO
var _entry_look := Vector3.FORWARD
var _crosshair_was_visible := false
var _time := 0.0
var _climb_time := 0.0
var _held := 0.0
var _hold_tick := 0.0
var _goal_y := 0.0
var _ladder_sound: AudioStreamPlayer3D
var _climb_prompt: Label
var _last_step := -10.0
var _stall_cue_at := -10.0
var _stall_cued := false
var _climb_started_at := 0.0


func _ready() -> void:
	_original_lantern_energy = bath_lantern.light_energy
	_ladder_sound = AudioStreamPlayer3D.new()
	_ladder_sound.stream = BOARD_CREAK
	_ladder_sound.volume_db = -13.0
	_ladder_sound.max_distance = 14.0
	add_child(_ladder_sound)
	var standard_prompt := player.get_node("CanvasLayer/PromptLabel") as Label
	_climb_prompt = Label.new()
	_climb_prompt.name = "LadderClimbPrompt"
	_climb_prompt.text = "[E] Жмите или удерживайте, чтобы подняться"
	UI.prompt(_climb_prompt, .72)
	_climb_prompt.hide()
	standard_prompt.get_parent().add_child(_climb_prompt)
	GameState.state_changed.connect(_sync)
	_sync()


func is_open() -> bool:
	return _open


func _sync() -> void:
	var open := GameState.roof_work_open()
	if open and not _open and player.is_node_ready() and not GameState.completed_repairs.has("fix_cross"):
		player.show_temp_hint("Темнеет. Крест шатается. Поднимусь по лестнице за храмом.", 5.0)
	_open = open
	set_physics_process(open)
	$Gate.visible = not open
	$Gate/Stop.set_deferred("disabled", open)
	$WorkLights.visible = open
	# Keep the repair blackout immediate; otherwise a warm lamp serves the
	# porch after dusk rather than projecting a ten-metre pool through noon.
	var blackout := GameState.day == 3 and GameState.completed_repairs.has("fix_cross")
	var factor: float = [.10, .72, 1.0][int(GameState.phase)]
	var requested := 0.0 if blackout else _original_lantern_energy * factor
	if not is_equal_approx(_lamp_target, requested):
		var snap := _lamp_target < 0.0 or blackout
		_lamp_target = requested
		if _lamp_transition:
			_lamp_transition.kill()
		bath_lantern.omni_range = 6.7
		bath_lantern.omni_attenuation = 1.02
		bath_lantern.light_volumetric_fog_energy = .66
		if snap:
			bath_lantern.light_energy = requested
		else:
			_lamp_transition = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_lamp_transition.tween_property(bath_lantern, ^"light_energy", requested, 2.4)
	if not open:
		_roof_reached = false
		if stage != Stage.IDLE:
			_finish(false)
		reveal_seen = false


func use_ladder(actor: Node, descent: bool) -> void:
	if actor != player or stage != Stage.IDLE or player.is_fading or not player.can_move:
		return
	if not _open and not descent:
		player.show_temp_hint("Поднимусь, когда закончу дела.", 2.4)
		return
	if descent and player.global_position.y < top.global_position.y - 0.9:
		return
	_start = player.global_position
	_entry_look = -player.head.global_basis.z.normalized()
	_crosshair_was_visible = player.crosshair.visible
	player.crosshair.hide()
	player.hint_label.hide()
	_climb_prompt.hide()
	_last_step = -10.0
	_stall_cue_at = -10.0
	_stall_cued = false
	_time = 0.0
	_climb_time = 0.0
	_held = 0.0
	_hold_tick = 0.0
	player.can_move = false
	player.set_look_enabled(false)
	player.set_interaction_hidden(true)
	player.velocity = Vector3.ZERO
	stage = Stage.DESCEND if descent else Stage.MOUNT
	if not descent:
		_sound(player.global_position, 0.98, -17.0, preload("res://assets/audio/foley_b/roof_rung.ogg"))


func _input(event: InputEvent) -> void:
	if stage == Stage.CLIMB and event.is_action_pressed("interact", false):
		get_viewport().set_input_as_handled()
		_step()
	elif stage != Stage.IDLE and event.is_action_pressed("interact", false):
		get_viewport().set_input_as_handled()


func _step() -> void:
	if _climb_time - _last_step < STEP_GAP or _goal_y >= top.global_position.y:
		return
	_last_step = _climb_time
	_goal_y = minf(top.global_position.y, _goal_y + RUNG_RISE)
	_sound(player.global_position, .96 + .045 * sin(_goal_y * 3.8), -18.0, preload("res://assets/audio/foley_b/roof_rung.ogg"))


func _physics_process(dt: float) -> void:
	if stage == Stage.IDLE:
		_watch_roof(dt)
		return
	_time += dt
	match stage:
		Stage.MOUNT:
			var start_target := ladder_line.global_position + Vector3.UP * (3.52 if not reveal_seen else 2.4)
			player.global_position = _start.lerp(start_target, smoothstep(0.0, 1.0, _time / 1.10))
			_look(_entry_look.slerp(LOOK_FORWARD.normalized(), smoothstep(0.0, .32, _time)))
			if _time >= 1.1:
				_time = 0.0
				if not reveal_seen:
					stage = Stage.REVEAL
					reveal_seen = true
					beats.begin_ladder_reveal()
				else:
					_begin_climb()
		Stage.REVEAL:
			# The porch creak starts before the character turns. Let the shape
			# register under the lamp, then give the player the next input.
			beats.update_ladder_reveal(_time)
			var gaze: Vector3 = player.head.global_position.direction_to(beats.figure.global_position)
			var turn := smoothstep(.23, .53, _time) * (1.0 - smoothstep(1.23, REVEAL_TIME, _time))
			_look(LOOK_FORWARD.normalized().slerp(gaze, turn))
			if _time >= REVEAL_TIME:
				_begin_climb()
		Stage.CLIMB:
			_climb_time += dt
			if Input.is_action_pressed("interact"):
				_held += dt
				if _held >= HOLD_DELAY:
					_hold_tick += dt
					if _hold_tick >= HOLD_STEP_GAP:
						_hold_tick = 0.0
						_step()
			else:
				_held = 0.0
				_hold_tick = 0.0
			var p := player.global_position
			p.y = move_toward(p.y, _goal_y, 5.8 * dt)
			player.global_position = p
			beats.update_ladder_reveal(REVEAL_TIME + _climb_time)
			var idle_for := _climb_time - maxf(_last_step, _climb_started_at)
			if idle_for > STALL_CUE_TIME and not _stall_cued and beats.figure.visible:
				_stall_cued = true
				_stall_cue_at = _climb_time
				beats.play_ladder_pressure()
			var glance := _climb_time - _stall_cue_at
			var weight := smoothstep(.0, .23, glance) * (1.0 - smoothstep(.42, LOOK_DOWN_TIME, glance))
			var gaze: Vector3 = player.head.global_position.direction_to(beats.figure.global_position)
			_look(LOOK_FORWARD.normalized().slerp(gaze, weight))
			if p.y >= top.global_position.y - 0.018:
				stage = Stage.DISMOUNT
				_climb_prompt.hide()
				_time = 0.0
				_start = p
		Stage.DISMOUNT:
			player.global_position = _start.lerp(top.global_position, smoothstep(0.0, 1.0, _time / 0.57))
			_look(LOOK_FORWARD.normalized().slerp(Vector3.BACK, smoothstep(0.0, .57, _time)))
			if _time >= 0.57:
				_finish(true)
		Stage.DESCEND:
			var crest := ladder_line.global_position
			crest.y = top.global_position.y
			if _time < 0.5:
				player.global_position = _start.lerp(crest, smoothstep(0.0, 1.0, _time / 0.5))
			elif _time < 2.64:
				player.global_position = crest.lerp(ladder_line.global_position, smoothstep(.50, 2.64, _time))
			else:
				player.global_position = ladder_line.global_position.lerp(foot.global_position, smoothstep(2.64, 3.06, _time))
			var down_look := _entry_look.slerp(LOOK_DOWN.normalized(), smoothstep(.0, .43, _time))
			_look(down_look.slerp(Vector3.FORWARD, smoothstep(2.62, 3.06, _time)))
			if _time >= 3.06:
				_finish(false)


func _begin_climb() -> void:
	stage = Stage.CLIMB
	_time = 0.0
	_goal_y = player.global_position.y
	_climb_started_at = _climb_time
	_climb_prompt.show()


func _look(direction: Vector3) -> void:
	player.head.look_at(player.head.global_position + direction, Vector3.UP)


func _finish(at_top: bool) -> void:
	_climb_prompt.hide()
	player.crosshair.visible = _crosshair_was_visible and TapePreferences.aim and not player._hud_suppressed
	beats.end_ladder_reveal()
	player.velocity = Vector3.ZERO
	player.global_position = top.global_position if at_top else foot.global_position
	player.rotation.y = PI if at_top else 0.0
	player.head.rotation = Vector3.ZERO
	player.reset_physics_interpolation()
	player.set_look_enabled(true)
	player.set_interaction_hidden(false)
	player.can_move = true
	_roof_reached = at_top
	stage = Stage.IDLE
	if at_top:
		player.show_temp_hint("Дальше по двум балкам, к кресту.", 2.3)


func _watch_roof(dt: float) -> void:
	if not _roof_reached:
		return
	var p := player.global_position
	if absf(p.x) > 7.2 or p.z > 9.0 or p.z < -18.0:
		_roof_reached = false
		return
	if p.y < top.global_position.y - 0.38 and player.velocity.y < -0.6:
		player.global_position = top.global_position
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		player.show_temp_hint("Балка ушла из-под ног. Попробую ещё раз.", 2.0)
	var is_on_second := player.global_position.z > -5.22 and player.global_position.z < 3.25
	if is_on_second and not _beam_was_occupied:
		_sound(player.global_position, .95)
	_beam_was_occupied = is_on_second
	var timber: Node3D = $Walk/BeamB/Mesh
	timber.rotation.z = lerpf(timber.rotation.z, 0.038 * sin(Time.get_ticks_msec() * 0.007) if is_on_second else 0.0, minf(1.0, dt * 8.0))


func _sound(p: Vector3, pitch: float, volume := -17.0, stream: AudioStream = BOARD_CREAK) -> void:
	_ladder_sound.stream = stream
	_ladder_sound.global_position = p
	_ladder_sound.pitch_scale = pitch
	_ladder_sound.volume_db = volume + StepMix.SCRIPTED_TRIM_DB
	_ladder_sound.play()
