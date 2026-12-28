extends Control
## Persistent loading card shown only between the title menu and a new game.

const CHURCH := "res://scenes/ui/main_menu/bg_church_dark30.png"
const INTER := "res://assets/ui/fonts/Inter.ttf"
const WARM := Color(0.94, 0.79, 0.61)
const TEXT := Color(0.78, 0.80, 0.85)
const MUTED := Color(0.66, 0.69, 0.76)
# Fractions per second. A prefetch milestone is a destination, not a jump.
const PROGRESS_ACCEL := 1.65
const PROGRESS_BRAKE := 1.10
const PROGRESS_MAX_SPEED := .52
const PROGRESS_MAX_STEP_SECONDS := 1.0 / 30.0
const PROGRESS_EPSILON := .00005

var _bar: ProgressBar
var _status: Label
var _percent: Label
var _hint: Label
var _target := 0.0
var _shown := 0.0
var _speed := 0.0
var _last_percent := -1
var _has_opening_frame := false
var _failed := false
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font = load(INTER) as Font if ResourceLoader.exists(INTER, "Font") else ThemeDB.fallback_font

	var backdrop := ColorRect.new()
	backdrop.color = Color("#070a10")
	_full(backdrop)

	if ResourceLoader.exists(CHURCH, "Texture2D"):
		var church := TextureRect.new()
		church.texture = load(CHURCH) as Texture2D
		church.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		church.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_full(church)

	var shade := ColorRect.new()
	shade.color = Color(0.018, 0.027, 0.047, 0.58)
	_full(shade)

	var falloff := TextureRect.new()
	var gradient := Gradient.new()
	gradient.set_offsets(PackedFloat32Array([0.0, 0.30, 0.65, 1.0]))
	gradient.set_colors(PackedColorArray([
		Color(0.018, 0.024, 0.037, 0.68),
		Color(0.018, 0.024, 0.037, 0.0),
		Color(0.018, 0.024, 0.037, 0.38),
		Color(0.018, 0.024, 0.037, 0.99),
	]))
	var gradient_texture := GradientTexture2D.new()
	gradient_texture.gradient = gradient
	gradient_texture.fill_from = Vector2(0, 0)
	gradient_texture.fill_to = Vector2(0, 1)
	falloff.texture = gradient_texture
	falloff.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_full(falloff)

	var margins := MarginContainer.new()
	margins.add_theme_constant_override("margin_left", 52)
	margins.add_theme_constant_override("margin_right", 52)
	margins.add_theme_constant_override("margin_top", 46)
	margins.add_theme_constant_override("margin_bottom", 40)
	_full(margins)

	var layout := VBoxContainer.new()
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margins.add_child(layout)
	var title := _label("XMASCHURCH", 19, TEXT)
	layout.add_child(title)
	var air := Control.new()
	air.size_flags_vertical = Control.SIZE_EXPAND_FILL
	air.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(air)

	var footer := VBoxContainer.new()
	footer.add_theme_constant_override("separation", 9)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(footer)

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	footer.add_child(row)
	_status = _label("Загрузка ресурсов…", 19, TEXT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_status)
	_percent = _label("0%", 16, WARM)
	_percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_percent)

	_bar = ProgressBar.new()
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.max_value = 1.0
	_bar.step = 0.0
	_bar.show_percentage = false
	_bar.custom_minimum_size = Vector2(0, 6)
	_bar.add_theme_stylebox_override("background", _flat(Color(0.57, 0.61, 0.69, 0.23)))
	_bar.add_theme_stylebox_override("fill", _flat(WARM))
	footer.add_child(_bar)

	_hint = _label("", 15, MUTED)
	_hint.custom_minimum_size.y = 20
	footer.add_child(_hint)
	set_process(false)
	hide()


func begin() -> void:
	_failed = false
	_target = 0.0
	_shown = 0.0
	_speed = 0.0
	_last_percent = 0
	_has_opening_frame = false
	_bar.value = 0.0
	_bar.add_theme_stylebox_override("fill", _flat(WARM))
	_percent.text = "0%"
	_percent.show()
	_status.text = "Загрузка ресурсов…"
	_status.add_theme_color_override("font_color", TEXT)
	_hint.text = ""
	show()
	set_process(true)


func report(fraction: float, detail := "") -> void:
	if _failed or not is_finite(fraction):
		return
	# Only complete() can publish success. Reporting a phase never does.
	_target = maxf(_target, clampf(fraction, 0.0, 0.99))
	if not detail.is_empty():
		_status.text = detail


func complete() -> void:
	if _failed:
		return
	_target = 1.0
	_shown = 1.0
	_speed = 0.0
	_status.text = "Готово"
	_bar.value = 1.0
	_set_percent(100)


func fail(message: String) -> void:
	_failed = true
	_status.text = message
	_status.add_theme_color_override("font_color", WARM)
	_hint.text = "Возврат в меню. Можно попробовать ещё раз."
	_percent.hide()
	_bar.add_theme_stylebox_override("fill", _flat(Color("#a67871")))


func stop() -> void:
	set_process(false)
	hide()


func _process(delta: float) -> void:
	if _failed or _shown >= 1.0:
		return
	# Even a warm start first shows an empty track at full opacity. Do not
	# finish the opening part of the animation while the menu fades out.
	if not _has_opening_frame:
		_has_opening_frame = modulate.a >= .995
		return
	if _shown >= _target:
		return
	# A larger newly verified gap allows more speed. Decelerate near it,
	# and cap each displayed step so a render hitch cannot teleport the fill.
	var dt := clampf(delta, 0.0, PROGRESS_MAX_STEP_SECONDS)
	var remaining := _target - _shown
	var desired_speed := minf(PROGRESS_MAX_SPEED, sqrt(2.0 * PROGRESS_BRAKE * remaining))
	var rate := PROGRESS_ACCEL if desired_speed > _speed else PROGRESS_BRAKE
	_speed = move_toward(_speed, desired_speed, rate * dt)
	_shown = minf(_target, _shown + _speed * dt)
	if _target - _shown <= PROGRESS_EPSILON:
		_shown = _target
		_speed = 0.0
	_bar.value = _shown
	_set_percent(mini(99, floori(_shown * 100.0)))


func _set_percent(value: int) -> void:
	if value == _last_percent:
		return
	_last_percent = value
	_percent.text = "%d%%" % value


func _full(child: Control) -> void:
	child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(child)
	child.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", _font)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.text = text
	return label


func _flat(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	return style
