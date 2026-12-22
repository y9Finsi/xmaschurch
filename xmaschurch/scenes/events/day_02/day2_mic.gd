extends Node

## Explicit encounter-local opt-in. Read the local driver PCM, reduce to
## one RMS scalar, discard. There is no path into any playback bus, file,
## game-state serialization, network, or record effect.
var level := 0.0
var consent := false
var active := false
var _muted := false
var _no_frames_time := 0.0
var _floor := -55.0
var _indicator: Label
var _waiting_permission := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func set_muted(muted: bool) -> void:
	_muted = muted
	if muted:
		level = 0.0


func begin() -> bool:
	if not consent:
		return false
	if active:
		return true
	if get_tree().paused or DisplayServer.get_name() == "headless":
		return false
	if not get_window().has_focus():
		set_process(true)
		return false
	if not bool(ProjectSettings.get_setting("audio/driver/enable_input", false)):
		push_warning("Day2Mic: audio/driver/enable_input is disabled in project settings")
		_unavailable("Аудиовход отключён в настройках проекта")
		return false
	if OS.get_name() == "Android" and not _ensure_android_permission():
		return false
	var devices := AudioServer.get_input_device_list()
	if devices.is_empty():
		_unavailable("Микрофон не найден · погоня без него")
		return false
	if AudioServer.get_input_device().is_empty():
		AudioServer.set_input_device(devices[0])
	var err := AudioServer.set_input_device_active(true)
	if err != OK:
		push_warning("Day2Mic: AudioServer.set_input_device_active(true) failed: %s (%d)" % [error_string(err), err])
		_unavailable("Нет доступа к микрофону · разрешите в настройках системы")
		return false
	_active_label()
	_indicator.text = "МИКРОФОН · F8 выключить"
	_indicator.show()
	active = true
	_muted = false
	_no_frames_time = 0.0
	set_process(true)
	return true


func _ensure_android_permission() -> bool:
	var perm := "android.permission.RECORD_AUDIO"
	if perm in OS.get_granted_permissions():
		return true
	if not _waiting_permission:
		_waiting_permission = true
		OS.request_permission(perm)
		_active_label()
		_indicator.text = "Ожидание разрешения на микрофон…"
		_indicator.show()
		set_process(true)
	return false


func _process(delta: float) -> void:
	if get_tree().paused or not get_window().has_focus():
		if active:
			stop(false)
		return
	if not active:
		if consent:
			if _waiting_permission and OS.get_name() == "Android":
				if "android.permission.RECORD_AUDIO" in OS.get_granted_permissions():
					_waiting_permission = false
					begin()
				return
			begin()
		return
	if _muted:
		level = 0.0
		return
	var count := clampi(AudioServer.get_input_frames_available(), 0, 8192)
	if count > 0:
		_no_frames_time = 0.0
		var sum := 0.0
		var frames := AudioServer.get_input_frames(count)
		for frame in frames:
			sum += frame.length_squared() * 0.5
		var power := sqrt(sum / maxf(1.0, frames.size()))
		_measure(linear_to_db(maxf(power, 0.00001)), delta)
	else:
		_no_frames_time += delta
		_measure(-100.0, delta)
		if _no_frames_time > 18.0:
			_unavailable("Микрофон не отдаёт сигнал · проверьте права доступа")


func _measure(rms_db: float, delta: float) -> void:
	if rms_db < _floor + 7.0:
		_floor = lerpf(_floor, clampf(rms_db, -65.0, -37.0), 1.0 - exp(-delta * 0.9))
	var target := smoothstep(maxf(_floor + 10.0, -47.0), maxf(_floor + 24.0, -27.0), rms_db)
	level = lerpf(level, target, 1.0 - exp(-delta * (17.0 if target > level else 4.0)))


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
	_indicator.offset_left = -420.0
	_indicator.offset_right = -25.0
	_indicator.offset_top = 37.0
	_indicator.offset_bottom = 61.0


func _unavailable(message := "Микрофон недоступен · погоня без него") -> void:
	stop()
	_active_label()
	_indicator.text = message
	_indicator.show()
	get_tree().create_timer(4.5).timeout.connect(func():
		if is_instance_valid(_indicator) and not active:
			_indicator.hide(), CONNECT_ONE_SHOT)


func _input(event: InputEvent) -> void:
	if consent and event is InputEventKey and event.keycode == KEY_F8 and event.pressed and not event.echo:
		stop()
		get_viewport().set_input_as_handled()


func stop(clear_consent := true) -> void:
	if clear_consent:
		consent = false
		_waiting_permission = false
	var was_active := active
	active = false
	_muted = false
	level = 0.0
	_no_frames_time = 0.0
	if was_active:
		AudioServer.set_input_device_active(false)
	if is_instance_valid(_indicator):
		_indicator.hide()
	set_process(consent)


func _exit_tree() -> void:
	stop()
