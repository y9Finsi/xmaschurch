extends Control

## Главное меню Xmaschurch по макету Figma (1920x1080, русский язык).
## Статичный затемнённый кадр храма + бесконечный боковой снег + VHS/CRT-помехи
## + зацикленный ветер, порывы, далёкий волчий вой и слот под ворону.

const BG_TEX_PATH := "res://scenes/ui/main_menu/bg_church_dark30.png"
const SHADER_PATH := "res://scenes/ui/main_menu/menu_snow_vhs.gdshader"
const SNOW_OVERLAY_SHADER_PATH := "res://scenes/ui/main_menu/menu_snow_overlay.gdshader"
const INTER_FONT_PATH := "res://assets/ui/fonts/Inter.ttf"

const WIND_LOOP_PATH := "res://scenes/ui/main_menu/audio/wind_calm.ogg"
const WOLF_PATH := "res://scenes/ui/main_menu/audio/wolf_distant.ogg"
const CROW_PATH := "res://scenes/ui/main_menu/audio/crow_caw.ogg"

const MENU_COLUMN_WIDTH := 280.0
const TEXT_BACKING := Color("#000000ad")

const COLOR_CORAL := Color(0.96, 0.30, 0.30, 1.0)
const COLOR_WHITE := Color(0.96, 0.96, 0.98, 1.0)
const COLOR_SOFT := Color(0.84, 0.85, 0.89, 1.0)
const COLOR_DIM := Color(0.62, 0.65, 0.72, 0.92)

var _shader_mat: ShaderMaterial
var _snow_mat: ShaderMaterial
var _bg_rect: TextureRect
var _elapsed: float = 0.0
var _starting: bool = false

var _wind_player: AudioStreamPlayer
var _wolf_player: AudioStreamPlayer
var _crow_player: AudioStreamPlayer
var _wolf_timer: float = 9.0
var _crow_timer: float = 11.0

var _lang_btn: Button
var _lang_popup: PanelContainer
var _settings_modal: Control
var _credits_modal: Control
var _main_buttons_box: VBoxContainer
var _start_button: Button
var _settings_focus: Control
var _credits_focus: Control
var _graphics_modal: Control
var _graphics_button: Button
var _graphics_options: Dictionary = {}

# Real TapePreferences UI refs for Reset
var _sound_slider: HSlider
var _sound_value: Label
var _look_slider: HSlider
var _look_value: Label
var _scale_slider: HSlider
var _scale_value: Label
var _speed_slider: HSlider
var _speed_value: Label
var _aim_check: CheckButton

var _font_base: Font
var _font_title: FontVariation
var _font_medium: FontVariation
var _font_bold: FontVariation


class SlantedHoverBacking extends Control:
	var btn: Button
	var tilt_sign: float = -1.0
	var active: bool = false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		show_behind_parent = true
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		if btn != null:
			btn.mouse_entered.connect(_sync)
			btn.mouse_exited.connect(_sync)
			btn.focus_entered.connect(_sync)
			btn.focus_exited.connect(_sync)
			btn.resized.connect(queue_redraw)
			resized.connect(queue_redraw)
			_sync()

	func _sync() -> void:
		if btn == null:
			return
		var now_active := btn.has_focus() or btn.is_hovered()
		if now_active != active:
			active = now_active
			queue_redraw()

	func _draw() -> void:
		if not active or btn == null or btn.size.y <= 0.0:
			return
		var font := btn.get_theme_font("font")
		var pt := btn.get_theme_font_size("font_size")
		var text_size := font.get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pt) if font != null else Vector2(btn.size.x, float(pt))
		var text_w := maxf(text_size.x, 40.0)
		var box_size := Vector2(text_w, float(pt) * 1.12)
		var center := Vector2(text_w * 0.5, btn.size.y * 0.5)
		var pad := clampf(roundf(float(pt) * 0.41), 8.0, 16.0)
		var angle := minf(0.04, 6.0 / maxf(text_w, 1.0)) * tilt_sign
		draw_set_transform(center, angle)
		draw_rect(Rect2(-box_size * 0.5, box_size).grow_individual(pad, 3.0, pad, 3.0), Color("#000000ad"))
		draw_set_transform(Vector2.ZERO)


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_load_fonts()
	_build_background()
	_build_layout()
	_build_fx_overlay()
	_build_modals()
	_build_audio()
	SceneHandoff.prepare_title_start(self)


func _process(delta: float) -> void:
	_elapsed += delta
	if _shader_mat != null:
		_shader_mat.set_shader_parameter("time_sec", _elapsed)
	if _snow_mat != null:
		_snow_mat.set_shader_parameter("time_sec", _elapsed)

	# Very subtle slow camera breathe on the static church photo
	if _bg_rect != null:
		var breathe := 1.02 + sin(_elapsed * 0.14) * 0.015
		_bg_rect.pivot_offset = _bg_rect.size * 0.5
		_bg_rect.scale = Vector2(breathe, breathe)

	# Gentle organic breathing on the calm wind loop so it never feels monotonous
	if _wind_player != null and _wind_player.playing:
		var swell := sin(_elapsed * 0.23) * 2.4 + sin(_elapsed * 0.51 + 1.2) * 1.1
		_wind_player.volume_db = -14.0 + swell

	_tick_ambient_events(delta)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or not (event.is_action_pressed(&"ui_cancel") or (
		event is InputEventKey and event.pressed and (
			event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE))):
		return
	if is_instance_valid(_graphics_modal) and _graphics_modal.visible:
		_on_settings_pressed(_graphics_button)
	elif _settings_modal.visible or _credits_modal.visible or _lang_popup.visible:
		_close_overlays()
	else:
		return
	get_viewport().set_input_as_handled()


func _load_fonts() -> void:
	if ResourceLoader.exists(INTER_FONT_PATH):
		_font_base = load(INTER_FONT_PATH) as Font
	if _font_base == null:
		_font_base = ThemeDB.fallback_font

	_font_medium = FontVariation.new()
	_font_medium.base_font = _font_base
	_font_medium.variation_opentype = {2003265652: 500}

	_font_bold = FontVariation.new()
	_font_bold.base_font = _font_base
	_font_bold.variation_opentype = {2003265652: 700}

	# Tight condensed hero title matching Figma node-id=4-4
	_font_title = FontVariation.new()
	_font_title.base_font = _font_base
	_font_title.variation_opentype = {2003265652: 430}
	_font_title.variation_transform = Transform2D(Vector2(0.86, 0.0), Vector2(0.0, 1.14), Vector2.ZERO)
	_font_title.spacing_glyph = -4


func _build_background() -> void:
	var bg_base := ColorRect.new()
	bg_base.color = Color(0.03, 0.04, 0.06, 1.0)
	bg_base.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg_base)

	_bg_rect = TextureRect.new()
	_bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(BG_TEX_PATH):
		_bg_rect.texture = load(BG_TEX_PATH) as Texture2D
	else:
		var img := Image.load_from_file(ProjectSettings.globalize_path(BG_TEX_PATH))
		if img != null and not img.is_empty():
			_bg_rect.texture = ImageTexture.create_from_image(img)
	add_child(_bg_rect)

	# Linear 45% gradient overlay matching Figma Frame Fill
	var grad := Gradient.new()
	grad.colors = PackedColorArray([
		Color(0.02, 0.03, 0.06, 0.56),
		Color(0.02, 0.03, 0.05, 0.24),
		Color(0.01, 0.02, 0.05, 0.52),
	])
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill = GradientTexture2D.FILL_LINEAR
	gtex.fill_from = Vector2(0.0, 0.5)
	gtex.fill_to = Vector2(1.0, 0.5)

	var grad_rect := TextureRect.new()
	grad_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	grad_rect.texture = gtex
	grad_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	grad_rect.stretch_mode = TextureRect.STRETCH_SCALE
	grad_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(grad_rect)


func _build_fx_overlay() -> void:
	# VHS/CRT interference behind UI text so letters stay razor sharp
	var fx := ColorRect.new()
	fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SHADER_PATH):
		var sh := load(SHADER_PATH) as Shader
		_shader_mat = ShaderMaterial.new()
		_shader_mat.shader = sh
		_shader_mat.set_shader_parameter("snow_amount", 0.0)
		_shader_mat.set_shader_parameter("vhs_amount", 0.68)
		_shader_mat.set_shader_parameter("scanline_strength", 0.13)
		_shader_mat.set_shader_parameter("grain_strength", 0.05)
		_shader_mat.set_shader_parameter("glitch_strength", 0.62)
		_shader_mat.set_shader_parameter("vignette_strength", 0.44)
		fx.material = _shader_mat
	add_child(fx)
	move_child(fx, 3)

	# Sideways snow rendered ON TOP of the title and menu buttons (below modals)
	var snow := ColorRect.new()
	snow.set_anchors_preset(Control.PRESET_FULL_RECT)
	snow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SNOW_OVERLAY_SHADER_PATH):
		var ssh := load(SNOW_OVERLAY_SHADER_PATH) as Shader
		_snow_mat = ShaderMaterial.new()
		_snow_mat.shader = ssh
		_snow_mat.set_shader_parameter("snow_amount", 1.05)
		snow.material = _snow_mat
	add_child(snow)


func _build_layout() -> void:
	# Proportional Figma margins (120 / 1920 = 6.25%, 100 / 1080 = 9.2%)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 80)
	margin.add_theme_constant_override("margin_right", 80)
	margin.add_theme_constant_override("margin_top", 62)
	margin.add_theme_constant_override("margin_bottom", 62)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(margin)

	var root_col := VBoxContainer.new()
	root_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(root_col)

	# --- Top bar: Language selector (Russian v) ---
	var top_bar := HBoxContainer.new()
	top_bar.alignment = BoxContainer.ALIGNMENT_END
	top_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.add_child(top_bar)

	# Fixed width matching the right menu column so left/right edges line up identically
	_lang_btn = Button.new()
	_lang_btn.text = "Russian"
	_lang_btn.custom_minimum_size = Vector2(MENU_COLUMN_WIDTH, 44)
	_lang_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_lang_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_lang_btn.add_theme_font_override("font", _font_medium)
	_lang_btn.add_theme_font_size_override("font_size", 18)
	_lang_btn.add_theme_color_override("font_color", COLOR_WHITE)
	_lang_btn.add_theme_color_override("font_hover_color", COLOR_WHITE)
	_lang_btn.add_theme_color_override("font_focus_color", COLOR_WHITE)
	var lang_box := StyleBoxFlat.new()
	lang_box.bg_color = Color(0.03, 0.04, 0.07, 0.35)
	lang_box.border_color = COLOR_WHITE
	lang_box.set_border_width_all(2)
	lang_box.content_margin_left = 16
	lang_box.content_margin_right = 36
	lang_box.content_margin_top = 8
	lang_box.content_margin_bottom = 8
	var lang_hover := lang_box.duplicate() as StyleBoxFlat
	lang_hover.bg_color = Color(1.0, 1.0, 1.0, 0.10)
	_lang_btn.add_theme_stylebox_override("normal", lang_box)
	_lang_btn.add_theme_stylebox_override("hover", lang_hover)
	_lang_btn.add_theme_stylebox_override("pressed", lang_hover)
	_lang_btn.add_theme_stylebox_override("focus", lang_hover)
	_lang_btn.pressed.connect(_toggle_lang_popup)
	top_bar.add_child(_lang_btn)

	# Chevron indicator on right of language box
	var chevron := Label.new()
	chevron.text = "▾"
	chevron.add_theme_font_size_override("font_size", 18)
	chevron.add_theme_color_override("font_color", COLOR_WHITE)
	chevron.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	chevron.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chevron.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	chevron.offset_left = -36
	chevron.offset_right = -14
	chevron.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lang_btn.add_child(chevron)

	# Floating dropdown popup OUTSIDE VBox layout so opening it NEVER shifts center content
	_lang_popup = PanelContainer.new()
	_lang_popup.visible = false
	_lang_popup.top_level = true
	_lang_popup.custom_minimum_size = Vector2(MENU_COLUMN_WIDTH, 0)
	var pop_style := StyleBoxFlat.new()
	pop_style.bg_color = Color(0.04, 0.05, 0.09, 0.94)
	pop_style.border_color = Color(1.0, 1.0, 1.0, 0.72)
	pop_style.set_border_width_all(1)
	pop_style.content_margin_left = 12
	pop_style.content_margin_right = 12
	pop_style.content_margin_top = 8
	pop_style.content_margin_bottom = 8
	_lang_popup.add_theme_stylebox_override("panel", pop_style)
	add_child(_lang_popup)

	var pop_list := VBoxContainer.new()
	pop_list.add_theme_constant_override("separation", 4)
	_lang_popup.add_child(pop_list)

	var ru_opt := _make_flat_button("✓  Russian", 16, COLOR_WHITE)
	ru_opt.pressed.connect(func(): _lang_popup.visible = false)
	pop_list.add_child(ru_opt)

	var en_opt := _make_flat_button("    English (скоро)", 15, COLOR_DIM)
	en_opt.disabled = true
	pop_list.add_child(en_opt)

	# --- Center row: Left Hero Title | Right Menu ---
	var center_row := HBoxContainer.new()
	center_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_row.alignment = BoxContainer.ALIGNMENT_CENTER
	center_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.add_child(center_row)

	# Left Title Block
	var title_block := VBoxContainer.new()
	title_block.alignment = BoxContainer.ALIGNMENT_CENTER
	title_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_block.add_theme_constant_override("separation", 2)
	title_block.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_row.add_child(title_block)

	var title_inner := VBoxContainer.new()
	title_inner.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	title_inner.add_theme_constant_override("separation", -4)
	title_inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_block.add_child(title_inner)

	var eyebrow := Label.new()
	eyebrow.text = "A Christmas Story"
	eyebrow.add_theme_font_override("font", _font_medium)
	eyebrow.add_theme_font_size_override("font_size", 24)
	eyebrow.add_theme_color_override("font_color", COLOR_SOFT)
	eyebrow.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.72))
	eyebrow.add_theme_constant_override("shadow_offset_y", 2)
	title_inner.add_child(eyebrow)

	var hero := Label.new()
	hero.text = "XMASCHURCH"
	hero.add_theme_font_override("font", _font_title)
	hero.add_theme_font_size_override("font_size", 74)
	hero.add_theme_color_override("font_color", COLOR_CORAL)
	hero.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	hero.add_theme_constant_override("shadow_offset_y", 4)
	title_inner.add_child(hero)

	var tagline := Label.new()
	tagline.text = "Your gift is life"
	tagline.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tagline.add_theme_font_override("font", _font_medium)
	tagline.add_theme_font_size_override("font_size", 22)
	tagline.add_theme_color_override("font_color", COLOR_SOFT)
	tagline.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.72))
	tagline.add_theme_constant_override("shadow_offset_y", 2)
	title_inner.add_child(tagline)

	# Right Menu Block
	_main_buttons_box = VBoxContainer.new()
	_main_buttons_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_main_buttons_box.size_flags_horizontal = Control.SIZE_SHRINK_END
	_main_buttons_box.custom_minimum_size = Vector2(280, 0)
	_main_buttons_box.add_theme_constant_override("separation", 18)
	center_row.add_child(_main_buttons_box)

	var btn_start := _make_menu_button("Начать игру", COLOR_WHITE, -1.0)
	var btn_settings := _make_menu_button("Настройки", COLOR_WHITE, 1.0)
	var btn_credits := _make_menu_button("Титры", COLOR_WHITE, -1.0)
	var btn_quit := _make_menu_button("Выход", COLOR_DIM, 1.0)

	btn_start.pressed.connect(_on_start_pressed)
	btn_settings.pressed.connect(_on_settings_pressed)
	btn_credits.pressed.connect(_on_credits_pressed)
	btn_quit.pressed.connect(_on_quit_pressed)

	_main_buttons_box.add_child(btn_start)
	_main_buttons_box.add_child(btn_settings)
	_main_buttons_box.add_child(btn_credits)
	_main_buttons_box.add_child(btn_quit)

	# Subtle bottom spacer so center block matches Figma visual weight
	var bottom_spacer := Control.new()
	bottom_spacer.custom_minimum_size = Vector2(0, 32)
	bottom_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_col.add_child(bottom_spacer)

	_start_button = btn_start
	_start_button.grab_focus()


func _make_menu_button(label_text: String, base_color: Color, tilt_sign: float = -1.0) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.flat = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", _font_bold)
	btn.add_theme_font_size_override("font_size", 31)
	btn.add_theme_color_override("font_color", base_color)
	btn.add_theme_color_override("font_hover_color", COLOR_WHITE)
	btn.add_theme_color_override("font_focus_color", COLOR_WHITE)
	btn.add_theme_color_override("font_pressed_color", COLOR_WHITE)
	btn.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.78))
	btn.add_theme_constant_override("shadow_offset_y", 2)
	var empty := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	btn.add_theme_stylebox_override("focus", empty)
	var backing := SlantedHoverBacking.new()
	backing.btn = btn
	backing.tilt_sign = tilt_sign
	btn.add_child(backing)
	return btn


func _make_flat_button(label_text: String, font_size: int, color: Color) -> Button:
	var btn := Button.new()
	btn.text = label_text
	btn.flat = true
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", _font_medium)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", COLOR_WHITE)
	btn.add_theme_color_override("font_focus_color", COLOR_WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.5, 0.52, 0.58, 0.65))
	var empty := StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", empty)
	btn.add_theme_stylebox_override("pressed", empty)
	btn.add_theme_stylebox_override("focus", empty)
	return btn


func _make_modal_panel(title_text: String) -> Dictionary:
	var backdrop := ColorRect.new()
	backdrop.color = Color(0.01, 0.02, 0.04, 0.68)
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.visible = false
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(540, 0)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.10, 0.94)
	style.border_color = Color(1.0, 1.0, 1.0, 0.30)
	style.set_border_width_all(1)
	style.content_margin_left = 36
	style.content_margin_right = 36
	style.content_margin_top = 30
	style.content_margin_bottom = 28
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	panel.add_child(col)

	var title := Label.new()
	title.text = title_text
	title.add_theme_font_override("font", _font_bold)
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", COLOR_CORAL)
	col.add_child(title)

	return {"backdrop": backdrop, "col": col}


func _build_modals() -> void:
	# --- Settings modal (uses ONLY real game settings from TapePreferences / pause_menu.gd) ---
	var sm := _make_modal_panel("Настройки")
	_settings_modal = sm["backdrop"] as Control
	var scol := sm["col"] as VBoxContainer
	var tp := get_node_or_null("/root/TapePreferences")

	var cur_sound := float(tp.get("sound")) if tp != null else 1.0
	var cur_look := float(tp.get("look")) if tp != null else 1.0
	var cur_scale := float(tp.get("text_scale")) if tp != null else 1.0
	var cur_speed := float(tp.get("text_speed")) if tp != null else 1.0
	var cur_aim := bool(tp.get("aim")) if tp != null else true

	var sound_row := _add_slider_row(scol, "Громкость", 0.0, 1.0, 0.05, cur_sound, "%", func(v: float):
		var p := get_node_or_null("/root/TapePreferences")
		if p != null:
			p.set("sound", v)
			p.call("save")
	)
	_sound_slider = sound_row["slider"]
	_settings_focus = _sound_slider
	_sound_value = sound_row["label"]

	var look_row := _add_slider_row(scol, "Чувствительность мыши", 0.5, 1.75, 0.05, cur_look, "×", func(v: float):
		var p := get_node_or_null("/root/TapePreferences")
		if p != null:
			p.set("look", v)
			p.call("save")
	)
	_look_slider = look_row["slider"]
	_look_value = look_row["label"]

	var scale_row := _add_slider_row(scol, "Размер субтитров", 0.85, 1.30, 0.05, cur_scale, "×", func(v: float):
		var p := get_node_or_null("/root/TapePreferences")
		if p != null:
			p.set("text_scale", v)
			p.call("save")
	)
	_scale_slider = scale_row["slider"]
	_scale_value = scale_row["label"]

	var speed_row := _add_slider_row(scol, "Скорость печати", 0.50, 1.50, 0.05, cur_speed, "%", func(v: float):
		var p := get_node_or_null("/root/TapePreferences")
		if p != null:
			p.set("text_speed", v)
			p.call("save")
	)
	_speed_slider = speed_row["slider"]
	_speed_value = speed_row["label"]

	var aim_row := HBoxContainer.new()
	aim_row.add_theme_constant_override("separation", 12)
	scol.add_child(aim_row)

	var aim_lbl := Label.new()
	aim_lbl.text = "Точка прицела"
	aim_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	aim_lbl.add_theme_font_override("font", _font_medium)
	aim_lbl.add_theme_font_size_override("font_size", 18)
	aim_lbl.add_theme_color_override("font_color", COLOR_WHITE)
	aim_row.add_child(aim_lbl)

	_aim_check = CheckButton.new()
	_aim_check.button_pressed = cur_aim
	_aim_check.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_aim_check.toggled.connect(func(on: bool):
		var p := get_node_or_null("/root/TapePreferences")
		if p != null:
			p.set("aim", on)
			p.call("save")
	)
	aim_row.add_child(_aim_check)

	var s_actions := HBoxContainer.new()
	s_actions.alignment = BoxContainer.ALIGNMENT_END
	s_actions.add_theme_constant_override("separation", 24)
	scol.add_child(s_actions)

	var reset_btn := _make_bordered_button("Сброс", COLOR_SOFT)
	reset_btn.pressed.connect(_on_reset_settings_pressed)
	s_actions.add_child(reset_btn)

	var s_back_btn := _make_bordered_button("Назад", COLOR_WHITE)
	s_back_btn.pressed.connect(_close_overlays)
	s_actions.add_child(s_back_btn)

	# Older main does not expose graphics controls yet. The local project and
	# newer builds share the existing preference API with the in-game menu.
	if tp != null and tp.has_method("set_graphics") and tp.has_method("reset_graphics"):
		_graphics_button = _make_bordered_button("Графика", COLOR_WHITE)
		_graphics_button.pressed.connect(_show_graphics)
		scol.add_child(_graphics_button)
		scol.move_child(_graphics_button, s_actions.get_index())
		_build_graphics_modal(tp)

	# --- Credits modal ---
	var cm := _make_modal_panel("Титры")
	_credits_modal = cm["backdrop"] as Control
	var ccol := cm["col"] as VBoxContainer

	var credits_text := Label.new()
	credits_text.text = (
		"XMASCHURCH\n" +
		"A Christmas Story — Your gift is life\n\n" +
		"Идея, дизайн и режиссура — Маруся\n" +
		"Разработка и сборка — Богдан\n\n" +
		"Движок: Godot 4.8\n" +
		"Шрифт интерфейса: Inter (SIL OFL 1.1)\n" +
		"Звуки окружения: локальные ресурсы проекта и Public Domain (Wikimedia Commons)"
	)
	credits_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	credits_text.add_theme_font_override("font", _font_medium)
	credits_text.add_theme_font_size_override("font_size", 17)
	credits_text.add_theme_color_override("font_color", COLOR_SOFT)
	ccol.add_child(credits_text)

	var c_actions := HBoxContainer.new()
	c_actions.alignment = BoxContainer.ALIGNMENT_END
	ccol.add_child(c_actions)

	var c_back_btn := _make_bordered_button("Назад", COLOR_WHITE)
	c_back_btn.pressed.connect(_close_overlays)
	c_actions.add_child(c_back_btn)
	_credits_focus = c_back_btn


func _build_graphics_modal(tp: Node) -> void:
	var modal := _make_modal_panel("Графика")
	_graphics_modal = modal["backdrop"] as Control
	var column := modal["col"] as VBoxContainer

	var caption := Label.new()
	caption.text = "Исходная графика не меняется без вашего выбора."
	caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caption.add_theme_font_override("font", _font_medium)
	caption.add_theme_font_size_override("font_size", 16)
	caption.add_theme_color_override("font_color", COLOR_SOFT)
	column.add_child(caption)

	# Keep the Back/Reset actions outside the scrolling options on 720p too.
	var scroll := ScrollContainer.new()
	scroll.name = "GraphicsOptionsScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.custom_minimum_size.y = clampf(get_viewport_rect().size.y * .52, 220.0, 400.0)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	var options := VBoxContainer.new()
	options.add_theme_constant_override("separation", 14)
	options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(options)

	if tp.has_method("set_render_profile"):
		var prefs_constants: Dictionary = tp.get_script().get_script_constant_map()
		var profiles_ok := bool(tp.call("supports_render_profiles"))
		_graphics_option(options, tp, &"render_profile", "Качество 3D",
			tp.call("render_profile_labels") if profiles_ok else [prefs_constants["RENDER_PROFILE_UNAVAILABLE"]],
			tp.call("render_profile_choices") if profiles_ok else [0])
		var profile := _graphics_options[&"render_profile"] as OptionButton
		profile.disabled = not profiles_ok
		profile.tooltip_text = prefs_constants["RENDER_PROFILE_HINT"] if profiles_ok else prefs_constants["RENDER_PROFILE_UNAVAILABLE_HINT"]
		var experiments_ok := bool(tp.call("supports_temporal_experiments"))
		var unavailable_hint := str(tp.call("temporal_experiment_unavailable_hint"))
		if tp.has_method("set_temporal_aa"):
			_graphics_option(options, tp, &"temporal_aa", "Временное сглаживание",
				prefs_constants["TEMPORAL_AA_LABELS"] if experiments_ok else ["Недоступно"],
				[0, 1] if experiments_ok else [0])
			var temporal := _graphics_options[&"temporal_aa"] as OptionButton
			temporal.disabled = not experiments_ok
			temporal.tooltip_text = prefs_constants["TEMPORAL_AA_HINT"] if experiments_ok else unavailable_hint
		if tp.has_method("set_motion_blur_3d"):
			_graphics_option(options, tp, &"motion_blur_3d", "Размытие в движении",
				prefs_constants["MOTION_BLUR_LABELS"] if experiments_ok else ["Недоступно"],
				[0, 1] if experiments_ok else [0])
			var blur := _graphics_options[&"motion_blur_3d"] as OptionButton
			blur.disabled = not experiments_ok
			blur.tooltip_text = prefs_constants["MOTION_BLUR_HINT"] if experiments_ok else unavailable_hint
	_graphics_option(options, tp, &"screen_mode", "Режим окна",
		["Как в игре", "Оконный", "Полноэкранный"], [0, 1, 2])
	_graphics_option(options, tp, &"vsync_mode", "Вертикальная синхронизация",
		["Как в игре", "Включена", "Выключена"], [0, 1, 2])
	var frame_caps: Array = tp.get_script().get_script_constant_map().get("FRAME_CAPS", [0])
	var cap_labels: Array[String] = []
	for cap: int in frame_caps:
		cap_labels.append("Как в игре" if cap == 0 else "%d FPS" % cap)
	_graphics_option(options, tp, &"frame_cap", "Ограничение частоты кадров", cap_labels, frame_caps)
	_graphics_option(options, tp, &"shadow_mode", "Тени от источников света",
		["Как в сцене", "Выключены"], [0, 1])
	_graphics_option(options, tp, &"fog_percent", "Плотность тумана",
		["Как в сцене", "125%", "150%", "175%", "200%"], [100, 125, 150, 175, 200])
	_graphics_option(options, tp, &"character_material_mode", "Эффекты шейдеров персонажей",
		["Как в игре", "Выключены"], [0, 1])
	if tp.has_method("set_scene_loading_mode"):
		var prefs_constants: Dictionary = tp.get_script().get_script_constant_map()
		_graphics_option(options, tp, &"scene_loading_mode", "Загрузка уровней",
			prefs_constants["LOAD_MODE_LABELS"], [0, 1])
		(_graphics_options[&"scene_loading_mode"] as OptionButton).tooltip_text = prefs_constants["LOAD_MODE_HINT"]
	if tp.has_method("set_tree_texture_streaming"):
		var prefs_constants: Dictionary = tp.get_script().get_script_constant_map()
		_graphics_option(options, tp, &"tree_texture_streaming", "Потоковые текстуры деревьев",
			prefs_constants["TREE_STREAMING_LABELS"], [0, 1])
		(_graphics_options[&"tree_texture_streaming"] as OptionButton).tooltip_text = prefs_constants["TREE_STREAMING_HINT"]

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 24)
	column.add_child(actions)
	var reset_btn := _make_bordered_button("Сброс", COLOR_SOFT)
	reset_btn.pressed.connect(func() -> void:
		tp.call("reset_graphics")
		_sync_graphics(tp)
	)
	actions.add_child(reset_btn)
	var back_btn := _make_bordered_button("Назад", COLOR_WHITE)
	back_btn.pressed.connect(_on_settings_pressed.bind(_graphics_button))
	actions.add_child(back_btn)


func _graphics_option(parent: VBoxContainer, tp: Node, key: StringName, title: String,
		choices: Array, values: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var caption := Label.new()
	caption.text = title
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	caption.add_theme_font_override("font", _font_medium)
	caption.add_theme_font_size_override("font_size", 18)
	caption.add_theme_color_override("font_color", COLOR_WHITE)
	row.add_child(caption)

	var option := OptionButton.new()
	option.custom_minimum_size.x = 148
	option.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	option.add_theme_font_override("font", _font_medium)
	option.add_theme_font_size_override("font_size", 17)
	for i in choices.size():
		option.add_item(str(choices[i]), int(values[i]))
	option.item_selected.connect(func(selection: int) -> void:
		var mode := int(tp.get("screen_mode"))
		var sync_mode := int(tp.get("vsync_mode"))
		var frame_cap := int(tp.get("frame_cap"))
		var value := option.get_item_id(selection)
		match key:
			&"screen_mode": mode = value
			&"vsync_mode": sync_mode = value
			&"frame_cap": frame_cap = value
			&"scene_loading_mode":
				tp.call("set_scene_loading_mode", value)
				return
			&"tree_texture_streaming":
				tp.call("set_tree_texture_streaming", value == 1)
				return
			_:
				tp.call("set_graphics_quality", key, value)
				return
		tp.call("set_graphics", mode, sync_mode, frame_cap)
	)
	row.add_child(option)
	_graphics_options[key] = option


func _sync_graphics(tp: Node) -> void:
	for field: StringName in _graphics_options:
		var option: OptionButton = _graphics_options[field]
		option.select(maxi(0, option.get_item_index(int(tp.get(field)))))


func _show_graphics() -> void:
	var tp := get_node_or_null("/root/TapePreferences")
	if not is_instance_valid(tp) or not is_instance_valid(_graphics_modal):
		return
	_sync_graphics(tp)
	var profile := _graphics_options.get(&"render_profile") as OptionButton
	var focus := profile if is_instance_valid(profile) and not profile.disabled else _graphics_options.get(&"screen_mode") as OptionButton
	_show_modal(_graphics_modal, focus)


func _format_setting_value(v: float, unit: String) -> String:
	if unit == "×":
		return "%.2f×" % v
	return "%d%%" % int(round(v * 100.0))


func _add_slider_row(parent: VBoxContainer, label_text: String, min_v: float, max_v: float, step_v: float, initial: float, unit: String, on_change: Callable) -> Dictionary:
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)

	var head := HBoxContainer.new()
	row.add_child(head)

	var lbl := Label.new()
	lbl.text = label_text
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_override("font", _font_medium)
	lbl.add_theme_font_size_override("font_size", 18)
	lbl.add_theme_color_override("font_color", COLOR_WHITE)
	head.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.text = _format_setting_value(initial, unit)
	val_lbl.add_theme_font_override("font", _font_medium)
	val_lbl.add_theme_font_size_override("font_size", 16)
	val_lbl.add_theme_color_override("font_color", COLOR_DIM)
	head.add_child(val_lbl)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = initial
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slider.value_changed.connect(func(v: float):
		val_lbl.text = _format_setting_value(v, unit)
		on_change.call(v)
	)
	row.add_child(slider)

	return {"slider": slider, "label": val_lbl}


func _make_bordered_button(text_val: String, color: Color) -> Button:
	var btn := Button.new()
	btn.text = text_val
	btn.custom_minimum_size = Vector2(130, 42)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_font_override("font", _font_medium)
	btn.add_theme_font_size_override("font_size", 17)
	btn.add_theme_color_override("font_color", color)
	btn.add_theme_color_override("font_hover_color", COLOR_WHITE)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(1, 1, 1, 0.04)
	st.border_color = Color(1, 1, 1, 0.45)
	st.set_border_width_all(1)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	var st_h := st.duplicate() as StyleBoxFlat
	st_h.bg_color = Color(0.96, 0.30, 0.30, 0.22)
	st_h.border_color = COLOR_CORAL
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", st_h)
	btn.add_theme_stylebox_override("pressed", st_h)
	btn.add_theme_stylebox_override("focus", st_h)
	return btn


func _build_audio() -> void:
	_wind_player = _make_audio_player(WIND_LOOP_PATH, -14.0, true)
	_wolf_player = _make_audio_player(WOLF_PATH, -15.0, false)
	_crow_player = _make_audio_player(CROW_PATH, -14.0, false)

	if _wind_player != null and _wind_player.stream != null:
		_wind_player.play()


func _make_audio_player(path: String, vol_db: float, should_loop: bool) -> AudioStreamPlayer:
	var stream: AudioStream = null
	if ResourceLoader.exists(path):
		stream = load(path) as AudioStream
	if stream == null and path.ends_with(".ogg"):
		var abs_path := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_path):
			stream = AudioStreamOggVorbis.load_from_file(abs_path)
	if stream == null:
		return null
	if should_loop:
		if stream is AudioStreamOggVorbis:
			(stream as AudioStreamOggVorbis).loop = true
		elif stream is AudioStreamWAV:
			(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.volume_db = vol_db
	add_child(p)
	return p


func _tick_ambient_events(delta: float) -> void:
	if _wolf_player != null and _wolf_player.stream != null:
		_wolf_timer -= delta
		if _wolf_timer <= 0.0:
			if not _wolf_player.playing:
				_wolf_player.pitch_scale = randf_range(0.94, 1.03)
				_wolf_player.play()
			_wolf_timer = randf_range(22.0, 40.0)

	if _crow_player != null and _crow_player.stream != null:
		_crow_timer -= delta
		if _crow_timer <= 0.0:
			if not _crow_player.playing:
				_crow_player.pitch_scale = randf_range(0.93, 1.08)
				_crow_player.play()
			# Doubled crow interval as requested
			_crow_timer = randf_range(26.0, 52.0)


func _toggle_lang_popup() -> void:
	if not _lang_popup.visible and _lang_btn != null:
		_lang_popup.size = Vector2(MENU_COLUMN_WIDTH, 0)
		_lang_popup.global_position = _lang_btn.global_position + Vector2(0.0, _lang_btn.size.y + 6.0)
	_lang_popup.visible = not _lang_popup.visible


func _set_title_focus(enabled: bool) -> void:
	var mode := Control.FOCUS_ALL if enabled else Control.FOCUS_NONE
	_lang_btn.focus_mode = mode
	for child: Button in _main_buttons_box.get_children():
		child.focus_mode = mode


func _close_overlays() -> void:
	_lang_popup.hide()
	_settings_modal.hide()
	_credits_modal.hide()
	if is_instance_valid(_graphics_modal):
		_graphics_modal.hide()
	_set_title_focus(true)
	_start_button.grab_focus()


func _show_modal(modal: Control, focus: Control) -> void:
	_close_overlays()
	_set_title_focus(false)
	modal.show()
	if is_instance_valid(focus):
		focus.grab_focus()


func _on_start_pressed() -> void:
	if _starting:
		return
	_starting = true
	_close_overlays()
	if _wind_player != null:
		_wind_player.stop()
	var sh := get_node_or_null("/root/SceneHandoff")
	var gs := get_node_or_null("/root/GameState")
	var result: int
	if sh != null and gs != null:
		result = await sh.go("res://main.tscn", sh.NORMAL, gs.reset_game)
	else:
		result = get_tree().change_scene_to_file("res://main.tscn")
	if result != OK and is_inside_tree():
		_starting = false
		if _wind_player != null:
			_wind_player.play()


func _on_settings_pressed(focus: Control = null) -> void:
	_show_modal(_settings_modal, focus if is_instance_valid(focus) else _settings_focus)


func _on_credits_pressed() -> void:
	_show_modal(_credits_modal, _credits_focus)


func _on_reset_settings_pressed() -> void:
	var tp := get_node_or_null("/root/TapePreferences")
	if tp != null:
		tp.set("sound", 1.0)
		tp.set("look", 1.0)
		tp.set("text_scale", 1.0)
		tp.set("text_speed", 1.0)
		tp.set("aim", true)
		tp.call("save")
	_sound_slider.value = 1.0
	_sound_value.text = _format_setting_value(1.0, "%")
	_look_slider.value = 1.0
	_look_value.text = _format_setting_value(1.0, "×")
	_scale_slider.value = 1.0
	_scale_value.text = _format_setting_value(1.0, "×")
	_speed_slider.value = 1.0
	_speed_value.text = _format_setting_value(1.0, "%")
	_aim_check.button_pressed = true


func _on_quit_pressed() -> void:
	if _starting:
		return
	_starting = true
	var tree := get_tree()
	# Drop active playback while the mixer and the menu still exist. Back-to-back
	# stop and tree.quit leave even the menu's wind stream retained on shutdown.
	for sound: AudioStreamPlayer in [_wind_player, _wolf_player, _crow_player]:
		if is_instance_valid(sound):
			sound.stop()
			sound.stream = null
	await SceneHandoff.finish_title_prefetch_for_quit(self)
	await tree.create_timer(.12, true, false, true).timeout
	tree.quit()
