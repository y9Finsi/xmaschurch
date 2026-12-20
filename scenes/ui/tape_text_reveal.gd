extends RefCounted
## Short text reveals without changing layout, theme, input ownership or line lifetime.
## A manual clock lets a caller keep its existing pause/hide behaviour.

signal finished

const TypingAudio := preload("res://scenes/ui/tape_typing_audio.gd")

const CHARACTERS_PER_SECOND := 32.0
const THOUGHT_CHARACTERS_PER_SECOND := 26.0
const HINT_CHARACTERS_PER_SECOND := 27.0
const MAX_SECONDS := 5.6
const MIN_SECONDS := .18
const THOUGHT_FADE_SECONDS := .85

var _label: Label
var _tween: Tween
var _length := 0
var _duration := 0.0
var _elapsed := 0.0
var _active := false
var _typing_audio := false
var _thought := false
var _original := ""
var _wrapped := ""


static func duration_for(count: int, max_seconds := MAX_SECONDS, thought := false) -> float:
	if count <= 0 or max_seconds <= 0.0:
		return 0.0
	var base_rate := THOUGHT_CHARACTERS_PER_SECOND if thought else CHARACTERS_PER_SECOND
	var baseline := clampf(float(count) / base_rate, minf(MIN_SECONDS, max_seconds), max_seconds)
	# Apply the slider after the default bounds so long lines also respect it.
	return baseline / TapePreferences.text_speed


static func is_emulated_pointer(event: InputEvent) -> bool:
	return event.device == InputEvent.DEVICE_ID_EMULATION and (event is InputEventMouseButton or event is InputEventScreenTouch)


## One physical pointer event even when the platform emulates mouse from touch.
static func is_pointer(event: InputEvent) -> bool:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	return (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT) \
		or event is InputEventScreenTouch


static func is_letter_or_number(character: String) -> bool:
	if character.strip_edges().is_empty():
		return false
	return character.to_lower() != character.to_upper() or character.is_valid_int()


static func is_advance_event(event: InputEvent, accept: StringName = &"ui_accept") -> bool:
	if event is InputEventMouseButton or event is InputEventScreenTouch:
		return is_pointer(event)
	return event.is_action(accept) or event.is_action(&"interact")


# Determine soft breaks from the full layout once. Otherwise a half-typed
# word can jump from the right end of one line to the middle of the next.
func _prepare_thought() -> void:
	_original = _label.text
	_wrapped = _original
	_label.visible_characters = -1
	if _label.get_line_count() > 1:
		var last_y := -INF
		for i in _original.length():
			if _original[i] in [" ", "\n", "\t"]:
				continue
			var rect := _label.get_character_bounds(i)
			if not rect.has_area():
				continue
			if rect.position.y > last_y + 3. and i > 0 and _original[i-1] == " ":
				_wrapped[i-1] = "\n"
			last_y = rect.position.y
		_label.text = _wrapped


func _restore_thought() -> void:
	if _original != _wrapped and is_instance_valid(_label) and _label.text == _wrapped:
		_label.text = _original
	_original = ""
	_wrapped = ""


func start(label: Label, max_seconds := MAX_SECONDS, manual_clock := false, enable_typing_audio := true, thought := false) -> float:
	reset()
	_label = label
	_length = label.text.length()
	_duration = duration_for(_length, max_seconds, thought)
	_thought = thought
	_typing_audio = enable_typing_audio
	var centered := thought and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER
	label.visible_characters_behavior = TextServer.VC_CHARS_BEFORE_SHAPING if centered else TextServer.VC_CHARS_AFTER_SHAPING
	if _duration <= 0.0:
		label.visible_characters = -1
		finished.emit()
		return 0.0
	if centered:
		_prepare_thought()
	label.visible_characters = 0
	_active = true
	if not manual_clock:
		_tween = label.create_tween()
		_tween.tween_method(_apply, 0.0, _duration, _duration)
		_tween.finished.connect(_finish, CONNECT_ONE_SHOT)
	return _duration


func is_active() -> bool:
	return _active and is_instance_valid(_label)


func complete_if_active() -> bool:
	if not is_active():
		return false
	if _typing_audio:
		TypingAudio.stop(_label)
	_finish()
	return true


func advance(delta: float) -> void:
	if not is_active():
		return
	_elapsed = minf(_elapsed + delta, _duration)
	if _elapsed >= _duration:
		_apply(_duration)
		_finish()
	else:
		_apply(_elapsed)


func reset() -> void:
	_restore_thought()
	if _typing_audio:
		TypingAudio.stop(_label)
	_typing_audio = false
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null
	_label = null
	_active = false
	_elapsed = 0.0


func _apply(elapsed: float) -> void:
	if not is_active():
		return
	var old := _label.visible_characters
	var current := clampi(floori(elapsed / _duration * _length), 0, _length)
	_label.visible_characters = current
	if _typing_audio:
		for index in range(maxi(0, old), current):
			if is_letter_or_number(_label.text[index]):
				TypingAudio.tick(_label,_thought)
				break


func _finish() -> void:
	if not is_active():
		return
	if _tween and _tween.is_running():
		_tween.kill()
	_tween = null
	_restore_thought()
	_label.visible_characters = _length
	_active = false
	finished.emit()
