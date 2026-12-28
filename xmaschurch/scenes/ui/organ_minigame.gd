extends CanvasLayer

const UI := preload("res://scenes/ui/tape_ui.gd")

## 2D мини-игра починки органа (День 2): 3 раунда (3 -> 4 -> 5 нот), A/S/D/F или клики.
## На последней ноте 3-го раунда — фальшь, вспышка и сигнал completed.

signal completed
signal cancelled

const ROUND_SEQUENCES: Array = [
	[0, 2, 1],
	[0, 1, 3, 2],
	[2, 0, 3, 1, 0],
]
const PIPE_GUIDE: Array[AudioStream] = [
	preload("res://assets/audio/story_a/organ_reg_1_1_guide.wav"), preload("res://assets/audio/story_a/organ_reg_1_2_guide.wav"), preload("res://assets/audio/story_a/organ_reg_1_3_guide.wav"), preload("res://assets/audio/story_a/organ_reg_1_4_guide.wav"),
	preload("res://assets/audio/story_a/organ_reg_2_1_guide.wav"), preload("res://assets/audio/story_a/organ_reg_2_2_guide.wav"), preload("res://assets/audio/story_a/organ_reg_2_3_guide.wav"), preload("res://assets/audio/story_a/organ_reg_2_4_guide.wav"),
	preload("res://assets/audio/story_a/organ_reg_3_1_guide.wav"), preload("res://assets/audio/story_a/organ_reg_3_2_guide.wav"), preload("res://assets/audio/story_a/organ_reg_3_3_guide.wav"), preload("res://assets/audio/story_a/organ_reg_3_4_guide.wav"),
]
const PIPE_TAP: Array[AudioStream] = [
	preload("res://assets/audio/story_a/organ_reg_1_1_tap.wav"), preload("res://assets/audio/story_a/organ_reg_1_2_tap.wav"), preload("res://assets/audio/story_a/organ_reg_1_3_tap.wav"), preload("res://assets/audio/story_a/organ_reg_1_4_tap.wav"),
	preload("res://assets/audio/story_a/organ_reg_2_1_tap.wav"), preload("res://assets/audio/story_a/organ_reg_2_2_tap.wav"), preload("res://assets/audio/story_a/organ_reg_2_3_tap.wav"), preload("res://assets/audio/story_a/organ_reg_2_4_tap.wav"),
	preload("res://assets/audio/story_a/organ_reg_3_1_tap.wav"), preload("res://assets/audio/story_a/organ_reg_3_2_tap.wav"), preload("res://assets/audio/story_a/organ_reg_3_3_tap.wav"), preload("res://assets/audio/story_a/organ_reg_3_4_tap.wav"),
]
const PIPE_WRONG := preload("res://assets/audio/story_a/organ_missed.wav")
const PIPE_REVEAL := preload("res://assets/audio/story_a/organ_dissonance.wav")
const REGISTERS := ["Флейта", "Принципал", "Пленум"]
const NOTES := ["До", "Ре", "Ми♭", "Соль"]
const KEY_LABELS: Array[String] = ["A", "S", "D", "F"]
const KEY_CODES: Array[Key] = [KEY_A, KEY_S, KEY_D, KEY_F]

@onready var round_label: Label = $Panel/VBox/Plate/RoundLabel
@onready var status_label: Label = $Panel/VBox/StatusLabel
@onready var buttons_box: HBoxContainer = $Panel/VBox/Keys
@onready var flash_rect: ColorRect = $FlashRect

var _buttons: Array[Button] = []
var _round_index: int = 0
var _input_index: int = 0
var _accepting_input: bool = false
var _active: bool = false
var pipe_sound: AudioStreamPlayer3D
var _session := 0
var _mistakes := 0
var _key_faces: Array[StyleBoxFlat] = []
var _key_hover: Array[StyleBoxFlat] = []
var _key_tweens: Array[Tween] = []
var _end_fade: Tween
@onready var score = $Panel/VBox/Score
@onready var progress: Label = $Panel/VBox/Progress
@onready var replay: Button = $Panel/VBox/Actions/Replay
@onready var leave: Button = $Panel/VBox/Actions/Exit


func _ready() -> void:
	add_to_group(&"local_escape_overlay")
	_fit_controls()
	get_viewport().size_changed.connect(_fit_controls)
	visible = false
	replay.pressed.connect(_repeat)
	leave.pressed.connect(func(): _close(false))
	UI.vertical_navigation([replay, leave])
	replay.focus_neighbor_right = replay.get_path_to(leave)
	leave.focus_neighbor_left = leave.get_path_to(replay)
	replay.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	leave.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	flash_rect.color = Color(0,0,0,0)
	for i in KEY_LABELS.size():
		var btn: Button = buttons_box.get_child(i)
		# Mi-flat is the shorter raised key. Other keys retain the familiar
		# pale organ faces; this diagram still exposes exactly four inputs.
		var raised := i == 2
		var key := UI.panel(Color("#242424") if raised else Color("#dfdfdf"),Color("#707070"),Vector2(8,8))
		key.border_width_bottom = 6 if raised else 9
		var hover := key.duplicate() as StyleBoxFlat
		hover.bg_color = Color("#333333") if raised else Color.WHITE
		var down := hover.duplicate() as StyleBoxFlat
		down.border_width_bottom = 2
		_key_faces.append(key)
		_key_hover.append(hover)
		_key_tweens.append(null)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.text = "%s\n%s" % [NOTES[i], KEY_LABELS[i]]
		btn.add_theme_stylebox_override("normal", key)
		btn.add_theme_stylebox_override("hover", hover)
		btn.add_theme_stylebox_override("pressed", down)
		btn.add_theme_font_override("font", UI.heavy())
		btn.add_theme_font_size_override("font_size", 19)
		for state in ["font_color", "font_hover_color", "font_pressed_color"]:
			btn.add_theme_color_override(state, UI.INK if raised else Color.BLACK)
		btn.pressed.connect(_on_key_pressed.bind(i))
		_buttons.append(btn)


	_fit_controls()


func _fit_controls() -> void:
	var casing := $Panel as PanelContainer
	# In portrait windows the console can use the spare height for legible labels.
	var area := casing.get_viewport_rect().size
	var target := 0.75 * area.x / maxi(1, get_window().size.x)
	var limit := minf(area.x / 676.0, area.y / 492.0)
	var density := clampf(target, 1.0, limit)
	var frame := Vector2(628.0, 444.0) * density
	casing.offset_left = -frame.x * .5
	casing.offset_right = frame.x * .5
	casing.offset_top = -frame.y * .5
	casing.offset_bottom = frame.y * .5
	casing.add_theme_stylebox_override("panel", UI.panel(Color.BLACK, Color("#484848"), Vector2(23,16) * density))
	UI.type($Panel/VBox/Plate/Title, roundi(32 * density), UI.INK, true, false)
	UI.type(round_label, roundi(16 * density), UI.DIM, false, false)
	UI.type(status_label, roundi(21 * density), UI.INK, false, false)
	UI.type(progress, roundi(18 * density), UI.EMPHASIS)
	UI.button(replay, roundi(18 * density))
	UI.button(leave, roundi(18 * density))
	# Fixed short labels: wrapping lets an HBox shrink the exit to a
	# single character per line, which turns it into an invisible tall strip.
	replay.autowrap_mode = TextServer.AUTOWRAP_OFF
	leave.autowrap_mode = TextServer.AUTOWRAP_OFF
	replay.custom_minimum_size.y = roundi(40 * density)
	leave.custom_minimum_size.y = roundi(40 * density)
	score.custom_minimum_size.y = roundi(108 * density)
	score.density = density
	for i in _buttons.size():
		var raised := i == 2
		_buttons[i].custom_minimum_size = Vector2(73.0, 91.0 if raised else 116.0) * density
		_buttons[i].add_theme_font_size_override("font_size", roundi(20 * density))


func start_game() -> void:
	if _end_fade and _end_fade.is_valid():
		_end_fade.kill()
	_reset_keys()
	_session += 1
	_active = true
	_round_index = 0
	_mistakes = 0
	_input_index = 0
	_accepting_input = false
	visible = true
	leave.grab_focus()
	flash_rect.color.a = 0.0
	_play_current_round()


func _input(event: InputEvent) -> void:
	if not _active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if DebugMenu.is_pause_press(event):
			_close(false)
			get_viewport().set_input_as_handled()
			return
		if event.physical_keycode == KEY_R or event.keycode == KEY_R:
			_repeat()
			get_viewport().set_input_as_handled()
			return
		if not _accepting_input:
			return
		for i in range(KEY_CODES.size()):
			if event.physical_keycode == KEY_CODES[i] or event.keycode == KEY_CODES[i]:
				_on_key_pressed(i)
				get_viewport().set_input_as_handled()
				return


func _repeat() -> void:
	if _active and _accepting_input:
		_play_current_round()


func _show_progress() -> void:
	var seq: Array = ROUND_SEQUENCES[_round_index]
	var marks := PackedStringArray()
	for i in seq.size():
		marks.append(KEY_LABELS[seq[i]] if i < _input_index else "◇")
	progress.text = "    ·    ".join(marks)


func _play_current_round() -> void:
	var session := _session
	_accepting_input = false
	replay.disabled = true
	_input_index = 0
	_show_progress()
	var seq: Array = ROUND_SEQUENCES[_round_index]
	score.start_phrase(seq.size(), true)
	round_label.text = "%s   ·   %d / %d" % [REGISTERS[_round_index], _round_index + 1, ROUND_SEQUENCES.size()]
	status_label.text = "Слушай трубы..."
	await get_tree().create_timer(0.55).timeout
	if not _active or session != _session:
		return

	for beat in seq.size():
		var note: int = seq[beat]
		score.mark(beat, note)
		_highlight_key(note, .36, true)
		_play_pipe(note, true)
		await get_tree().create_timer(0.72 if _mistakes >= 2 else 0.56 - _round_index * 0.04).timeout
		if not _active or session != _session:
			return

	score.start_phrase(seq.size(), false)
	status_label.text = "Повтори фразу"
	_accepting_input = true
	replay.disabled = false


func _on_key_pressed(idx: int) -> void:
	var session := _session
	if not _active or not _accepting_input:
		return
	var seq: Array = ROUND_SEQUENCES[_round_index]
	var expected: int = seq[_input_index]
	var is_final_note := (_round_index == ROUND_SEQUENCES.size() - 1) and (_input_index == seq.size() - 1)

	if idx != expected:
		_accepting_input = false
		replay.disabled = true
		_mistakes += 1
		score.reject(_input_index)
		_highlight_key(idx, .45, false)
		_play_pipe(idx, false, true)
		status_label.text = "Послушай медленнее…" if _mistakes >= 2 else "Не та нота. Ещё раз…"
		await get_tree().create_timer(0.95).timeout
		if _active and session == _session:
			_play_current_round()
		return

	score.mark(_input_index, idx)
	if is_final_note:
		_accepting_input = false
		replay.disabled = true
		_input_index += 1
		_show_progress()
		_highlight_key(idx, .85, false)
		_play_dissonance_sting()
		status_label.text = "...что-то не так с трубами..."
		var tw := create_tween()
		tw.tween_property(flash_rect, "color:a", 0.75, 0.08)
		tw.tween_property(flash_rect, "color:a", 0.0, 0.55)
		await get_tree().create_timer(0.9).timeout
		if _active and session == _session:
			_close(true)
		return

	_highlight_key(idx, .28, true)
	_play_pipe(idx)
	_input_index += 1
	_show_progress()
	if _input_index >= seq.size():
		_accepting_input = false
		replay.disabled = true
		_mistakes = 0
		_round_index += 1
		status_label.text = "Звучит чище..."
		await get_tree().create_timer(0.75).timeout
		if _active and session == _session:
			_play_current_round()


func _reset_keys() -> void:
	for i in _buttons.size():
		if _key_tweens[i] and _key_tweens[i].is_valid():
			_key_tweens[i].kill()
		_restore_key(i)


func _restore_key(idx: int) -> void:
	var btn := _buttons[idx]
	btn.add_theme_stylebox_override("normal", _key_faces[idx])
	btn.add_theme_stylebox_override("hover", _key_hover[idx])
	var color := UI.INK if idx == 2 else Color.BLACK
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", color)


func _highlight_key(idx: int, duration: float, playing: bool) -> void:
	if idx < 0 or idx >= _buttons.size():
		return
	if _key_tweens[idx] and _key_tweens[idx].is_valid():
		_key_tweens[idx].kill()
	var btn := _buttons[idx]
	var lit := UI.panel(Color("#565656") if playing else Color("#161616"), Color.WHITE, Vector2(8,8))
	lit.border_width_bottom = 3
	for style in ["normal", "hover"]:
		btn.add_theme_stylebox_override(style, lit)
	for state in ["font_color", "font_hover_color"]:
		btn.add_theme_color_override(state, Color.WHITE)
	var tw := create_tween()
	_key_tweens[idx] = tw
	tw.tween_interval(duration)
	tw.tween_callback(_restore_key.bind(idx))


func _play_pipe(note: int, demonstration := false, wrong := false) -> void:
	var index := _round_index * 4 + note
	pipe_sound.stream = PIPE_WRONG if wrong else (PIPE_GUIDE[index] if demonstration else PIPE_TAP[index])
	pipe_sound.pitch_scale = 1.0
	pipe_sound.volume_db = -7.0 if wrong else -8.0
	pipe_sound.play()


func _play_dissonance_sting() -> void:
	pipe_sound.stream = PIPE_REVEAL
	pipe_sound.pitch_scale = 1.0
	pipe_sound.volume_db = -5.0
	pipe_sound.play()


func _close(success: bool) -> void:
	if not _active:
		return
	_active = false
	_reset_keys()
	_accepting_input = false
	visible = false
	if success:
		_end_fade = create_tween()
		_end_fade.tween_property(pipe_sound, "volume_db", -60.0, 0.48)
		_end_fade.tween_callback(pipe_sound.stop)
		completed.emit()
	else:
		pipe_sound.stop()
		cancelled.emit()
