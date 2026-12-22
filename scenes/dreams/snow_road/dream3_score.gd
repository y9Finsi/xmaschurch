extends AudioStreamPlayer
## Add-Ons, cut into tempo-matched waiting and garage phrases. Only this
## instance's score bus receives the crossfade; wind and dialogue never do.
const WAITING := preload("res://assets/dream3/sound/dream3_waiting.ogg")
const GARAGE := preload("res://assets/dream3/sound/dream3_garage_grind.ogg")
const WAITING_LOOP := 37.96154195
const GARAGE_SOURCE_START := 143.15
const LEVEL_DB := -14.0
const GRAVE_MUSIC_LIFT_DB := 5.0
const GRAVE_WIND_CUT_DB := 18.0
const GRAVE_STEP_CUT_DB := 8.0
const GARAGE_LEVEL_DB := -11.5
const GARAGE_LINE_DUCK_DB := 5.5
const RESIDUE_DB := -26.0
const ENTRY_FADE := 0.75
const GRAVE_FADE := 1.2
const RETURN_FADE := 2.0
const FINALE_FADE := 1.75
# Hysteresis prevents toggling at the edge of the cemetery.
const GRAVE_ENTER := 13.5
const GRAVE_LEAVE := 14.5
# The hall releases the score, but position climbs the crescendo. The
# chapter can wait indefinitely and walking backwards cannot reset it.
const RISE_FROM_Z := -247.0
const PEAK_BY_Z := -268.7

enum Movement { WAITING, RISE, GARAGE_ROW, SHUTTING, QUIET, RESIDUE, OUT }

var _walker: Node3D
var _grave: Node3D
var _wind: AudioStreamPlayer
var _wind_home_db := 0.0
var _grind: AudioStreamPlayer
var _mix_bus: StringName
var _movement := Movement.WAITING
var _zone_fade: Tween
var _omen_fade: Tween
var _seal_fade: Tween
var _zone_gain := 0.0
var _seal := 1.0
var _route_peak := 0.0
var _grit_weight := 0.0
var _omen_weight := 0.0
var _duck_goal := 0.0
var _duck := 0.0
var _grave_mix := 0.0
var _in_cemetery := false
var _started := false
var _ended := false


func _ready() -> void:
	var waiting := WAITING.duplicate() as AudioStreamOggVorbis
	waiting.loop = true
	waiting.loop_offset = WAITING_LOOP
	stream = waiting
	_grind = AudioStreamPlayer.new()
	_grind.name = "GarageDistortion"
	var garage := GARAGE.duplicate() as AudioStreamOggVorbis
	garage.loop = true
	garage.loop_offset = 0.0
	_grind.stream = garage
	AudioServer.add_bus()
	var bus_id := AudioServer.bus_count - 1
	_mix_bus = StringName("SnowRoadScore_%d" % get_instance_id())
	AudioServer.set_bus_name(bus_id, _mix_bus)
	AudioServer.set_bus_send(bus_id, &"Master")
	bus = _mix_bus
	_grind.bus = _mix_bus
	add_child(_grind)
	_apply_mix()
	set_process(false)


func configure(walker: Node3D, grave: Node3D, wind: AudioStreamPlayer) -> void:
	_walker = walker
	_grave = grave
	_wind = wind
	_wind_home_db = wind.volume_db


func begin() -> void:
	if _started or _ended:
		return
	_started = true
	play()
	set_process(true)
	if not _update_cemetery():
		_ramp_zone(LEVEL_DB, 0.0, ENTRY_FADE)


func story_cue(cue: StringName) -> void:
	if not _started or _ended:
		return
	match cue:
		&"first_pour":
			if _movement != Movement.WAITING or _omen_fade:
				return
			_start_grit()
			_omen_fade = _new_fade()
			_omen_fade.tween_property(self, "_omen_weight", .17, .56)
			_omen_fade.tween_interval(.56)
			_omen_fade.tween_property(self, "_omen_weight", 0.0, 1.32)
		&"empty_hall_exit":
			if _movement != Movement.WAITING:
				return
			_movement = Movement.RISE
			_start_grit()
		&"garages_start":
			if _movement > Movement.RISE:
				return
			_movement = Movement.GARAGE_ROW
			_route_peak = 1.0
			_start_grit()
		&"garages_slam":
			if _movement >= Movement.SHUTTING:
				return
			_movement = Movement.SHUTTING
			_fade_seal(0.0, .43)
		&"garages_contact":
			if _movement >= Movement.QUIET:
				return
			# The last steel door lands AFTER slam's animation starts. No
			# music under that strike or during the ensuing 4.1 s story hold.
			_kill(_seal_fade)
			_seal = 0.0
			_movement = Movement.QUIET
			_grit_weight = 0.0
			_grind.stop()
			_apply_mix()
		&"bottle_reveal":
			if _movement != Movement.QUIET:
				return
			_movement = Movement.RESIDUE
			_fade_seal(1.0, 1.28)
		_:
			if _movement == Movement.GARAGE_ROW:
				if String(cue).begins_with("garage_voice_"):
					_duck_goal = 1.0
				elif String(cue).begins_with("garage_line_done_"):
					_duck_goal = 0.0


func end_score() -> void:
	if _ended:
		return
	_ended = true
	_kill(_zone_fade)
	_kill(_omen_fade)
	if not playing:
		set_process(false)
		return
	_fade_seal(0.0, FINALE_FADE)
	_seal_fade.tween_callback(func():
		stop()
		_grind.stop()
		_movement = Movement.OUT
		_apply_mix()
		set_process(false))


func mix_bus() -> StringName:
	return _mix_bus


func mix_snapshot() -> Dictionary:
	const NAMES := ["waiting", "rise", "garage_row", "shutting", "quiet", "residue", "out"]
	return {
		"segment": "first_pour" if _movement == Movement.WAITING and _omen_weight > .001 else NAMES[_movement],
		"grit": _grit_weight * _seal,
		"grit_source_s": GARAGE_SOURCE_START + _grind.get_playback_position() if _grind.playing else 0.0,
		"grit_db": _grind.volume_db,
		"voice_duck_db": GARAGE_LINE_DUCK_DB * _duck,
		"seal": _seal,
	}


func _process(delta: float) -> void:
	if not _ended:
		_update_cemetery()
	if _movement == Movement.RISE and is_instance_valid(_walker):
		var progress := smoothstep(-RISE_FROM_Z, -PEAK_BY_Z, -_walker.global_position.z)
		_route_peak = maxf(_route_peak, .975 * progress)
	var target := maxf(_route_peak, _omen_weight) if _movement < Movement.QUIET else 0.0
	_grit_weight = lerpf(_grit_weight, target, 1.0 - exp(-delta / .115))
	_duck = lerpf(_duck, _duck_goal, 1.0 - exp(-delta / (.105 if _duck_goal > _duck else .36)))
	_apply_mix()


func _start_grit() -> void:
	if _grind.playing:
		return
	# 65 BPM in both source phrases; their two loop spans equal exactly
	# eight bars. A phase-aligned pickup avoids an unrelated beat on entry.
	var clock := get_playback_position() + AudioServer.get_time_since_last_mix()
	_grind.play(fposmod(clock - GARAGE_SOURCE_START, _grind.stream.get_length()))


func _apply_mix() -> void:
	var duck := db_to_linear(-GARAGE_LINE_DUCK_DB * _duck) if _movement in [Movement.GARAGE_ROW, Movement.SHUTTING] else 1.0
	var shaped := _grit_weight if _movement == Movement.WAITING else pow(_grit_weight, 1.33)
	var cross := shaped * PI * .5
	var waiting_gain := db_to_linear(RESIDUE_DB) if _movement == Movement.RESIDUE else _zone_gain
	volume_db = linear_to_db(maxf(_seal * duck * waiting_gain * cos(cross), .000001))
	_grind.volume_db = linear_to_db(maxf(_seal * duck * db_to_linear(GARAGE_LEVEL_DB) * sin(cross), .000001))


func _update_cemetery() -> bool:
	if _movement >= Movement.SHUTTING or not is_instance_valid(_walker) or not is_instance_valid(_grave):
		return _in_cemetery
	var distance := absf(_walker.global_position.z - _grave.global_position.z)
	if not _in_cemetery and distance <= GRAVE_ENTER:
		_in_cemetery = true
		_ramp_zone(LEVEL_DB + GRAVE_MUSIC_LIFT_DB, 1.0, GRAVE_FADE)
	elif _in_cemetery and distance >= GRAVE_LEAVE:
		_in_cemetery = false
		_ramp_zone(LEVEL_DB, 0.0, RETURN_FADE)
	return _in_cemetery


func _ramp_zone(music_db: float, grave_mix: float, duration: float) -> void:
	_kill(_zone_fade)
	_zone_fade = _new_fade().set_parallel(true)
	_zone_fade.tween_property(self, "_zone_gain", db_to_linear(music_db), duration)
	if not is_equal_approx(_grave_mix, grave_mix):
		_zone_fade.tween_method(_set_grave_mix, _grave_mix, grave_mix, duration)


func _fade_seal(target: float, duration: float) -> void:
	_kill(_seal_fade)
	_seal_fade = _new_fade()
	_seal_fade.tween_property(self, "_seal", target, duration)


func _new_fade() -> Tween:
	return create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _kill(fade: Tween) -> void:
	if fade and fade.is_valid():
		fade.kill()


func _set_grave_mix(next: float) -> void:
	_grave_mix = next
	if is_instance_valid(_wind):
		_wind.volume_db = _wind_home_db - GRAVE_WIND_CUT_DB * _grave_mix
	if is_instance_valid(_walker) and _walker.has_method("set_footstep_scene_trim"):
		_walker.call("set_footstep_scene_trim", -GRAVE_STEP_CUT_DB * _grave_mix)


func _exit_tree() -> void:
	if _in_cemetery:
		_set_grave_mix(0.0)
	var bus_id := AudioServer.get_bus_index(_mix_bus)
	if bus_id >= 0 and _mix_bus != &"Master":
		AudioServer.remove_bus(bus_id)
