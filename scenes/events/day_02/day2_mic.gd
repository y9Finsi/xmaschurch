extends Node

## Explicit encounter-local opt-in. Read the local driver PCM, reduce to
## one RMS scalar, discard. There is no path into any playback bus, file,
## game-state serialization, network, or record effect.
var level := 0.0
var consent := false
var active := false
var _setting_owned := false
var _old_setting: Variant
var _last_usable := -1.0
var _floor := -55.0
var _indicator: Label


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func begin() -> void:
	if not consent or active or get_tree().paused or DisplayServer.get_name() == "headless" or not get_window().has_focus():
		return
	_old_setting = ProjectSettings.get_setting("audio/driver/enable_input", false)
	ProjectSettings.set_setting("audio/driver/enable_input", true)
	_setting_owned = true
	if AudioServer.get_input_device_list().is_empty() or AudioServer.set_input_device_active(true) != OK:
		_unavailable()
		return
	_active_label()
	_indicator.text = "МИКРОФОН · F8 выключить"
	_indicator.show()
	active = true
	_last_usable = 0.
	set_process(true)


func _active_label() -> void:
	if is_instance_valid(_indicator):
		return
	var overlay := CanvasLayer.new()
	overlay.name = "MicStatus"
	overlay.layer = 26
	add_child(overlay)
	_indicator = Label.new()
	_indicator.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_indicator.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_indicator.modulate = Color("d7cebb")
	_indicator.add_theme_font_size_override("font_size", 14)
	overlay.add_child(_indicator)
	_indicator.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_indicator.offset_left = -320.
	_indicator.offset_right = -25.
	_indicator.offset_top = 37.
	_indicator.offset_bottom = 61.


func _process(delta: float) -> void:
	if get_tree().paused or not get_window().has_focus():
		if active:
			stop(false)
		return
	if not active:
		if consent:
			begin()
		return
	_last_usable += delta
	var count := clampi(AudioServer.get_input_frames_available(),0,8192)
	if count > 0:
		var sum := 0.
		var frames := AudioServer.get_input_frames(count)
		for frame in frames:
			sum += frame.length_squared() * .5
		var power := sqrt(sum / maxf(1., frames.size()))
		if power > .000017:
			_last_usable = 0.
		_measure(linear_to_db(maxf(power,.00001)),delta)
	else:
		_measure(-100.,delta)
	if _last_usable > 12.:
		_unavailable()


func _measure(rms_db: float, delta: float) -> void:
	if rms_db < _floor + 7.:
		_floor = lerpf(_floor,clampf(rms_db,-65.,-37.),1.-exp(-delta*.9))
	var target := smoothstep(maxf(_floor + 10.,-47.),maxf(_floor + 24.,-27.),rms_db)
	level = lerpf(level,target,1.-exp(-delta*(17. if target > level else 4.)))


func _unavailable() -> void:
	stop()
	_active_label()
	_indicator.text = "Микрофон недоступен · погоня без него"
	_indicator.show()
	get_tree().create_timer(3.).timeout.connect(_indicator.hide,CONNECT_ONE_SHOT)


func _input(event: InputEvent) -> void:
	if consent and event is InputEventKey and event.keycode == KEY_F8 and event.pressed and not event.echo:
		stop()
		get_viewport().set_input_as_handled()


func stop(clear_consent := true) -> void:
	if clear_consent:
		consent = false
	active = false
	level = 0.
	if _setting_owned:
		AudioServer.set_input_device_active(false)
		ProjectSettings.set_setting("audio/driver/enable_input", _old_setting)
		_setting_owned = false
	if is_instance_valid(_indicator):
		_indicator.hide()
	set_process(consent)


func _exit_tree() -> void:
	stop()
