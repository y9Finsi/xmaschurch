extends AudioStreamPlayer

## Тихий авторский звук под титр. Поток не играет между титрами.
const TITLE_BED := preload("res://assets/audio/story_a/title_tape.ogg")

var cue: AudioStream = TITLE_BED

var level: float = 0.0:
	set(value):
		level = maxf(0.0, value)
		if is_node_ready():
			_apply_level()


func _ready() -> void:
	stream = cue
	set_process(false)
	_apply_level()


func _apply_level() -> void:
	if level > 0.0001:
		volume_db = -12.0 + linear_to_db(level)
		if not playing:
			play()
	elif playing:
		stop()
