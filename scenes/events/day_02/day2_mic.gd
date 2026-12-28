extends Node

## Explicit encounter-local opt-in. Read the local driver PCM, reduce to
## one RMS scalar, discard. There is no path into any playback bus, file,
## game-state serialization, network, or record effect.
const NoiseMeter := preload("day2_noise_meter.gd")
const ANDROID_MIC_PERMISSION := "android.permission.RECORD_AUDIO"
const SIGNAL_TIMEOUT := 18.0

var level := 0.0
var consent := false
var active := false
var _muted := false
var _no_frames_time := 0.0
var _zero_signal_time := 0.0
var _floor := -55.0
var _indicator: NoiseMeter
var _waiting_permission := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)
	if OS.get_name() == "Android":
		get_tree().on_request_permissions_result.connect(_permission_result)


func set_muted(muted: bool) -> void:
	_muted = muted
	if muted:
		level = 0.0
		_zero_signal_time = 0.0
	if active and is_instance_valid(_indicator):
		if muted:
			_indicator.hide()
		else:
			_indicator.show_listening(not OS.has_feature("mobile"))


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
		_unavailable("НЕДОСТУПЕН", "Аудиовход отключён.")
		return false
	if OS.get_name() == "Android" and not _ensure_android_permission():
		return false
	var devices := AudioServer.get_input_device_list()
	if devices.is_empty():
		_unavailable("НЕТ УСТРОЙСТВА", "Погоня продолжится без микрофона.")
		return false
	if AudioServer.get_input_device().is_empty():
		AudioServer.set_input_device(devices[0])
	var err := AudioServer.set_input_device_active(true)
	if err != OK:
		push_warning("Day2Mic: AudioServer.set_input_device_active(true) failed: %s (%d)" % [error_string(err), err])
		if err in [ERR_UNAUTHORIZED, ERR_FILE_NO_PERMISSION]:
			_unavailable("НЕТ ДОСТУПА", "Разрешите микрофон в настройках ОС.")
		else:
			_unavailable("НЕДОСТУПЕН", "Проверьте вход и разрешение в ОС.")
		return false
	_ensure_indicator()
	_indicator.show_listening(not OS.has_feature("mobile"))
	active = true
	_muted = false
	_no_frames_time = 0.0
	set_process(true)
	return true


func _ensure_android_permission() -> bool:
	if ANDROID_MIC_PERMISSION in OS.get_granted_permissions():
		return true
	if not _waiting_permission:
		_waiting_permission = true
		_ensure_indicator()
		_indicator.show_notice("ОЖИДАНИЕ", "Разрешите доступ в системном окне.")
		set_process(true)
		OS.request_permission(ANDROID_MIC_PERMISSION)
	return false


func _permission_result(permission: String, granted: bool) -> void:
	if _waiting_permission and permission == ANDROID_MIC_PERMISSION and not granted:
		_unavailable("НЕТ ДОСТУПА", "Погоня продолжится без микрофона.")


func _process(delta: float) -> void:
	if get_tree().paused or not get_window().has_focus():
		if active:
			stop(false)
		return
	if not active:
		if consent:
			if _waiting_permission and OS.get_name() == "Android":
				if ANDROID_MIC_PERMISSION in OS.get_granted_permissions():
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
		_update_signal_status(sum > 0.0, delta)
		var power := sqrt(sum / maxf(1.0, frames.size()))
		_measure(linear_to_db(maxf(power, 0.00001)), delta)
	else:
		_no_frames_time += delta
		_measure(-100.0, delta)
		if _no_frames_time > SIGNAL_TIMEOUT:
			_unavailable("НЕТ СИГНАЛА", "Проверьте вход и разрешение в ОС.")


func _update_signal_status(has_signal: bool, delta: float) -> void:
	# Some drivers supply digital zero when the input is muted or blocked.
	# Report no signal, not definite denial; stay opted in and recover on input.
	var was_missing := _zero_signal_time > SIGNAL_TIMEOUT
	_zero_signal_time = 0.0 if has_signal else _zero_signal_time + delta
	if not is_instance_valid(_indicator):
		return
	if not was_missing and _zero_signal_time > SIGNAL_TIMEOUT:
		_indicator.show_notice("НЕТ СИГНАЛА", "Проверьте вход и разрешение в ОС.")
	elif was_missing and has_signal:
		_indicator.show_listening(not OS.has_feature("mobile"))


func _measure(rms_db: float, delta: float) -> void:
	if rms_db < _floor + 7.0:
		_floor = lerpf(_floor, clampf(rms_db, -65.0, -37.0), 1.0 - exp(-delta * 0.9))
	var target := smoothstep(maxf(_floor + 10.0, -47.0), maxf(_floor + 24.0, -27.0), rms_db)
	level = lerpf(level, target, 1.0 - exp(-delta * (17.0 if target > level else 4.0)))
	if is_instance_valid(_indicator):
		_indicator.set_level(level)


func _ensure_indicator() -> void:
	if is_instance_valid(_indicator):
		return
	var overlay := CanvasLayer.new()
	overlay.name = "MicStatus"
	overlay.layer = 4 # Over the world, below diary, cutscene and pause overlays.
	add_child(overlay)
	_indicator = NoiseMeter.new()
	_indicator.name = "NoiseMeter"
	overlay.add_child(_indicator)
	TapePreferences.changed.connect(_apply_reading_scale)
	_apply_reading_scale()


func _apply_reading_scale() -> void:
	_indicator.scale = Vector2.ONE * TapePreferences.text_scale


func _unavailable(status: String, detail: String) -> void:
	stop()
	_ensure_indicator()
	_indicator.show_notice(status, detail)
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
	_zero_signal_time = 0.0
	if was_active:
		AudioServer.set_input_device_active(false)
	if is_instance_valid(_indicator):
		_indicator.hide()
	set_process(consent)


func _exit_tree() -> void:
	stop()
