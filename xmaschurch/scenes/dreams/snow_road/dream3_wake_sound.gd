extends Node
## The cuts share one sound bridge outside current_scene. No global audio
## effect, no second set of DayFlow wake cues, and nothing left in the room.
const SWING := preload("res://assets/audio/foley_b/pew_creak.ogg")
const EXHALE := preload("res://assets/audio/story_a/intro_breath.ogg")
const LINEN := preload("res://assets/audio/foley_b/cloth_layers.ogg")
const ROOM := preload("res://assets/audio/foley_b/stove_bed.ogg")

var _outgoing: AudioStreamPlayer
var _room: AudioStreamPlayer
var _room_fade: Tween
var _prelapped := false
var _seated := false


func exhale() -> void:
	if is_instance_valid(_outgoing):
		return
	_outgoing = _play("SnowExhale", EXHALE, -17., .98, .08)
	# Use just the single decaying breath from the take.
	var air := _ramp()
	air.tween_interval(.78)
	air.tween_property(_outgoing, "volume_db", -66., .39)
	air.tween_callback(_outgoing.stop)


func creak() -> void:
	if is_instance_valid(_outgoing):
		return
	# Final movement of the wood, then a similar dry texture from the bed.
	_outgoing = _play("LastSwingCreak", SWING, -16., .72)


func room_pre_lap() -> void:
	if _prelapped:
		return
	_prelapped = true
	_room = _play("Day4RoomTone", ROOM, -62., 1.)
	_room_fade = _ramp()
	_room_fade.tween_property(_room, "volume_db", -23., .34)


func sit_up() -> void:
	if _seated:
		return
	_seated = true
	_play("Day4Linen", LINEN, -16., 1.)


func release(success: bool) -> void:
	if not success:
		queue_free()
		return
	# Carry only the short seam into the playable room; let its established
	# environment take over before the first ordinary footstep.
	if is_instance_valid(_room):
		if _room_fade and _room_fade.is_valid():
			_room_fade.kill()
		_room_fade = _ramp()
		_room_fade.tween_property(_room, "volume_db", -66., .30)
		_room_fade.tween_callback(queue_free)
	else:
		queue_free()


func _play(title: String, take: AudioStream, gain: float, pitch: float, offset := 0.) -> AudioStreamPlayer:
	var source := AudioStreamPlayer.new()
	source.name = title
	source.stream = take
	source.volume_db = gain
	source.pitch_scale = pitch
	add_child(source)
	source.play(offset)
	return source


func _ramp() -> Tween:
	return create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
