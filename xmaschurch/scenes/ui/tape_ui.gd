extends RefCounted
## Gameplay type, palette and controls. No reference-game images or fonts.
const BODY := preload("res://assets/ui/fonts/Inter.ttf")
const DISPLAY := BODY
const INK := Color("#f4f4f4")
const DIM := Color("#bcbcbc")
const EMPHASIS := Color("#e2e2e2")
const EDGE := Color("#555555")
const BLACK := Color.BLACK
const BACKING := preload("res://scenes/ui/tape_backing.gd")
const CHOICE_REVEAL := preload("res://scenes/ui/tape_choice_reveal.gd")
const TEXT_BACKING := BACKING.TEXT_BACKING
const SUBTITLE_PT := 24
const HERO_THOUGHT := "ГГ · мысль"
const SHADOW := Color.BLACK
static var _heavy: FontVariation


static func is_hero_speaker(speaker: String) -> bool:
	return speaker.strip_edges() in ["ГГ", HERO_THOUGHT]


static func heavy() -> Font:
	if not _heavy:
		_heavy = FontVariation.new()
		_heavy.base_font = DISPLAY
		_heavy.variation_opentype = {"wght": 620}
	return _heavy


static func type(label: Label, pt: int, col := INK, display := false, outlined := true) -> void:
	label.add_theme_font_override("font", heavy() if display else BODY)
	label.add_theme_font_size_override("font_size", pt)
	label.add_theme_color_override("font_color", col)
	label.add_theme_color_override("font_outline_color", SHADOW)
	label.add_theme_constant_override("outline_size", 3 if outlined else 0)
	label.add_theme_constant_override("line_spacing", 2)


static func rich(label: RichTextLabel, pt: int, col := INK, display := false) -> void:
	var font := heavy() if display else BODY
	for item in ["normal_font", "bold_font", "italics_font", "bold_italics_font"]:
		label.add_theme_font_override(item, font)
	for item in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size"]:
		label.add_theme_font_size_override(item, pt)
	label.add_theme_color_override("default_color", col)
	label.add_theme_color_override("font_outline_color", SHADOW)
	label.add_theme_constant_override("outline_size", 3)
	label.add_theme_constant_override("line_separation", 3)


static var _semibold: FontVariation

static func style_spoken_caption(control: Control) -> void:
	if not _semibold:
		_semibold = FontVariation.new()
		_semibold.base_font = BODY
		_semibold.variation_opentype = {"weight": 600}
	var pt := roundi(SUBTITLE_PT * TapePreferences.text_scale * reading_density(control))
	if control is RichTextLabel:
		rich(control, pt, INK)
		for key in ["normal_font","bold_font","italics_font","bold_italics_font"]:
			control.add_theme_font_override(key, _semibold)
		control.add_theme_constant_override("line_separation", 8)
	elif control is Label:
		type(control, pt, INK)
		control.add_theme_font_override("font", _semibold)
		control.add_theme_constant_override("line_spacing", 8)


static func style_speaker(control: Control) -> void:
	var pt := roundi(16 * TapePreferences.text_scale * reading_density(control))
	if control is RichTextLabel:
		rich(control, pt, EMPHASIS, true)
		control.add_theme_stylebox_override("normal", panel(Color.TRANSPARENT, Color.TRANSPARENT, Vector2(9, 4)))
	elif control is Label:
		type(control, pt, EMPHASIS, true)


static func panel(fill: Color, border := Color.TRANSPARENT, pad := Vector2(0, 0)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1 if border.a > 0 else 0)
	style.content_margin_left = pad.x
	style.content_margin_right = pad.x
	style.content_margin_top = pad.y
	style.content_margin_bottom = pad.y
	return style


static func button(btn: Button, pt := 18, choice := false) -> void:
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.custom_minimum_size.y = 34.0 if choice else 44.0
	btn.add_theme_font_override("font", BODY)
	btn.add_theme_font_size_override("font_size", pt)
	btn.add_theme_color_override("font_color", EMPHASIS if choice else INK)
	btn.add_theme_color_override("font_disabled_color", DIM.darkened(.4))
	btn.add_theme_color_override("font_hover_color", INK)
	btn.add_theme_color_override("font_focus_color", INK if choice else EMPHASIS)
	btn.add_theme_color_override("font_pressed_color", EMPHASIS)
	btn.add_theme_color_override("font_outline_color", SHADOW)
	btn.add_theme_constant_override("outline_size", 4)
	var resting := panel(Color.TRANSPARENT, Color.TRANSPARENT, Vector2(9,4))
	btn.add_theme_stylebox_override("normal", resting)
	btn.add_theme_stylebox_override("disabled", resting)
	btn.add_theme_stylebox_override("hover", panel(Color("#242424"), Color.TRANSPARENT, Vector2(9,4)))
	btn.add_theme_stylebox_override("pressed", panel(Color("#373737"), Color.TRANSPARENT, Vector2(9,4)))
	var focus := panel(Color.TRANSPARENT, Color("#dddddd"), Vector2(9,4))
	focus.set_border_width_all(0)
	focus.border_width_left = 0 if choice else 2
	btn.add_theme_stylebox_override("focus", focus)


static func reading_density(control: Control) -> float:
	var width := control.get_viewport_rect().size.x
	return clampf(.75 * width / maxf(1.0, control.get_window().size.x), 1.0, 1.4)


static func dialogue_width(control: Control) -> float:
	# Let a narrow physical window use more screen width rather than making
	# the conversation a tall wall over the face at larger text settings.
	return lerpf(.90, .73, smoothstep(620.0, 960.0, float(control.get_window().size.x)))


static func choice_button(btn: Button, text: String, max_width := 0.0, dialogue := false) -> void:
	var density := reading_density(btn)
	var pt := roundi(20 * TapePreferences.text_scale * density)
	button(btn, pt, true)
	btn.text = text
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var spacing := StyleBoxEmpty.new()
	spacing.content_margin_left = 30.0
	spacing.content_margin_right = 12.0
	spacing.content_margin_top = 4.0
	spacing.content_margin_bottom = 4.0
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		btn.add_theme_stylebox_override(state, spacing)
	btn.add_theme_color_override("font_disabled_color", Color("#909090"))
	btn.custom_minimum_size = Vector2(120, 40 * density)
	var marker := ColorRect.new()
	marker.name = "SelectionSquare"
	marker.color = Color.WHITE
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.anchor_top = .5
	marker.anchor_bottom = .5
	marker.offset_left = 11
	marker.offset_right = 18
	marker.offset_top = -3.5
	marker.offset_bottom = 3.5
	marker.visible = btn.has_focus()
	btn.add_child(marker)
	btn.focus_entered.connect(marker.show)
	btn.focus_exited.connect(marker.hide)
	btn.mouse_entered.connect(func():
		if not btn.disabled: btn.grab_focus()
	)
	_fit_choice(btn, max_width, dialogue)
	var viewport := btn.get_viewport()
	var fit := func(): _fit_choice(btn, max_width, dialogue)
	viewport.size_changed.connect(fit)
	TapePreferences.changed.connect(fit)
	btn.tree_exiting.connect(func():
		viewport.size_changed.disconnect(fit)
		TapePreferences.changed.disconnect(fit)
	, CONNECT_ONE_SHOT)


static func _fit_choice(btn: Button, max_width: float, dialogue: bool) -> void:
	var density := reading_density(btn)
	var pt := roundi(20 * TapePreferences.text_scale * density)
	btn.add_theme_font_size_override("font_size", pt)
	var screen_width := btn.get_viewport_rect().size.x
	var width_fraction := dialogue_width(btn) if dialogue else .49
	var available := maxf(120.0, screen_width * width_fraction - (18.0 if max_width <= 0.0 else max_width))
	var natural := BODY.get_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, -1, pt).x
	var width := clampf(natural + 42.0, 120.0, available)
	var text_block := BODY.get_multiline_string_size(btn.text, HORIZONTAL_ALIGNMENT_LEFT, width - 42.0, pt)
	btn.custom_minimum_size = Vector2(ceilf(width)+1.0, maxf(40.0 * density, ceilf(text_block.y) + 12.0))


static func vertical_navigation(controls: Array[Control]) -> void:
	for i in controls.size():
		var above := controls[maxi(i - 1,0)]
		var below := controls[mini(i + 1,controls.size() - 1)]
		controls[i].focus_neighbor_top = controls[i].get_path_to(above)
		controls[i].focus_neighbor_bottom = controls[i].get_path_to(below)
		controls[i].focus_previous = controls[i].get_path_to(above)
		controls[i].focus_next = controls[i].get_path_to(below)


static func focus_if_live(instance_id: int) -> void:
	var control := instance_from_id(instance_id) as Control
	if is_instance_valid(control) and control.is_inside_tree() and control.is_visible_in_tree():
		control.grab_focus()


static func back_label(label: Control, _centered := false, phrases := false) -> void:
	if not label.has_node("PlainBlack"):
		var back := Control.new()
		back.set_script(BACKING)
		back.name = "PlainBlack"
		back.group_phrases = phrases
		label.add_child(back)


static func prompt(label: Label, y := .69) -> void:
	label.anchor_left = .16
	label.anchor_right = .84
	label.anchor_top = y
	label.anchor_bottom = y
	label.offset_left = 0
	label.offset_right = 0
	label.offset_top = -18
	label.offset_bottom = 18
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	type(label, 18, INK, false)
	back_label(label, true)


static func subtitle(label: Label) -> void:
	fit_caption_width(label)
	label.anchor_top = 1
	label.anchor_bottom = 1
	label.offset_left = 0
	label.offset_right = 0
	label.offset_top = -163
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	label.offset_bottom = -88
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	style_spoken_caption(label)
	back_label(label, false)


static func fit_caption_width(control: Control) -> void:
	var half_width := dialogue_width(control) * .5
	control.anchor_left = .5 - half_width
	control.anchor_right = .5 + half_width


static func meter(bar: ProgressBar) -> void:
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", panel(BLACK))
	bar.add_theme_stylebox_override("fill", panel(Color("#dedede")))


static func label(text: String, pt: int, col := INK, display := false) -> Label:
	var result := Label.new()
	result.text = text
	type(result, pt, col, display)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result


static func choices(owner: Node, line: String, rows: Array, enter_focus := true, speaker := "") -> CanvasLayer:
	var layer := CHOICE_REVEAL.new()
	layer.name = "NarrativeChoices"
	layer.layer = 27
	owner.add_child(layer)
	var root := Control.new()
	root.name = "ChoiceRoot"
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(root)
	var holder := PanelContainer.new()
	holder.name = "BlackBacking"
	holder.anchor_top = 1
	holder.anchor_bottom = 1
	holder.offset_top = -164
	holder.offset_bottom = -70
	holder.grow_vertical = Control.GROW_DIRECTION_BEGIN
	holder.add_theme_stylebox_override("panel", panel(Color.TRANSPARENT, Color.TRANSPARENT, Vector2(9,4)))
	root.add_child(holder)
	var stack := VBoxContainer.new()
	stack.name = "Choices"
	stack.alignment = BoxContainer.ALIGNMENT_END
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 9)
	holder.add_child(stack)
	var speaker_badge: Label
	if not speaker.is_empty() and not is_hero_speaker(speaker):
		speaker_badge = label(speaker, 16, EMPHASIS, true)
		speaker_badge.name = "Speaker"
		stack.add_child(speaker_badge)
	var spoken := label(line if is_hero_speaker(speaker) else BACKING.spaced_pairs(line), SUBTITLE_PT, INK)
	spoken.name = "Caption"
	if speaker == HERO_THOUGHT:
		spoken.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(spoken)
	stack.add_child(Control.new())
	var fit_caption := func():
		fit_caption_width(holder)
		style_spoken_caption(spoken)
		if is_instance_valid(speaker_badge):
			style_speaker(speaker_badge)
	fit_caption.call()
	var viewport := spoken.get_viewport()
	viewport.size_changed.connect(fit_caption)
	TapePreferences.changed.connect(fit_caption)
	spoken.tree_exiting.connect(func():
		viewport.size_changed.disconnect(fit_caption)
		TapePreferences.changed.disconnect(fit_caption)
	, CONNECT_ONE_SHOT)
	if not is_hero_speaker(speaker):
		back_label(spoken, false, true)
	var focus: Button
	var nav: Array[Control] = []
	for index in rows.size():
		var option := Button.new()
		option.name = "Response%02d" % index
		stack.add_child(option)
		choice_button(option, rows[index][0] as String, 18.0, true)
		var action: Callable = rows[index][1]
		option.pressed.connect(func():
			if layer.visible:
				layer.hide()
				action.call()
		)
		nav.append(option)
		if index == 0:
			focus = option
	vertical_navigation(nav)
	layer.stage(spoken, nav, focus if enter_focus else null)
	return layer
