class_name ScareHelper
extends Node

const Cues := preload("res://scripts/game_cues.gd")

## Срыв благословения — короткий удар и дрожь камеры.

@export var shake_time: float = 0.3
@export var shake_strength: float = 0.045
@export var sound_path: String = "res://assets/audio/foley_b/door_warning.ogg"
@export var sound_pitch: float = 0.45
@export var volume_db: float = -11.0

var shake_left: float = 0.0


func trigger(host: Node = null) -> void:
	shake_left = shake_time
	Cues.scare(self,.87)
	if not sound_path.is_empty() and ResourceLoader.exists(sound_path):
		var stream := load(sound_path) as AudioStream
		if stream:
			var p := AudioStreamPlayer.new()
			p.stream = stream
			p.pitch_scale = sound_pitch
			p.volume_db = volume_db
			var parent := host if host else self
			parent.add_child(p)
			p.play()
			p.finished.connect(p.queue_free)
