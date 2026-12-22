extends Node

## Изолированный визуальный макет диалогового HUD.
## F7 — открыть/закрыть, F8 — показать/скрыть выбор ответа.

const DEMO_CARD: ConfessionData = preload("res://data/confessions/day1_01_oldwoman.tres")
const SCREEN_MARGIN := 28.0

var _speaker: Sprite3D
var _layer: CanvasLayer
var _overlay: Control
var _dialogue_stack: VBoxContainer
var _speech_panel: PanelContainer
var _speech: Label
var _choice_panel: PanelContainer
var _reply_preview: Label
var _hint: Label
var _choices_visible := false
var _player: Node
var _previous_can_move := true
var _previous_look_enabled := true
var _previous_mouse_mode := Input.MOUSE_MODE_CAPTURED


func start_preview() -> void:
	var scene := get_tree().current_scene
	if scene == null:
		queue_free()
		return
	_player = get_tree().get_first_node_in_group("player")
	_previous_mouse_mode = Input.mouse_mode
	if _player:
		_previous_can_move = bool(_player.get("can_move"))
		_previous_look_enabled = bool(_player.get("_look_enabled"))
		if _player.has_method("set_look_enabled"):
			_player.set_look_enabled(false)
		if "can_move" in _player:
			_player.can_move = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_spawn_test_speaker(scene)
	_build_overlay()


func _exit_tree() -> void:
	if is_instance_valid(_player):
		if _player.has_method("set_look_enabled"):
			_player.set_look_enabled(_previous_look_enabled)
		if "can_move" in _player:
			_player.can_move = _previous_can_move
	Input.mouse_mode = _previous_mouse_mode


func _spawn_test_speaker(_scene: Node) -> void:
	var player := get_tree().get_first_node_in_group("player") as Node3D
	var camera := get_viewport().get_camera_3d()
	if player == null:
		return
	var forward := -player.global_basis.z
	if camera:
		forward = -camera.global_basis.z
	var feet := player.global_position + forward.normalized() * 2.2
	feet.y = player.global_position.y
	_speaker = Sprite3D.new()
	_speaker.name = "DialogueUiPreviewSpeaker"
	_speaker.texture = DEMO_CARD.silhouette_texture
	_speaker.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	_speaker.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	_speaker.pixel_size = DEMO_CARD.height / 256.0
	_speaker.global_position = feet
	if _speaker.texture:
		var rect := _speaker.texture.get_image().get_used_rect()
		if rect.size.y > 0:
			_speaker.pixel_size = DEMO_CARD.height / rect.size.y
			_speaker.offset.y = rect.size.y * 0.5
	add_child(_speaker)


func _build_overlay() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "DialogueUiPreviewLayer"
	_layer.layer = 120
	add_child(_layer)
	_overlay = Control.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_overlay)

	_hint = _outlined_label("UI TEST   F7 закрыть · F8 показать выбор", 13, Color("d6c7a8"), 5)
	_hint.position = Vector2(SCREEN_MARGIN, 18)
	_overlay.add_child(_hint)

	# Плоские субтитры внизу экрана: без привязки к NPC и без движения за камерой.
	_speech_panel = _make_panel()
	_speech_panel.custom_minimum_size = Vector2(1040, 0)
	_speech_panel.size = Vector2(1040, 0)
	_speech_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(_speech_panel)
	_dialogue_stack = VBoxContainer.new()
	_dialogue_stack.custom_minimum_size = Vector2(1008, 0)
	_dialogue_stack.add_theme_constant_override("separation", 0)
	_dialogue_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speech_panel.add_child(_dialogue_stack)
	_speech = _outlined_label("Я давно не была на исповеди. Поставите, отче, свечу?", 23, Color("fffaf0"), 8)
	_speech.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speech.custom_minimum_size.x = 1008
	_dialogue_stack.add_child(_speech)

	# Выбор появляется отдельно, только в фазе ответа, в духе референса.
	_choice_panel = _make_panel()
	_choice_panel.custom_minimum_size = Vector2(1040, 0)
	_choice_panel.size = Vector2(1040, 0)
	_choice_panel.visible = false
	_overlay.add_child(_choice_panel)
	var choices := VBoxContainer.new()
	choices.add_theme_constant_override("separation", 2)
	_choice_panel.add_child(choices)
	var ask := _make_choice_button("Что заставило вас прийти сегодня?")
	ask.pressed.connect(func(): _set_demo_reply("Что заставило вас прийти сегодня?"))
	choices.add_child(ask)
	var bless := _make_choice_button("Я выслушаю вас.")
	bless.pressed.connect(func(): _set_demo_reply("Я выслушаю вас."))
	choices.add_child(bless)

	_reply_preview = _outlined_label("", 18, Color("fffaf0"), 8)
	_reply_preview.custom_minimum_size = Vector2(1040, 0)
	_reply_preview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reply_preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_overlay.add_child(_reply_preview)


func _outlined_label(text: String, font_size: int, color: Color, outline: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.98))
	label.add_theme_constant_override("outline_size", outline)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _make_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.015, 0.015, 0.015, 0.68)
	style.border_color = Color(0, 0, 0, 0)
	style.set_border_width_all(0)
	style.set_corner_radius_all(0)
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	panel.add_theme_stylebox_override("panel", style)
	return panel


func _make_choice_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.custom_minimum_size.y = 44
	button.flat = true
	button.add_theme_font_size_override("font_size", 20)
	button.add_theme_color_override("font_color", Color("fffaf0"))
	button.add_theme_color_override("font_hover_color", Color("a9dcff"))
	button.add_theme_color_override("font_pressed_color", Color("a9dcff"))
	button.add_theme_color_override("font_focus_color", Color("a9dcff"))
	return button


func _process(_delta: float) -> void:
	var viewport_size := get_viewport().get_visible_rect().size
	var width := 1040.0
	var x := (viewport_size.x - width) * 0.5
	_speech_panel.position = Vector2(maxf(SCREEN_MARGIN, x), viewport_size.y * 0.70)
	_choice_panel.position = Vector2(maxf(SCREEN_MARGIN, x), viewport_size.y * 0.80)
	_reply_preview.position = Vector2(maxf(SCREEN_MARGIN, x), viewport_size.y * 0.665)


func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F7:
		queue_free()
	elif event.keycode == KEY_F8:
		_choices_visible = not _choices_visible
		_choice_panel.visible = _choices_visible
		_hint.text = "UI TEST   F7 закрыть · F8 скрыть выбор" if _choices_visible else "UI TEST   F7 закрыть · F8 показать выбор"
		get_viewport().set_input_as_handled()
	elif _choices_visible and event.keycode in [KEY_1, KEY_KP_1]:
		_set_demo_reply("Что заставило вас прийти сегодня?")
		get_viewport().set_input_as_handled()
	elif _choices_visible and event.keycode in [KEY_2, KEY_KP_2]:
		_set_demo_reply("Я выслушаю вас.")
		get_viewport().set_input_as_handled()


func _set_demo_reply(text: String) -> void:
	_reply_preview.text = "Ваш ответ: " + text
