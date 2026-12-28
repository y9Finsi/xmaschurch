extends Node
## A paused, collision-free photography camera, not a flying player.
signal return_to_locations

const SCHEMA_VERSION := 1
const PixelDither := preload("res://scripts/pixel_dither.gd")
const PIXEL_MODE_LABELS := ["RGB • без палитры", "Палитра • ближайший цвет"]
const PIXEL_PALETTE_LABELS := ["EGA • 16 цветов", "Серый • 16 цветов", "Своя HEX-палитра"]
const OPTICS_LABELS := ["Авто (сцена)", "День • улица", "День • интерьер", "Вечер • улица", "Вечер • интерьер",
	"Ночь • улица", "Ночь • интерьер", "Сон • улица", "Сон • интерьер"]
const OPTICS_KEYS := ["auto", "day_outside", "day_inside", "evening_outside", "evening_inside",
	"night_outside", "night_inside", "dream_outside", "dream_inside"]
const LUT_KEYS := ["scene", "off", "world", "dream"]
const LUT_LABELS := ["Как в сцене", "Без LUT", "Общий мир", "Сны"]

var active := false
var flying := false
var camera: Camera3D
var _source: Camera3D
var _scene: Node
var _source_path := ""
var _previous_pause := false
var _previous_mouse := Input.MOUSE_MODE_VISIBLE
var _hud: CanvasLayer
var _hud_visible := false
var _original_environment: Environment
var _preview_environment: Environment
var _original_attributes: CameraAttributes
var _inherited_attributes: CameraAttributes
var _controls: Dictionary = {}
var _optics := Vector4(4., 80., 400., 20.33)
var _preset := "auto"
var _manual_optics := false
var _manual_grain := false
var _copy_until_ms := 0
var _initial_fov := 75.0
var _initial_auto: Dictionary
var _speed := 4.0
var _boost := 4.0
var _velocity := Vector3.ZERO
var _refreshing := false
var _layer: CanvasLayer
var _panel: PanelContainer
var _banner: Label
var _status: Label
var _values: Dictionary = {}
var _pixel_palette_key := "ega16"
var _pixel_palette: Array = []
var _pixel_palette_input: TextEdit
var _pixel_swatch_row: HFlowContainer
var _pixel_message: Label


static func available() -> bool:
	return OS.is_debug_build()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)


func start(player: Node3D) -> bool:
	if not available() or active or SceneHandoff.busy:
		return false
	var source := get_viewport().get_camera_3d()
	var scene := get_tree().current_scene
	if not is_instance_valid(source) or not is_instance_valid(scene) or scene.scene_file_path.begins_with("res://scenes/ui/"):
		return false
	_source = source
	_source_path = str(scene.get_path_to(source)) if scene.is_ancestor_of(source) else str(source.get_path())
	_scene = scene
	_previous_pause = get_tree().paused
	_previous_mouse = Input.mouse_mode
	get_tree().paused = true
	_scene.tree_exiting.connect(_scene_exiting, CONNECT_ONE_SHOT)

	# Nothing is parented to the player or moved in the physics world.
	# Capture the real viewport camera (including PhantomCamera's pose).
	camera = Camera3D.new()
	camera.name = "FreePhotoCamera"
	camera.projection = source.projection
	camera.keep_aspect = source.keep_aspect
	camera.fov = source.fov
	camera.size = source.size
	camera.frustum_offset = source.frustum_offset
	camera.near = source.near
	camera.far = source.far
	camera.cull_mask = source.cull_mask
	camera.compositor = source.compositor
	_original_environment = source.environment.duplicate() as Environment if source.environment != null else null
	camera.environment = _original_environment
	_original_attributes = source.attributes.duplicate() as CameraAttributes if source.attributes != null else null
	_inherited_attributes = source.get_world_3d().camera_attributes
	camera.attributes = _original_attributes
	add_child(camera)
	camera.global_transform = source.get_camera_transform()
	camera.reset_physics_interpolation()
	camera.make_current()
	_initial_fov = camera.fov
	_initial_auto = WorldCameraLook.camera_lab_auto()
	if is_instance_valid(player):
		_hud = player.get_node_or_null("CanvasLayer") as CanvasLayer
		if is_instance_valid(_hud):
			_hud_visible = _hud.visible
			_hud.hide()
	active = true
	_build_panel()
	reset_pixel_dither(false)
	reset_profile()
	set_flying(false)
	set_process(true)
	return true


func _scene_exiting() -> void:
	stop(false)


func stop(restore_camera := true) -> void:
	if not active:
		return
	active = false
	flying = false
	set_process(false)
	if is_instance_valid(_scene) and _scene.tree_exiting.is_connected(_scene_exiting):
		_scene.tree_exiting.disconnect(_scene_exiting)
	if restore_camera and is_instance_valid(_source) and _source.is_inside_tree():
		_source.make_current()
	elif is_instance_valid(camera):
		camera.clear_current(false)
	WorldCameraLook.clear_camera_lab_preview(camera)
	if is_instance_valid(camera):
		remove_child(camera)
		camera.queue_free()
	camera = null
	if is_instance_valid(_hud):
		_hud.visible = _hud_visible
	_hud = null
	if is_instance_valid(_layer):
		remove_child(_layer)
		_layer.queue_free()
	_layer = null
	_controls.clear()
	_values.clear()
	_pixel_palette.clear()
	_pixel_palette_input = null
	_pixel_swatch_row = null
	_pixel_message = null
	_scene = null
	_source = null
	_original_environment = null
	_preview_environment = null
	_original_attributes = null
	_inherited_attributes = null
	_velocity = Vector3.ZERO
	get_tree().paused = _previous_pause
	Input.mouse_mode = _previous_mouse


func route_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var code: Key = event.keycode if event.keycode != 0 else event.physical_keycode
		match code:
			KEY_ESCAPE:
				stop()
				get_viewport().set_input_as_handled()
				return
			KEY_F1:
				stop()
				return_to_locations.emit()
				get_viewport().set_input_as_handled()
				return
			KEY_TAB:
				set_flying(not flying)
				get_viewport().set_input_as_handled()
				return
	if flying:
		if event is InputEventMouseMotion:
			var r := camera.rotation
			r.y -= event.relative.x * .0025
			r.x = clampf(r.x - event.relative.y * .0025, deg_to_rad(-89.5), deg_to_rad(89.5))
			camera.rotation = r
		get_viewport().set_input_as_handled()


func set_flying(value: bool) -> void:
	if not active:
		return
	flying = value
	_velocity = Vector3.ZERO
	_panel.visible = not flying
	_banner.visible = flying
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if flying else Input.MOUSE_MODE_VISIBLE
	var focus := get_viewport().gui_get_focus_owner()
	if flying and is_instance_valid(focus):
		focus.release_focus()


func _process(delta: float) -> void:
	if not active:
		return
	if not is_instance_valid(camera) or not is_instance_valid(_source) or _scene != get_tree().current_scene:
		stop(false)
		return
	if SceneHandoff.busy:
		stop(get_viewport().get_camera_3d() == camera)
		return
	# A cinematic may have reclaimed the viewport; relinquish cleanly, never
	# fight its camera. Reset the paused tree before any requested handoff.
	if get_viewport().get_camera_3d() != camera:
		stop(false)
		return
	if flying:
		if not get_window().has_focus() and DisplayServer.get_name() != "headless":
			set_flying(false)
			return
		var forward := -camera.global_basis.z * (float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
		var strafe := camera.global_basis.x * (float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)))
		var elevation := Vector3.UP * (float(Input.is_physical_key_pressed(KEY_SPACE)) - float(Input.is_physical_key_pressed(KEY_CTRL)))
		var target := (forward + strafe + elevation).limit_length() * _speed
		if Input.is_physical_key_pressed(KEY_SHIFT):
			target *= _boost
		_velocity = _velocity.lerp(target, 1.0 - exp(-delta * 12.0))
		camera.global_position += _velocity * delta
	else:
		_update_status()


func _build_panel() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "CameraLabUI"
	_layer.layer = 106
	add_child(_layer)
	# Full-screen input shield prevents paused/always GUI beneath from seeing
	# clicks. Transparent; the left half stays unobscured for live preview.
	var shield := Control.new()
	_layer.add_child(shield)
	shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shield.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel = PanelContainer.new()
	shield.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	_panel.offset_left = -425
	_panel.offset_right = -12
	_panel.offset_top = 12
	_panel.offset_bottom = -12
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	_panel.add_child(margin)
	var root := VBoxContainer.new()
	margin.add_child(root)
	var heading := Label.new()
	heading.text = "DEBUG • Фоторежим / Noclip"
	heading.add_theme_font_size_override("font_size", 22)
	root.add_child(heading)
	var info := Label.new()
	info.text = "Мир на паузе, игрок остаётся на месте.\nTab — полёт/настройки · Esc — в игру · F1 — локации"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(info)
	var pixel_jump := Button.new()
	pixel_jump.name = "PixelDitherShortcut"
	pixel_jump.text = "PixelDither ↓"
	pixel_jump.tooltip_text = "Отдельные настройки пикселизации, dither и палитры"
	root.add_child(pixel_jump)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var fields := VBoxContainer.new()
	fields.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(fields)
	_section(fields, "Объектив и оптика")
	_choice(fields, "preset", "Профиль", OPTICS_LABELS, _preset_changed)
	_slider(fields, "iso", "ISO", 50, 6400, 1, _optics_changed)
	_slider(fields, "fstop", "Диафрагма f/", 1, 16, .01, _optics_changed)
	_slider(fields, "shutter", "Выдержка 1/с", 1, 1000, 1, _optics_changed)
	_slider(fields, "base_ev", "Калибровка EV", 12, 30, .01, _optics_changed)
	_slider(fields, "ev_trim", "Экспозиция ± EV", -3, 3, .01, _apply_preview)
	_check(fields, "auto_grain", "Зерно от оптики (авто)", _auto_grain_changed)
	_slider(fields, "grain", "Зерно (ампл.)", 0, .12, .0001, _grain_changed)
	_slider(fields, "vignette", "Виньетка", 0, 1, .01, _apply_preview)
	_slider(fields, "fov", "FOV (°)", 20, 120, .1, _fov_changed)
	_section(fields, "Цвет и глубина резкости")
	_choice(fields, "lut", "LUT", LUT_LABELS, _lut_changed)
	_slider(fields, "lut_strength", "Сила выбранного LUT", 0, 1, .01, _apply_preview)
	# DOF belongs to a private CameraAttributesPractical resource, never the
	# shared world CameraAttributes. Compatibility renderer has no DOF.
	_check(fields, "dof_far", "DOF: дальний план", _dof_changed)
	_slider(fields, "far_distance", "Дальний фокус (м)", .1, 120, .1, _dof_changed)
	_slider(fields, "far_transition", "Дальний переход (м)", .1, 50, .1, _dof_changed)
	_check(fields, "dof_near", "DOF: ближний план", _dof_changed)
	_slider(fields, "near_distance", "Ближний фокус (м)", .05, 20, .05, _dof_changed)
	_slider(fields, "near_transition", "Ближний переход (м)", .05, 10, .05, _dof_changed)
	_slider(fields, "dof_amount", "Размытие DOF", 0, 1, .01, _dof_changed)
	var blur := Label.new()
	blur.text = "Motion blur: " + ("управляется текущим RenderQuality" if TapePreferences.supports_temporal_experiments() else TapePreferences.temporal_experiment_unavailable_hint())
	blur.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fields.add_child(blur)
	var pixel_section := _build_pixel_dither_ui(fields)
	pixel_jump.pressed.connect(func(): scroll.scroll_vertical = roundi(pixel_section.position.y))
	_section(fields, "Управление полётом")
	_slider(fields, "speed", "Скорость (м/с)", .5, 30, .5, _flight_changed)
	_slider(fields, "boost", "Shift ×", 1, 10, .5, _flight_changed)
	_status = Label.new()
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_font_size_override("font_size", 13)
	root.add_child(_status)
	var buttons := HFlowContainer.new()
	root.add_child(buttons)
	_button(buttons, "Летать (Tab)", func(): set_flying(true))
	_button(buttons, "Скопировать конфиг", copy_config)
	_button(buttons, "Сброс профиля", reset_profile)
	_button(buttons, "Вернуть позицию", _reset_pose)
	_button(buttons, "Выйти", func(): stop())
	_banner = Label.new()
	shield.add_child(_banner)
	_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_banner.offset_top = 10
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.text = "NOCLIP · WASD / мышь · Space ↑ Ctrl ↓ · Shift ускорение · Tab настройки · Esc выход"
	_banner.add_theme_constant_override("outline_size", 7)
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE


func _build_pixel_dither_ui(fields: VBoxContainer) -> Control:
	var section := Label.new()
	section.name = "PixelDitherSection"
	section.text = "PixelDither • отдельный пресет"
	section.modulate = Color(.75, .85, 1.0)
	fields.add_child(section)
	_check(fields, "pixel_enabled", "Включить PixelDither", _apply_preview)
	var buttons := HFlowContainer.new()
	fields.add_child(buttons)
	_button(buttons, "Скопировать PixelDither", copy_pixel_dither)
	_button(buttons, "Сброс PixelDither", reset_pixel_dither)
	_choice(fields, "pixel_mode", "Режим", PIXEL_MODE_LABELS, _apply_preview)
	_slider(fields, "pixel_intensity", "Интенсивность", 0, 1, .01, _apply_preview)
	_slider(fields, "pixel_levels", "Уровни RGB", 2, 16, 1, _apply_preview)
	_slider(fields, "pixel_threshold", "Порог квантования", 0, 1, .01, _apply_preview)
	_slider(fields, "pixel_size", "Размер пикселя (px)", 1, 64, 1, _apply_preview)
	_check(fields, "pixel_ordered", "Ordered dither (4×4)", _apply_preview)
	_slider(fields, "pixel_dither_size", "Сила dither (× / 255)", 1, 16, 1, _apply_preview)
	_choice(fields, "pixel_palette", "Палитра", PIXEL_PALETTE_LABELS, _pixel_palette_selected)
	_pixel_swatch_row = HFlowContainer.new()
	_pixel_swatch_row.add_theme_constant_override("h_separation", 3)
	_pixel_swatch_row.add_theme_constant_override("v_separation", 3)
	fields.add_child(_pixel_swatch_row)
	_pixel_palette_input = TextEdit.new()
	_pixel_palette_input.name = "PixelDitherPaletteText"
	_pixel_palette_input.custom_minimum_size.y = 76
	_pixel_palette_input.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_pixel_palette_input.placeholder_text = "#000000, #FFFFFF, … (2–32 цвета)"
	fields.add_child(_pixel_palette_input)
	_button(fields, "Применить HEX-палитру", _apply_custom_palette)
	_pixel_message = Label.new()
	_pixel_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fields.add_child(_pixel_message)
	var hint := Label.new()
	hint.text = "PixelDither заменяет PSX постепенно по интенсивности; LUT и зерно остаются. Для строгих HEX-цветов поставьте зерно в 0 и интенсивность в 1."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 13)
	fields.add_child(hint)
	return section


func _update_palette_view() -> void:
	_pixel_palette_input.text = ", ".join(_pixel_palette)
	for child in _pixel_swatch_row.get_children():
		_pixel_swatch_row.remove_child(child)
		child.queue_free()
	for hex in _pixel_palette:
		var swatch := ColorRect.new()
		swatch.color = Color.html(hex)
		swatch.custom_minimum_size = Vector2(17, 18)
		swatch.tooltip_text = hex
		swatch.mouse_filter = Control.MOUSE_FILTER_PASS
		_pixel_swatch_row.add_child(swatch)
	_pixel_message.text = "%d цветов • порядок HEX сохранён" % _pixel_palette.size()


func _pixel_palette_selected() -> void:
	var choice := _selected("pixel_palette")
	_pixel_palette_key = PixelDither.PALETTE_KEYS[choice]
	if _pixel_palette_key != "custom":
		_pixel_palette = PixelDither.preset_colors(_pixel_palette_key)
		_update_palette_view()
	else:
		_pixel_message.text = "Введите 2–32 HEX-цвета, затем «Применить»."
	_apply_preview()


func _apply_custom_palette() -> void:
	var result := PixelDither.parse_palette(_pixel_palette_input.text)
	if not result.ok:
		_pixel_message.text = result.error + " Предыдущая палитра оставлена."
		return
	_pixel_palette = result.colors
	_pixel_palette_key = "custom"
	_set_control("pixel_palette", 2)
	_update_palette_view()
	_apply_preview()


func reset_pixel_dither(apply := true) -> void:
	if not active:
		return
	var defaults := PixelDither.default_settings()
	_refreshing = true
	_set_control("pixel_enabled", defaults.enabled)
	_set_control("pixel_mode", PixelDither.MODE_KEYS.find(defaults.mode))
	_set_control("pixel_palette", PixelDither.PALETTE_KEYS.find(defaults.palette_preset))
	_set_control("pixel_levels", defaults.levels)
	_set_control("pixel_threshold", defaults.threshold)
	_set_control("pixel_ordered", defaults.dithering)
	_set_control("pixel_dither_size", defaults.dithering_size)
	_set_control("pixel_size", defaults.pixel_size)
	_set_control("pixel_intensity", defaults.intensity)
	_pixel_palette_key = defaults.palette_preset
	_pixel_palette = defaults.palette_hex
	_update_palette_view()
	_refreshing = false
	if apply:
		_apply_preview()


func _pixel_dither_settings() -> Dictionary:
	return {
		"enabled": _checked("pixel_enabled"), "mode": PixelDither.MODE_KEYS[_selected("pixel_mode")],
		"palette_preset": _pixel_palette_key, "palette_hex": _pixel_palette.duplicate(),
		"levels": int(_value("pixel_levels")), "threshold": _value("pixel_threshold"),
		"dithering": _checked("pixel_ordered"), "dithering_size": int(_value("pixel_dither_size")),
		"pixel_size": int(_value("pixel_size")), "intensity": _value("pixel_intensity"),
	}


func get_pixel_dither_config() -> Dictionary:
	if not active:
		return {}
	var settings := _pixel_dither_settings()
	return {
		"schema": PixelDither.SCHEMA, "version": PixelDither.VERSION,
		"source": PixelDither.SOURCE_URL, "scene": _scene.scene_file_path,
		"day": GameState.day, "phase": GameState.get_phase_name(),
		"settings": settings,
		"palette_size": settings.palette_hex.size(),
		"ordered_dither_pattern": "annie_4x4",
		"stage": "post_lut_exposure_vignette_pre_grain",
		"legacy_psx_policy": "crossfade_by_intensity",
	}


func get_pixel_dither_json() -> String:
	return JSON.stringify(get_pixel_dither_config(), "\t", true, true)


func copy_pixel_dither() -> void:
	if not active:
		return
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(get_pixel_dither_json())
		_status.text = "PixelDither JSON скопирован отдельно."
	else:
		_status.text = "Clipboard недоступен в этом режиме запуска."
	_copy_until_ms = Time.get_ticks_msec() + 4000


func _section(parent: Control, title: String) -> void:
	var label := Label.new()
	label.text = title
	label.modulate = Color(.75, .85, 1.0)
	parent.add_child(label)


func _button(parent: Control, title: String, action: Callable) -> void:
	var b := Button.new()
	b.text = title
	b.pressed.connect(action)
	parent.add_child(b)


func _choice(parent: Control, id: String, title: String, items: Array, action: Callable) -> void:
	var label := Label.new()
	label.text = title
	parent.add_child(label)
	var select := OptionButton.new()
	for item in items:
		select.add_item(item)
	select.item_selected.connect(func(_index: int):
		if not _refreshing:
			action.call())
	parent.add_child(select)
	_controls[id] = select


func _slider(parent: Control, id: String, title: String, low: float, high: float, step: float, action: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var label := Label.new()
	label.text = title
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var number := Label.new()
	row.add_child(number)
	_values[id] = number
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.x = 130
	slider.value_changed.connect(func(value: float):
		number.text = "%.4f" % value if step < .001 else str(value)
		if not _refreshing:
			action.call())
	parent.add_child(slider)
	_controls[id] = slider


func _check(parent: Control, id: String, title: String, action: Callable) -> void:
	var check := CheckButton.new()
	check.text = title
	check.toggled.connect(func(_on: bool):
		if not _refreshing:
			action.call())
	parent.add_child(check)
	_controls[id] = check


func _set_control(id: String, value: Variant) -> void:
	var control: Control = _controls[id]
	if control is Range:
		control.value = float(value)
		_values[id].text = "%.4f" % control.value if control.step < .001 else str(control.value)
	elif control is OptionButton:
		control.select(int(value))
	elif control is CheckButton:
		control.set_pressed_no_signal(bool(value))


func _value(id: String) -> float:
	return float(_controls[id].value)


func _checked(id: String) -> bool:
	return bool(_controls[id].button_pressed)


func _selected(id: String) -> int:
	return int(_controls[id].selected)


func _set_optics(profile: Vector4) -> void:
	_optics = profile
	_set_control("fstop", profile.x)
	_set_control("shutter", profile.y)
	_set_control("iso", profile.z)
	_set_control("base_ev", profile.w)


func reset_profile() -> void:
	if not active:
		return
	_refreshing = true
	_preset = "auto"
	_manual_optics = false
	_manual_grain = false
	_copy_until_ms = 0
	_set_control("auto_grain", true)
	_set_control("preset", 0)
	_set_optics(_initial_auto.profile)
	_set_control("ev_trim", 0.0)
	_set_control("grain", _initial_auto.response.y)
	_set_control("vignette", _initial_auto.vignette)
	_set_control("fov", _initial_fov)
	_set_control("lut", 0)
	_set_control("lut_strength", 1.0)
	_set_control("speed", 4.0)
	_set_control("boost", 4.0)
	# Restore exact authored lens resources; DOF sliders initially reflect
	# the camera's current settings or the default practical attributes.
	camera.attributes = _original_attributes
	var effective_attributes := _original_attributes if _original_attributes != null else _inherited_attributes
	var practical := effective_attributes as CameraAttributesPractical
	if practical == null:
		practical = CameraAttributesPractical.new()
	_set_control("dof_far", practical.dof_blur_far_enabled)
	_set_control("far_distance", practical.dof_blur_far_distance)
	_set_control("far_transition", practical.dof_blur_far_transition)
	_set_control("dof_near", practical.dof_blur_near_enabled)
	_set_control("near_distance", practical.dof_blur_near_distance)
	_set_control("near_transition", practical.dof_blur_near_transition)
	_set_control("dof_amount", practical.dof_blur_amount)
	var dof_supported := RenderingServer.get_current_rendering_method() != "gl_compatibility" and not effective_attributes is CameraAttributesPhysical
	for key in ["dof_far", "dof_near"]:
		_controls[key].disabled = not dof_supported
	for key in ["far_distance", "far_transition", "near_distance", "near_transition", "dof_amount"]:
		_controls[key].editable = dof_supported
	_controls["fov"].editable = camera.projection == Camera3D.PROJECTION_PERSPECTIVE and not effective_attributes is CameraAttributesPhysical
	_refreshing = false
	if _controls["fov"].editable:
		camera.fov = _initial_fov
	_flight_changed()
	_lut_changed()


func _preset_changed() -> void:
	var choice := _selected("preset")
	_preset = OPTICS_KEYS[choice]
	_manual_optics = choice != 0
	_refreshing = true
	_set_optics(_initial_auto.profile if choice == 0 else WorldCameraLook.camera_lab_profiles()[_preset])
	var authored := WorldCameraLook.camera_lab_profile_defaults(_preset)
	_manual_grain = not authored.is_empty()
	_set_control("auto_grain", not _manual_grain)
	var default_grain: float = _initial_auto.response.y if choice == 0 else WorldCameraLook._photometry(_optics, true).y
	_set_control("grain", authored.response.y if _manual_grain else default_grain)
	_set_control("ev_trim", authored.get("ev_trim", 0.0))
	_set_control("vignette", authored.get("vignette", _initial_auto.vignette))
	_set_control("lut", 3 if _preset == "night_inside" else 0)
	_set_control("lut_strength", 1.0)
	if not authored.is_empty():
		var dof: Vector3 = authored.dof
		var near: Vector2 = authored.near
		_set_control("dof_far", true)
		_set_control("far_distance", dof.x)
		_set_control("far_transition", dof.y)
		_set_control("dof_amount", dof.z)
		_set_control("dof_near", false)
		_set_control("near_distance", near.x)
		_set_control("near_transition", near.y)
	else:
		var practical := (_original_attributes if _original_attributes != null else _inherited_attributes) as CameraAttributesPractical
		if practical == null:
			practical = CameraAttributesPractical.new()
		camera.attributes = _original_attributes
		_set_control("dof_far", practical.dof_blur_far_enabled)
		_set_control("far_distance", practical.dof_blur_far_distance)
		_set_control("far_transition", practical.dof_blur_far_transition)
		_set_control("dof_amount", practical.dof_blur_amount)
		_set_control("dof_near", practical.dof_blur_near_enabled)
		_set_control("near_distance", practical.dof_blur_near_distance)
		_set_control("near_transition", practical.dof_blur_near_transition)
	_refreshing = false
	if not authored.is_empty():
		_dof_changed()
	_lut_changed()


func _optics_changed() -> void:
	_manual_optics = true
	_optics = Vector4(_value("fstop"), _value("shutter"), _value("iso"), _value("base_ev"))
	if not _manual_grain:
		_refresh_auto_grain()
	_apply_preview()


func _refresh_auto_grain() -> void:
	_refreshing = true
	_set_control("grain", WorldCameraLook._photometry(_optics, true).y if _manual_optics else _initial_auto.response.y)
	_refreshing = false


func _grain_changed() -> void:
	_manual_grain = true
	_set_control("auto_grain", false)
	_apply_preview()


func _auto_grain_changed() -> void:
	_manual_grain = not _checked("auto_grain")
	if not _manual_grain:
		_refresh_auto_grain()
	_apply_preview()


func _apply_preview() -> void:
	if not active:
		return
	var preview := {
		"profile": _optics, "manual_optics": _manual_optics, "author_gameplay": bool(_initial_auto.get("author_gameplay", false)),
		"ev_trim": _value("ev_trim"),
		"vignette": _value("vignette"), "lut_mode": LUT_KEYS[_selected("lut")],
		"lut_strength": _value("lut_strength"),
		"pixel_dither": _pixel_dither_settings()}
	if _manual_grain:
		preview["grain"] = _value("grain")
	WorldCameraLook.set_camera_lab_preview(camera, preview)
	_update_status()


func _fov_changed() -> void:
	if _controls["fov"].editable:
		camera.fov = _value("fov")


func _lut_changed() -> void:
	var mode: String = LUT_KEYS[_selected("lut")]
	_controls["lut_strength"].editable = mode in ["world", "dream"]
	if mode == "scene":
		camera.environment = _original_environment
	else:
		var env := _original_environment
		if env == null:
			var world := camera.get_world_3d()
			env = world.environment if world.environment != null else world.fallback_environment
		if env == null:
			_preview_environment = Environment.new()
		else:
			_preview_environment = env.duplicate() as Environment
		_preview_environment.adjustment_color_correction = null
		camera.environment = _preview_environment
	_apply_preview()


func _dof_changed() -> void:
	if _controls["dof_far"].disabled:
		return
	var attrs := camera.attributes as CameraAttributesPractical
	if attrs == null or attrs == _original_attributes:
		attrs = _original_attributes.duplicate() as CameraAttributesPractical if _original_attributes is CameraAttributesPractical else CameraAttributesPractical.new()
		# Preserve inherited world exposure/auto exposure when there is one.
		if _original_attributes == null and camera.get_world_3d().camera_attributes != null:
			var inherited := camera.get_world_3d().camera_attributes
			if inherited is CameraAttributesPractical:
				attrs = inherited.duplicate() as CameraAttributesPractical
	attrs.dof_blur_far_enabled = _checked("dof_far")
	attrs.dof_blur_far_distance = _value("far_distance")
	attrs.dof_blur_far_transition = _value("far_transition")
	attrs.dof_blur_near_enabled = _checked("dof_near")
	attrs.dof_blur_near_distance = _value("near_distance")
	attrs.dof_blur_near_transition = _value("near_transition")
	attrs.dof_blur_amount = _value("dof_amount")
	camera.attributes = attrs


func _flight_changed() -> void:
	_speed = _value("speed")
	_boost = _value("boost")


func _reset_pose() -> void:
	if is_instance_valid(_source):
		camera.global_transform = _source.get_camera_transform()
		camera.reset_physics_interpolation()
		_velocity = Vector3.ZERO


func _update_status() -> void:
	if not is_instance_valid(_status) or not active:
		return
	var status := WorldCameraLook.get_look_status()
	if Time.get_ticks_msec() < _copy_until_ms:
		return
	_status.text = "%s · EV ×%.3f · LUT %s\nXYZ %.2f / %.2f / %.2f" % [
		status.photo_context, status.photo_exposure_multiplier, status.grade_owner,
		camera.global_position.x, camera.global_position.y, camera.global_position.z]


static func _xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func get_config() -> Dictionary:
	if not active:
		return {}
	var status := WorldCameraLook.get_look_status()
	var pose := camera.global_transform
	return {
		"schema": "xmaschurch.camera_lab", "version": SCHEMA_VERSION,
		"scene": _scene.scene_file_path, "day": GameState.day, "phase": GameState.get_phase_name(),
		"source_camera": _source_path, "preset": _preset,
		"context": status.photo_context, "manual_optics": _manual_optics,
		"pose": {"position": _xyz(pose.origin), "rotation_degrees": _xyz(camera.rotation_degrees),
			"basis_columns": [_xyz(pose.basis.x), _xyz(pose.basis.y), _xyz(pose.basis.z)]},
		"camera": {"projection": camera.projection, "fov_degrees": camera.fov, "near": camera.near, "far": camera.far,
			"keep_aspect": camera.keep_aspect, "size": camera.size, "cull_mask": camera.cull_mask},
		"photography": {"iso": _optics.z, "f_stop": _optics.x, "shutter_seconds": 1.0 / _optics.y,
			"shutter_denominator": _optics.y, "base_ev": _optics.w, "ev_trim": _value("ev_trim"),
			"authored_ev_trim": float(_initial_auto.get("author_ev_trim", 0.0)) if not _manual_optics else 0.0,
			"exposure_multiplier": status.photo_exposure_multiplier, "grain": status.grain, "grain_manual": _manual_grain, "vignette": status.vignette},
		"lut": {"mode": LUT_KEYS[_selected("lut")], "blend": _value("lut_strength"),
			"owner": status.grade_owner, "effective_strength": status.effective_lut_strength},
		"dof": {"far_enabled": _checked("dof_far"), "far_distance_m": _value("far_distance"),
			"far_transition_m": _value("far_transition"), "near_enabled": _checked("dof_near"),
			"near_distance_m": _value("near_distance"), "near_transition_m": _value("near_transition"),
			"amount": _value("dof_amount"), "controls_supported": not _controls["dof_far"].disabled},
		"look_status": status, "render_quality": TapePreferences.get_render_quality_status(),
		"flight": {"speed_m_s": _speed, "shift_multiplier": _boost}}


func get_config_json() -> String:
	return JSON.stringify(get_config(), "\t", true, true)


func copy_config() -> void:
	if active:
		# Headless has no macOS pasteboard. Do not claim a successful copy.
		if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
			DisplayServer.clipboard_set(get_config_json())
			_status.text = "JSON скопирован — вставьте его в чат."
		else:
			_status.text = "Clipboard недоступен в этом режиме запуска."
		_copy_until_ms = Time.get_ticks_msec() + 4000
