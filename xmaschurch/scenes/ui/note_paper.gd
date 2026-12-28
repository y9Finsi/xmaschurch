extends RefCounted
## The paper readers share this local skin. It does not change the gameplay UI theme.

enum Kind { NOTE, JOURNAL, DRAMATIC }

const NOTE_SHEET := preload("res://assets/ui/note_paper/paper12.png")
const JOURNAL_SHEET := preload("res://assets/ui/note_paper/paper13.png")
const DRAMATIC_SHEET := preload("res://assets/ui/note_paper/paper2.png")
const BODY_FONT := preload("res://assets/ui/note_paper/Shantell_Sans-Normal-Regular.ttf")
const EMPHASIS_FONT := preload("res://assets/ui/note_paper/Shantell_Sans-Normal-Medium.ttf")
const INK := Color("#302319")
const MUTED := Color("#574432")
const EDGE := Color("#725739")
const RULE := Color("#967a53bb")
const NOTE_SIZE := Vector2(684, 490)
const JOURNAL_SIZE := Vector2(700, 530)
const PAPER_EDGE_PATCH := 70.0


static func sheet(kind: Kind) -> StyleBoxTexture:
	var page := StyleBoxTexture.new()
	match kind:
		Kind.JOURNAL:
			page.texture = JOURNAL_SHEET
		Kind.DRAMATIC:
			page.texture = DRAMATIC_SHEET
		_:
			page.texture = NOTE_SHEET
	# Keep the actual paper edge intact instead of scaling the tears with the center.
	page.set_texture_margin_all(PAPER_EDGE_PATCH)
	return page


static func size_sheet(panel: Panel, viewport_size: Vector2, preferred: Vector2, density: float) -> Vector2:
	var gap := (viewport_size * 0.06).clamp(Vector2(14, 14), Vector2(42, 42))
	var frame := (preferred * density).min((viewport_size - gap).max(Vector2.ZERO))
	panel.offset_left = -frame.x * 0.5
	panel.offset_right = frame.x * 0.5
	panel.offset_top = -frame.y * 0.5
	panel.offset_bottom = frame.y * 0.5
	panel.pivot_offset = frame * 0.5
	return frame


static func fit_margins(margin: MarginContainer, frame: Vector2, kind: Kind) -> void:
	var reference := JOURNAL_SIZE if kind == Kind.JOURNAL else NOTE_SIZE
	var inset := Vector4(44, 35, 44, 35)
	match kind:
		Kind.JOURNAL:
			inset = Vector4(74, 95, 96, 90)
		Kind.DRAMATIC:
			inset = Vector4(110, 100, 52, 35)
	# Ink stays on opaque paper even where these two prints have missing corners.
	var edges := Vector2.ONE * 2.0 * PAPER_EDGE_PATCH
	var center_scale := (frame - edges).max(Vector2.ZERO) / (reference - edges)
	margin.add_theme_constant_override("margin_left", _fit_inset(inset.x, center_scale.x))
	margin.add_theme_constant_override("margin_top", _fit_inset(inset.y, center_scale.y))
	margin.add_theme_constant_override("margin_right", _fit_inset(inset.z, center_scale.x))
	margin.add_theme_constant_override("margin_bottom", _fit_inset(inset.w, center_scale.y))


static func _fit_inset(inset: float, scale: float) -> int:
	return roundi(minf(inset, PAPER_EDGE_PATCH) + maxf(0.0, inset - PAPER_EDGE_PATCH) * scale)


static func type(label: Label, pt: int, color: Color = INK, emphasis: bool = false) -> void:
	label.add_theme_font_override("font", EMPHASIS_FONT if emphasis else BODY_FONT)
	label.add_theme_font_size_override("font_size", maxi(pt, 1))
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 0)


static func rule() -> ColorRect:
	var line := ColorRect.new()
	line.color = RULE
	line.custom_minimum_size.y = 1.0
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line


static func _tab(fill: Color, border: Color, pad: Vector2, border_width: int = 1) -> StyleBoxFlat:
	var tab := StyleBoxFlat.new()
	tab.bg_color = fill
	tab.border_color = border
	tab.set_border_width_all(border_width)
	tab.set_corner_radius_all(4)
	tab.content_margin_left = pad.x
	tab.content_margin_right = pad.x
	tab.content_margin_top = pad.y
	tab.content_margin_bottom = pad.y
	return tab


static func button(control: Button, density: float, text_scale: float) -> void:
	control.add_theme_font_override("font", EMPHASIS_FONT)
	control.add_theme_font_size_override("font_size", roundi(20.0 * density * clampf(text_scale, 1.0, 1.20)))
	control.add_theme_constant_override("outline_size", 0)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		control.add_theme_color_override(state, INK)
	control.add_theme_color_override("font_disabled_color", MUTED)
	var pad := Vector2(17, 7) * density
	control.add_theme_stylebox_override("normal", _tab(Color("#e4d2aa"), EDGE, pad))
	control.add_theme_stylebox_override("hover", _tab(Color("#f2e4c7"), EDGE, pad))
	control.add_theme_stylebox_override("pressed", _tab(Color("#c8ac7d"), EDGE, pad))
	control.add_theme_stylebox_override("hover_pressed", _tab(Color("#c8ac7d"), EDGE, pad))
	control.add_theme_stylebox_override("disabled", _tab(Color("#e5daca"), Color("#ab9577"), pad))
	var focus := _tab(Color.TRANSPARENT, INK, pad, 2)
	focus.expand_margin_left = 2
	focus.expand_margin_right = 2
	focus.expand_margin_top = 2
	focus.expand_margin_bottom = 2
	control.add_theme_stylebox_override("focus", focus)
	control.custom_minimum_size = Vector2(roundi(115.0 * density), roundi(44.0 * density))


static func style_scroll(scroll: ScrollContainer) -> void:
	var bar := scroll.get_v_scroll_bar()
	var pad := Vector2(5, 0)
	bar.add_theme_stylebox_override("scroll", _tab(Color("#b6a58a66"), Color.TRANSPARENT, pad, 0))
	bar.add_theme_stylebox_override("grabber", _tab(Color("#796044"), Color.TRANSPARENT, pad, 0))
	bar.add_theme_stylebox_override("grabber_highlight", _tab(INK, Color.TRANSPARENT, pad, 0))
	bar.add_theme_stylebox_override("grabber_pressed", _tab(INK, Color.TRANSPARENT, pad, 0))


static func is_pad_back(event: InputEvent) -> bool:
	return event is InputEventJoypadButton and event.pressed and (
		event.button_index == JOY_BUTTON_B or event.is_action_pressed(&"ui_cancel"))


static func is_pad_accept(event: InputEvent) -> bool:
	return event is InputEventJoypadButton and event.pressed and (
		event.button_index == JOY_BUTTON_A or event.is_action_pressed(&"ui_accept"))


static func scroll_with(event: InputEvent, bar: ScrollBar, density: float) -> bool:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_UP: bar.value -= 35.0 * density
			KEY_DOWN: bar.value += 35.0 * density
			KEY_PAGEUP: bar.value -= bar.page * 0.9
			KEY_PAGEDOWN: bar.value += bar.page * 0.9
			KEY_HOME: bar.value = bar.min_value
			KEY_END: bar.value = bar.max_value - bar.page
			_: return false
		return true
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if event.is_action_pressed(&"ui_up"):
			bar.value -= 68.0 * density
			return true
		if event.is_action_pressed(&"ui_down"):
			bar.value += 68.0 * density
			return true
	return false
