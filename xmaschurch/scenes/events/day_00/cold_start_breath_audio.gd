extends AudioStreamPlayer

## Записанные дыхание и пульс. Таймер меняет интервалы, а не высоту пульса.
const HEART := preload("res://assets/audio/story_a/intro_heartbeat.wav")
const BREATH := preload("res://assets/audio/story_a/intro_breath.ogg")

var heart_level: float = 0.0
var breath_level: float = 0.0
var heart_bpm: float = 58.0
var _running := false
var _heart: AudioStreamPlayer
var _next_beat: Timer


func _ready() -> void:
	var loop_stream := BREATH.duplicate() as AudioStreamOggVorbis
	loop_stream.loop = true
	stream = loop_stream
	_heart = AudioStreamPlayer.new()
	_heart.name = "Pulse"
	_heart.stream = HEART
	_heart.volume_db = -80.0
	add_child(_heart)
	_next_beat = Timer.new()
	_next_beat.name = "PulseInterval"
	_next_beat.one_shot = true
	add_child(_next_beat)
	_next_beat.timeout.connect(_beat)


func start() -> void:
	_running = true
	_sync_breath()
	if heart_level > 0.001 and _next_beat.is_stopped():
		_beat()


func silence() -> void:
	_running = false
	heart_level = 0.0
	breath_level = 0.0
	stop()
	_heart.stop()
	_next_beat.stop()


func set_levels(heart: float, breath: float, bpm: float = -1.0) -> void:
	heart_level = clampf(heart, 0.0, 1.5)
	breath_level = clampf(breath, 0.0, 1.5)
	if bpm > 0.0:
		heart_bpm = bpm
	if not _running:
		return
	_sync_breath()
	_heart.volume_db = -12.0 + linear_to_db(maxf(heart_level, 0.0001))
	if heart_level <= 0.001:
		_next_beat.stop()
		_heart.stop()
	elif _next_beat.is_stopped():
		_beat()


func _beat() -> void:
	if not _running or heart_level <= 0.001:
		return
	_heart.volume_db = -12.0 + linear_to_db(heart_level)
	_heart.play()
	_next_beat.start(60.0 / maxf(heart_bpm, 30.0))


func _sync_breath() -> void:
	if breath_level <= 0.001:
		if playing:
			stop()
		return
	volume_db = -9.0 + linear_to_db(breath_level)
	if not playing:
		play()
