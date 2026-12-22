extends RefCounted
## Test-only tap of the summed two-stem score; never reroutes the music.

var _player: AudioStreamPlayer
var _capture: AudioEffectCapture
var _wind: AudioStreamPlayer
var _wind_capture: AudioEffectCapture
var _wind_bus_name: StringName
var _wind_original_bus: StringName
var _mix_bus_name: StringName
var _start := 0
var _next := 0
var _last := Vector2.ZERO
var _rows := PackedStringArray(["ms,z,mark,playhead,wind_db,volume_db,playing,paused,in_cemetery,ended,frames,rms,peak,step,wind_rms,segment,grit,grit_source_s,grit_db,voice_duck_db,seal"])


func bind(player: AudioStreamPlayer) -> void:
	_player = player
	_wind = player.get_parent().wind
	_mix_bus_name = player.mix_bus()
	var mix_bus := AudioServer.get_bus_index(_mix_bus_name)
	if mix_bus < 0:
		push_error("Dream 3 score probe: no production music bus")
		return
	_capture = AudioEffectCapture.new()
	_capture.buffer_length = 3.0
	AudioServer.add_bus_effect(mix_bus, _capture)
	AudioServer.add_bus()
	var wind_bus := AudioServer.bus_count - 1
	_wind_original_bus = _wind.bus
	_wind_bus_name = StringName("Dream3ReviewWind_%d" % _wind.get_instance_id())
	AudioServer.set_bus_name(wind_bus, _wind_bus_name)
	AudioServer.set_bus_send(wind_bus, _wind_original_bus)
	_wind_capture = AudioEffectCapture.new()
	_wind_capture.buffer_length = 3.0
	AudioServer.add_bus_effect(wind_bus, _wind_capture)
	_wind.bus = _wind_bus_name
	_start = Time.get_ticks_msec()


func sample(z: float, mark := "") -> void:
	var now := Time.get_ticks_msec()
	if not _capture or (mark.is_empty() and now < _next):
		return
	_next = now + 85
	var count := _capture.get_frames_available()
	var energy := 0.0
	var peak := 0.0
	var step := 0.0
	if count > 0:
		for pair in _capture.get_buffer(count):
			energy += pair.length_squared()
			peak = maxf(peak, maxf(absf(pair.x), absf(pair.y)))
			var gap := pair - _last
			step = maxf(step, maxf(absf(gap.x), absf(gap.y)))
			_last = pair
	var rms := sqrt(energy / maxf(1., count * 2.))
	var wind_count := _wind_capture.get_frames_available()
	var wind_energy := 0.0
	if wind_count > 0:
		for pair in _wind_capture.get_buffer(wind_count):
			wind_energy += pair.length_squared()
	var wind_rms := sqrt(wind_energy / maxf(1., wind_count * 2.))
	if is_instance_valid(_player) and _player.is_inside_tree():
		var mix: Dictionary = _player.mix_snapshot()
		_rows.append("%d,%.3f,%s,%.5f,%.5f,%.4f,%d,%d,%d,%d,%d,%.9f,%.9f,%.9f,%.9f,%s,%.6f,%.5f,%.3f,%.3f,%.6f" % [
			now - _start, z, mark, _player.get_playback_position(), _wind.volume_db,
			_player.volume_db, int(_player.playing), int(_player.get_tree().paused), int(_player.get("_in_cemetery")), int(_player.get("_ended")), count, rms, peak, step, wind_rms,
			mix.segment, mix.grit, mix.grit_source_s, mix.grit_db, mix.voice_duck_db, mix.seal,
		])
	else:
		_rows.append("%d,%.3f,%s,0,0,-120,0,0,0,1,%d,%.9f,%.9f,%.9f,%.9f,out,0,0,-120,0,0" % [now - _start, z, mark, count, rms, peak, step, wind_rms])


func finish(path: String) -> bool:
	if not _capture or not _wind_capture:
		return false
	sample(0., "destination")
	var f := FileAccess.open(path, FileAccess.WRITE)
	var discarded := _capture.get_discarded_frames() + _wind_capture.get_discarded_frames()
	if f:
		f.store_string("\n".join(_rows) + "\n")
		f.close()
	if is_instance_valid(_wind):
		_wind.bus = _wind_original_bus
	var wind_id := AudioServer.get_bus_index(_wind_bus_name)
	if wind_id >= 0:
		AudioServer.remove_bus(wind_id)
	var score_id := AudioServer.get_bus_index(_mix_bus_name)
	if score_id >= 0:
		for i in AudioServer.get_bus_effect_count(score_id):
			if AudioServer.get_bus_effect(score_id, i) == _capture:
				AudioServer.remove_bus_effect(score_id, i)
				break
	_capture = null
	return f != null and discarded == 0
