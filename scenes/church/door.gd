extends CSGBox3D

var is_open: bool = false
var closed_rot_y: float = 0.0
var open_rot_y: float = deg_to_rad(90.0)

@onready var pivot: Node3D = get_parent()
var _audio: AudioStreamPlayer3D

func _ready() -> void:
	closed_rot_y = pivot.rotation.y
	_audio = AudioStreamPlayer3D.new()
	_audio.max_distance = 17.0
	_audio.volume_db = -4.0
	add_child(_audio)

func interact() -> void:
	is_open = not is_open
	if _audio:
		_audio.stream = preload("res://assets/audio/foley_b/door_inner_open.ogg") if is_open else preload("res://assets/audio/foley_b/door_inner_close.ogg")
		_audio.pitch_scale = randf_range(0.95, 1.05)
		_audio.play()
	var target_y := open_rot_y if is_open else closed_rot_y
	var tween := create_tween()
	tween.tween_property(pivot, "rotation:y", target_y, 0.25)
