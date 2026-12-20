extends CanvasLayer
## Narrative choices share the same readable text cadence as dialogue balloons.
## The option rows reserve their space while hidden to avoid jumping the caption.

const Reveal := preload("res://scenes/ui/tape_text_reveal.gd")

var _reveal := Reveal.new()
var _options: Array[Control] = []
var _initial_focus: Button
var _swallow_pointer_release := false
var _swallow_accept_release := false
var _swallow_interact_release := false


func stage(caption: Label, options: Array[Control], focus: Button) -> void:
	_options = options
	_initial_focus = focus
	for control in _options:
		var option := control as Button
		option.disabled = true
		option.focus_mode = Control.FOCUS_NONE
		option.mouse_filter = Control.MOUSE_FILTER_IGNORE
		option.modulate.a = 0.0
	_reveal.finished.connect(_show_options, CONNECT_ONE_SHOT)
	_reveal.start(caption)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if _swallow_pointer_release and Reveal.is_emulated_pointer(event):
		get_viewport().set_input_as_handled()
		return
	var pointer := Reveal.is_pointer(event)
	if pointer and not event.is_pressed() and _swallow_pointer_release:
		_swallow_pointer_release = false
		get_viewport().set_input_as_handled()
		return
	if event.is_action_released("ui_accept") and _swallow_accept_release:
		_swallow_accept_release = false
		get_viewport().set_input_as_handled()
		return
	if not (event is InputEventMouseButton or event is InputEventScreenTouch) and event.is_action_released("interact") and _swallow_interact_release:
		_swallow_interact_release = false
		get_viewport().set_input_as_handled()
		return
	if not event.is_pressed() or not Reveal.is_advance_event(event):
		return
	var accept := event.is_action_pressed("ui_accept", true)
	var interact := not pointer and event.is_action_pressed("interact", true)
	if not _reveal.is_active() and not (accept and _swallow_accept_release) and not (interact and _swallow_interact_release):
		return
	get_viewport().set_input_as_handled()
	if event.is_echo() or (accept and _swallow_accept_release) or (interact and _swallow_interact_release):
		return
	_swallow_pointer_release = pointer
	_swallow_accept_release = accept
	_swallow_interact_release = interact
	_reveal.complete_if_active()


func _show_options() -> void:
	for control in _options:
		var option := control as Button
		option.disabled = false
		option.focus_mode = Control.FOCUS_ALL
		option.mouse_filter = Control.MOUSE_FILTER_STOP
		option.modulate.a = 1.0
	if _initial_focus:
		_initial_focus.grab_focus.call_deferred()
