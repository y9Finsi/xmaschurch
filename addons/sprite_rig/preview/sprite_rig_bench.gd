extends Control

## Универсальный тест-стенд для 2.5D-ригов (SpriteRig) — Godot-версия index.html.
## Пресеты дыхания, слайдеры, 3D-параллакс за курсором, оверлей костей, референс.
## Как открыть: scenes/characters/demon_girl_preview.tscn (или addons/sprite_rig/preview/sprite_rig_bench.tscn
## и назначить rig_def в инспекторе / через док плагина).

const PALETTE := [
	Color(0.659, 0.333, 0.969),
	Color(0.925, 0.282, 0.6),
	Color(0.22, 0.741, 0.973),
	Color(0.961, 0.62, 0.043),
	Color(0.937, 0.267, 0.267),
]

const COL_BG := Color(0.055, 0.043, 0.086)
const COL_PANEL := Color(0.094, 0.071, 0.141, 0.85)
const COL_STAGE := Color(0.071, 0.051, 0.110, 0.65)
const COL_BORDER := Color(0.659, 0.333, 0.969, 0.22)
const COL_ACCENT := Color(0.659, 0.333, 0.969)
const COL_TEXT := Color(0.953, 0.937, 0.98)
const COL_MUTED := Color(0.624, 0.576, 0.722)
const COL_VALUE := Color(0.847, 0.706, 0.996)

const HEADER_H := 56.0
const MARGIN := 20.0
const SIDE_W := 300.0
const REF_W := 190.0

const PRESETS := {
	"calm": {"label": "Calm", "speed": 1.0, "depth": 1.0, "sway": 1.0},
	"deep": {"label": "Deep", "speed": 0.72, "depth": 1.55, "sway": 1.25},
	"pant": {"label": "After Run", "speed": 2.1, "depth": 1.35, "sway": 1.45},
	"subtle": {"label": "Subtle", "speed": 0.85, "depth": 0.55, "sway": 0.65},
}
const PRESET_ORDER := ["calm", "deep", "pant", "subtle"]

@export var rig_def: SpriteRigDef

var _rig: SpriteRig
var _canvas_size: Vector2 = Vector2(1344, 2985)
var _center_local: Vector2 = Vector2(34, -1437.5)

var _stage_panel: Panel
var _ref_card: Panel
var _ref_tex: TextureRect
var _stage_label: Label
var _hint: Label
var _bg: ColorRect
var _glow1: TextureRect
var _glow2: TextureRect
var _header: Panel
var _header_title: Label
var _badge: PanelContainer
var _header_btns: HBoxContainer
var _aside: Panel
var _aside_scroll: ScrollContainer
var _aside_vbox: VBoxContainer
var _overlay: BoneOverlay

var _btn_play: Button
var _btn_3d: Button
var _btn_bones: Button
var _btn_ref: Button
var _sl_speed: HSlider
var _sl_depth: HSlider
var _sl_sway: HSlider
var _sl_3d: HSlider
var _sl_scale: HSlider
var _val_speed: Label
var _val_depth: Label
var _val_sway: Label
var _val_3d: Label
var _val_scale: Label
var _preset_btns: Dictionary = {}

var _show_ref: bool = true
var _syncing: bool = false
var _area_left: float = 12.0
var _area_top: float = 14.0
var _area_w: float = 1.0
var _area_h: float = 1.0


class BoneOverlay:
	extends Node2D

	var rig: SpriteRig

	func _process(_delta: float) -> void:
		if visible:
			queue_redraw()

	func _draw() -> void:
		if rig == null:
			return
		var points: Array = rig.get_bone_points()
		var font := ThemeDB.fallback_font
		var palette: Array = [
			Color(0.659, 0.333, 0.969),
			Color(0.925, 0.282, 0.6),
			Color(0.22, 0.741, 0.973),
			Color(0.961, 0.62, 0.043),
			Color(0.937, 0.267, 0.267),
		]
		for p in points:
			if p["parent"] != null:
				draw_line(p["parent"], p["pos"], Color(1, 1, 1, 0.55), 2.0, true)
		var placed: Array[Rect2] = []
		var idx := 0
		for p in points:
			var pos: Vector2 = p["pos"]
			var color: Color = palette[idx % palette.size()]
			draw_circle(pos, 8.0, color)
			draw_arc(pos, 8.0, 0.0, TAU, 24, Color.WHITE, 2.0, true)
			var text: String = p["name"]
			var ts := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14)
			# Подписи в шахматном порядке влево/вправо; при наезде друг на друга
			# подпись сдвигается вниз, чтобы весь текст оставался читаемым.
			var side_right := idx % 2 == 0
			var box := Rect2(
				pos + Vector2(12, -11) if side_right else pos + Vector2(-24 - ts.x, -11),
				Vector2(ts.x + 12, 22))
			for _attempt in 16:
				var hit := false
				for r in placed:
					if r.intersects(box.grow(2)):
						box.position.y = r.end.y + 4
						hit = true
				if not hit:
					break
			placed.append(box)
			var anchor := Vector2(box.position.x if side_right else box.end.x, box.position.y + 11)
			draw_line(pos, anchor, Color(1, 1, 1, 0.35), 1.0, true)
			draw_rect(box, Color(0.055, 0.043, 0.086, 0.85))
			draw_string(font, box.position + Vector2(6, 16), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
			idx += 1


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if rig_def != null:
		_canvas_size = Vector2(rig_def.canvas_size)
		_center_local = _canvas_size * 0.5 - rig_def.feet_pivot
	_build_background()
	_build_stage()
	_build_overlay()
	_build_ui()
	resized.connect(_layout)
	_layout()


func _process(_delta: float) -> void:
	if _rig == null:
		return
	# Параллакс за курсором — только когда он над областью персонажа.
	var mouse := get_viewport().get_mouse_position()
	var stage_pos := _stage_panel.get_global_rect().position
	var char_rect := Rect2(stage_pos + Vector2(_area_left, _area_top), Vector2(_area_w, _area_h))
	var inside := char_rect.has_point(mouse)
	_rig.pointer_active = inside
	if inside:
		var cx := _area_left + _area_w * 0.5
		var cy := _area_top + _area_h * 0.5
		var local := mouse - stage_pos
		_rig.pointer_look = Vector2(
			clampf((local.x - cx) / (_area_w * 0.5), -1.0, 1.0),
			clampf((local.y - cy) / (_area_h * 0.5), -1.0, 1.0))


# --- Построение сцены -------------------------------------------------------

func _build_background() -> void:
	_bg = ColorRect.new()
	_bg.color = COL_BG
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_glow1 = _make_glow(Color(0.659, 0.333, 0.969, 0.16))
	_glow2 = _make_glow(Color(0.937, 0.267, 0.267, 0.10))
	add_child(_glow1)
	add_child(_glow2)


func _make_glow(color: Color) -> TextureRect:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([color, Color(color.r, color.g, color.b, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var rect := TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _build_stage() -> void:
	_stage_panel = Panel.new()
	_stage_panel.add_theme_stylebox_override("panel", _box(COL_STAGE, COL_BORDER, 1, 16))
	_stage_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stage_panel)

	_rig = SpriteRig.new()
	_rig.name = "Rig"
	_rig.rig_def = rig_def
	_stage_panel.add_child(_rig)

	_ref_card = Panel.new()
	_ref_card.add_theme_stylebox_override("panel", _box(Color(0.055, 0.043, 0.086, 0.65), Color(0.659, 0.333, 0.969, 0.28), 1, 14))
	_ref_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_panel.add_child(_ref_card)

	var ref_title := _make_label("REFERENCE (ORIGINAL)", 10, COL_MUTED)
	ref_title.name = "Title"
	ref_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ref_card.add_child(ref_title)

	_ref_tex = TextureRect.new()
	_ref_tex.name = "Image"
	if rig_def != null and rig_def.reference_texture != "" and ResourceLoader.exists(rig_def.reference_texture):
		_ref_tex.texture = load(rig_def.reference_texture)
	_ref_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ref_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_ref_tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_ref_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ref_card.add_child(_ref_tex)

	_stage_label = _make_label("LIVE 2.5D RIGGED ANIMATION", 10, COL_MUTED)
	_stage_label.add_theme_stylebox_override("normal", _box(Color(0.055, 0.043, 0.086, 0.75), Color(1, 1, 1, 0.08), 1, 10, 10, 4))
	_stage_panel.add_child(_stage_label)

	_hint = _make_label("Move cursor over character for 3D parallax", 10, COL_MUTED)
	_hint.add_theme_stylebox_override("normal", _box(Color(0.055, 0.043, 0.086, 0.65), Color(1, 1, 1, 0.06), 1, 10, 12, 4))
	_stage_panel.add_child(_hint)


func _build_overlay() -> void:
	_overlay = BoneOverlay.new()
	_overlay.rig = _rig
	_overlay.z_as_relative = false
	_overlay.z_index = 100
	_overlay.visible = false
	add_child(_overlay)


func _build_ui() -> void:
	# Весь UI — на CanvasLayer поверх оверлея костей.
	var ui_layer := CanvasLayer.new()
	ui_layer.layer = 1
	add_child(ui_layer)
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(ui)

	# Header
	_header = Panel.new()
	var header_style := _box(Color(0.055, 0.043, 0.086, 0.75), COL_BORDER, 0, 0)
	header_style.border_width_bottom = 1
	_header.add_theme_stylebox_override("panel", header_style)
	_header.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(_header)

	var rig_title := "2.5D Skeletal Breathing Rig"
	if rig_def != null and rig_def.display_name != "":
		rig_title = "%s — 2.5D Rig" % rig_def.display_name
	_header_title = _make_label(rig_title, 15, COL_TEXT)
	_header.add_child(_header_title)

	var layer_count := rig_def.layers.size() if rig_def != null else 0
	_badge = PanelContainer.new()
	_badge.add_theme_stylebox_override("panel", _box(Color(0.659, 0.333, 0.969, 0.18), Color(0.659, 0.333, 0.969, 0.4), 1, 10, 8, 3))
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_child(_make_label("%d Bones / 3D Parallax" % layer_count, 10, COL_VALUE))
	_header.add_child(_badge)

	_header_btns = HBoxContainer.new()
	_header_btns.add_theme_constant_override("separation", 8)
	_header.add_child(_header_btns)

	_btn_play = _make_button("Pause", true)
	_btn_play.button_pressed = true
	_btn_play.toggled.connect(_on_play_toggled)
	_header_btns.add_child(_btn_play)

	_btn_3d = _make_button("3D Depth", true)
	_btn_3d.button_pressed = true
	_btn_3d.toggled.connect(_on_3d_toggled)
	_header_btns.add_child(_btn_3d)

	_btn_bones = _make_button("Show Bones", true)
	_btn_bones.toggled.connect(_on_bones_toggled)
	_header_btns.add_child(_btn_bones)

	_btn_ref = _make_button("Reference", true)
	_btn_ref.button_pressed = _has_reference()
	_btn_ref.toggled.connect(_on_ref_toggled)
	_header_btns.add_child(_btn_ref)

	# Aside
	_aside = Panel.new()
	_aside.add_theme_stylebox_override("panel", _box(COL_PANEL, COL_BORDER, 1, 16))
	_aside.mouse_filter = Control.MOUSE_FILTER_STOP
	ui.add_child(_aside)

	_aside_scroll = ScrollContainer.new()
	_aside_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_aside_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	_aside.add_child(_aside_scroll)

	_aside_vbox = VBoxContainer.new()
	_aside_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_aside_vbox.add_theme_constant_override("separation", 14)
	_aside_scroll.add_child(_aside_vbox)

	# Presets
	var presets_box := VBoxContainer.new()
	presets_box.add_theme_constant_override("separation", 10)
	presets_box.add_child(_make_section_title("Presets"))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	presets_box.add_child(grid)
	for key in PRESET_ORDER:
		var def: Dictionary = PRESETS[key]
		var b := _make_button(str(def["label"]), true)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggled.connect(func(on: bool) -> void: _on_preset_toggled(key, b, on))
		grid.add_child(b)
		_preset_btns[key] = b
	(_preset_btns["calm"] as Button).set_pressed_no_signal(true)
	_aside_vbox.add_child(presets_box)

	# Rig Parameters
	var params_box := VBoxContainer.new()
	params_box.add_theme_constant_override("separation", 0)
	params_box.add_child(_make_section_title("Rig Parameters"))
	_sl_speed = _add_slider(params_box, "Breath Speed", 0.4, 2.6, 0.05, 1.0, func(v: float) -> void: _rig.breath_speed = v)
	_val_speed = _sl_speed.get_meta("value_label")
	_sl_depth = _add_slider(params_box, "Chest Depth", 0.2, 2.0, 0.05, 1.0, func(v: float) -> void: _rig.breath_depth = v)
	_val_depth = _sl_depth.get_meta("value_label")
	_sl_sway = _add_slider(params_box, "Hair & Arms Sway", 0.0, 2.0, 0.05, 1.0, func(v: float) -> void: _rig.sway_amount = v)
	_val_sway = _sl_sway.get_meta("value_label")
	_sl_3d = _add_slider(params_box, "3D Volume / Parallax", 0.0, 2.0, 0.05, 1.0, func(v: float) -> void: _rig.volume_3d = v)
	_val_3d = _sl_3d.get_meta("value_label")
	_sl_scale = _add_slider(params_box, "Character Scale", 0.5, 1.5, 0.05, 1.0, func(v: float) -> void: _rig.rig_scale = v)
	_val_scale = _sl_scale.get_meta("value_label")
	_aside_vbox.add_child(params_box)

	# Bone Hierarchy
	var bones_box := VBoxContainer.new()
	bones_box.add_theme_constant_override("separation", 6)
	bones_box.add_child(_make_section_title("Bone Hierarchy (FK + Z-Depth)"))
	if rig_def != null:
		var rows := rig_def.get_draw_order()
		for i in range(rows.size()):
			var layer: SpriteRigLayer = rows[i]
			bones_box.add_child(_make_bone_row(layer.key, "z: %d · depth: %d" % [layer.z_index, roundi(layer.depth)], PALETTE[i % PALETTE.size()]))
	_aside_vbox.add_child(bones_box)


func _has_reference() -> bool:
	return rig_def != null and rig_def.reference_texture != "" and ResourceLoader.exists(rig_def.reference_texture)


func _add_slider(parent: VBoxContainer, title: String, min_v: float, max_v: float, step: float, value: float, setter: Callable) -> HSlider:
	var block := VBoxContainer.new()
	block.add_theme_constant_override("separation", 6)
	parent.add_child(block)

	var head := HBoxContainer.new()
	block.add_child(head)
	var name_label := _make_label(title, 13, COL_TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(name_label)
	var value_label := _make_label(_fmt(value), 13, COL_VALUE)
	head.add_child(value_label)

	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step
	slider.value = value
	slider.focus_mode = Control.FOCUS_NONE
	slider.custom_minimum_size = Vector2(0, 18)
	slider.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var track := _box(Color(1, 1, 1, 0.12), Color(1, 1, 1, 0), 0, 3, 0, 2)
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", track)
	slider.add_theme_stylebox_override("grabber_area_highlight", track)
	var grabber := _make_grabber_tex()
	slider.add_theme_icon_override("grabber", grabber)
	slider.add_theme_icon_override("grabber_highlight", grabber)
	block.add_child(slider)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 8)
	block.add_child(spacer)

	slider.set_meta("value_label", value_label)
	slider.value_changed.connect(func(v: float) -> void:
		value_label.text = _fmt(v)
		if _syncing:
			return
		setter.call(v)
		_clear_active_preset())
	return slider


func _make_bone_row(key: String, z_text: String, color: Color) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _box(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.05), 1, 8, 9, 6))
	var hb := HBoxContainer.new()
	panel.add_child(hb)

	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.add_theme_stylebox_override("panel", _box(color, Color(0, 0, 0, 0), 0, 4))
	hb.add_child(dot)

	var name_label := _make_label(key, 12, COL_TEXT)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(name_label)

	hb.add_child(_make_label(z_text, 11, COL_MUTED))
	return panel


func _make_section_title(text: String) -> Label:
	var label := _make_label(text.to_upper(), 11, COL_MUTED)
	var box := StyleBoxEmpty.new()
	box.content_margin_bottom = 10
	label.add_theme_stylebox_override("normal", box)
	return label


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_button(text: String, toggle: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = toggle
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.add_theme_font_size_override("font_size", 13)
	b.add_theme_color_override("font_color", COL_TEXT)
	b.add_theme_color_override("font_hover_color", COL_TEXT)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
	b.add_theme_stylebox_override("normal", _box(Color(1, 1, 1, 0.06), COL_BORDER, 1, 8, 13, 7))
	b.add_theme_stylebox_override("hover", _box(Color(0.659, 0.333, 0.969, 0.18), Color(0.659, 0.333, 0.969, 0.5), 1, 8, 13, 7))
	b.add_theme_stylebox_override("pressed", _box(Color(0.659, 0.333, 0.969, 0.28), COL_ACCENT, 1, 8, 13, 7))
	b.add_theme_stylebox_override("hover_pressed", _box(Color(0.659, 0.333, 0.969, 0.34), COL_ACCENT, 1, 8, 13, 7))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	return b


func _box(bg: Color, border: Color, border_w: int, radius: int, pad_h: float = 0.0, pad_v: float = 0.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _make_grabber_tex() -> Texture2D:
	var size := 18
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var center := Vector2(size * 0.5 - 0.5, size * 0.5 - 0.5)
	var accent := Color(0.659, 0.333, 0.969)
	for y in size:
		for x in size:
			var dist := Vector2(x, y).distance_to(center)
			var a := clampf(8.5 - dist, 0.0, 1.0)
			if a <= 0.0:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var inner := clampf(6.5 - dist, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a).lerp(Color(accent.r, accent.g, accent.b, a), inner))
	return ImageTexture.create_from_image(img)


# --- Логика контролов -------------------------------------------------------

func _on_play_toggled(on: bool) -> void:
	_rig.playing = on
	_btn_play.text = "Pause" if on else "Play"


func _on_3d_toggled(on: bool) -> void:
	_rig.mode_3d = on


func _on_bones_toggled(on: bool) -> void:
	_overlay.visible = on


func _on_ref_toggled(on: bool) -> void:
	_show_ref = on
	_ref_card.visible = on
	_layout()


func _on_preset_toggled(key: String, button: Button, on: bool) -> void:
	if not on:
		# Активный пресет не снимается повторным кликом.
		button.set_pressed_no_signal(true)
		return
	for other_key in _preset_btns:
		if other_key != key:
			(_preset_btns[other_key] as Button).set_pressed_no_signal(false)
	var p: Dictionary = PRESETS[key]
	_rig.breath_speed = p["speed"]
	_rig.breath_depth = p["depth"]
	_rig.sway_amount = p["sway"]
	_sync_sliders()


func _clear_active_preset() -> void:
	for key in _preset_btns:
		(_preset_btns[key] as Button).set_pressed_no_signal(false)


func _sync_sliders() -> void:
	_syncing = true
	_sl_speed.value = _rig.breath_speed
	_sl_depth.value = _rig.breath_depth
	_sl_sway.value = _rig.sway_amount
	_sl_3d.value = _rig.volume_3d
	_val_speed.text = _fmt(_rig.breath_speed)
	_val_depth.text = _fmt(_rig.breath_depth)
	_val_sway.text = _fmt(_rig.sway_amount)
	_val_3d.text = _fmt(_rig.volume_3d)
	_sl_scale.value = _rig.rig_scale
	_val_scale.text = _fmt(_rig.rig_scale)
	_syncing = false


func _fmt(v: float) -> String:
	var s := "%.2f" % v
	if s.ends_with("0"):
		s = s.substr(0, s.length() - 1)
	return s + "x"


# --- Раскладка --------------------------------------------------------------

func _layout() -> void:
	if _stage_panel == null:
		return
	var vp := size
	_bg.position = Vector2.ZERO
	_bg.size = vp
	_glow1.position = Vector2(-vp.x * 0.15, -vp.y * 0.25)
	_glow1.size = Vector2(vp.x, vp.y)
	_glow2.position = Vector2(vp.x * 0.35, vp.y * 0.25)
	_glow2.size = Vector2(vp.x * 0.9, vp.y * 0.95)

	# Header
	_header.position = Vector2.ZERO
	_header.size = Vector2(vp.x, HEADER_H)
	_header_title.reset_size()
	_header_title.position = Vector2(24, (HEADER_H - _header_title.size.y) * 0.5)
	_badge.reset_size()
	_badge.position = Vector2(_header_title.position.x + _header_title.size.x + 12, (HEADER_H - _badge.size.y) * 0.5)
	_header_btns.reset_size()
	_header_btns.position = Vector2(vp.x - 24 - _header_btns.size.x, (HEADER_H - _header_btns.size.y) * 0.5)

	# Stage + aside
	var stage_pos := Vector2(MARGIN, HEADER_H + MARGIN)
	var stage_size := Vector2(maxf(320.0, vp.x - SIDE_W - MARGIN * 3), maxf(240.0, vp.y - HEADER_H - MARGIN * 2))
	_stage_panel.position = stage_pos
	_stage_panel.size = stage_size
	_aside.position = Vector2(vp.x - MARGIN - SIDE_W, HEADER_H + MARGIN)
	_aside.size = Vector2(SIDE_W, stage_size.y)
	_aside_scroll.position = Vector2(10, 12)
	_aside_scroll.size = Vector2(SIDE_W - 20, stage_size.y - 24)
	_aside_vbox.custom_minimum_size = Vector2(SIDE_W - 36, 0)

	# Reference card
	var ref_w := REF_W if (_show_ref and _has_reference()) else 0.0
	if _show_ref and _has_reference():
		_ref_card.visible = true
		_ref_card.position = Vector2(stage_size.x - 16 - REF_W, 16)
		_ref_card.size = Vector2(REF_W, stage_size.y - 32)
		var title := _ref_card.get_node("Title") as Label
		title.reset_size()
		title.position = Vector2(0, 8)
		title.size = Vector2(REF_W, title.size.y)
		_ref_tex.position = Vector2(10, 30)
		_ref_tex.size = Vector2(REF_W - 20, stage_size.y - 32 - 40)
	else:
		_ref_card.visible = false

	# Персонаж: вписываем холст по высоте в область слева от референса.
	_area_left = 12.0
	_area_top = 14.0
	_area_w = stage_size.x - ref_w - 48.0
	_area_h = stage_size.y - 56.0
	var scl := _area_h / _canvas_size.y
	var char_center := Vector2(_area_left + _area_w * 0.5, _area_top + _area_h * 0.5)
	_rig.set_rig_transform(char_center - _center_local * scl, scl)

	# Подписи на сцене
	_stage_label.reset_size()
	_stage_label.position = Vector2(16, 14)
	_hint.reset_size()
	_hint.position = Vector2((stage_size.x - _hint.size.x) * 0.5, stage_size.y - 14 - _hint.size.y)
