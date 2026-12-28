extends Node

const WorldStream := preload("res://scripts/world_scene_stream.gd")

## Дебаг-тур по сценам со звуками (F9 — открыть/скрыть, F10 — следующая сцена).

const STOPS: Array[Dictionary] = [
	{"name": "1/8 Орган (диссонанс)", "scene": "res://main.tscn", "sfx": "res://assets/audio/story_a/organ_dissonance.wav", "pos": Vector3(-3.2, 0.2, -4.5)},
	{"name": "2/8 Забор (починка)", "scene": "res://main.tscn", "sfx": "res://assets/audio/foley_b/fence_hammer.ogg", "pos": Vector3(21.5, 0.2, 16.0)},
	{"name": "3/8 Баня — выбор", "scene": "res://main.tscn", "sfx": "res://assets/audio/foley_b/wash_glass.ogg", "pos": Vector3(2.32, -59.78, -49.81)},
	{"name": "4/8 Сон 0 — Ёлка", "scene": "res://scenes/dreams/dream_0.tscn", "sfx": "res://assets/audio/story_a/tree_axe_1.wav", "dream_1_clearing": true},
	{"name": "5/8 Сон 1 — Твин Пикс", "scene": "res://scenes/dreams/dream_1.tscn", "sfx": "res://assets/audio/story_a/dream_2_red_room.ogg"},
	{"name": "6/8 Сон 2 — Демоница", "scene": "res://scenes/dreams/dream_2.tscn", "sfx": "res://assets/audio/story_a/dream_3_intrusion.ogg"},
	{"name": "7/8 Ночь 3 — Записка в кабинете", "scene": "res://main.tscn", "sfx": "res://assets/audio/foley_b/cloth_layers.ogg", "night3": true},
	{"name": "8/8 Концовка Демона", "scene": "res://scenes/ui/ending_screen.tscn", "sfx": "res://assets/audio/story_a/ending_image.ogg", "ending": "demon"},
]

var _ui: CanvasLayer = null
var _label: Label = null
var _index: int = -1
var _audio: AudioStreamPlayer = null
var _previous_mouse := Input.MOUSE_MODE_CAPTURED
var _jumping := false


func _ready() -> void:
	if not OS.is_debug_build():
		set_process_unhandled_input(false)
		return
	_audio = AudioStreamPlayer.new()
	_audio.volume_db = -3.0
	add_child(_audio)
	_build_ui()


func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 50
	_ui.visible = false
	add_child(_ui)

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -300
	panel.offset_right = -16
	panel.offset_top = 16
	panel.offset_bottom = 110
	_ui.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	_label = Label.new()
	_label.text = "Дебаг-тур (F9 — скрыть, F10 — далее)"
	vbox.add_child(_label)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	vbox.add_child(row)

	var btn_next := Button.new()
	btn_next.text = "Следующая сцена ▶"
	btn_next.pressed.connect(next_stop)
	row.add_child(btn_next)

	var btn_close := Button.new()
	btn_close.text = "Закрыть"
	btn_close.pressed.connect(_set_visible.bind(false))
	row.add_child(btn_close)


func _unhandled_input(event: InputEvent) -> void:
	if not OS.is_debug_build() or _jumping or SceneHandoff.busy:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F8:
			_test_sauna()
		elif event.keycode == KEY_F9:
			_set_visible(not _ui.visible)
		elif event.keycode == KEY_F10 and _ui.visible:
			next_stop()
		else:
			return
		get_viewport().set_input_as_handled()


func _set_visible(value: bool) -> void:
	if _jumping or not is_instance_valid(_ui) or _ui.visible == value:
		return
	_ui.visible = value
	if value:
		_previous_mouse = Input.mouse_mode
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		if _index == -1:
			next_stop()
	else:
		Input.mouse_mode = _previous_mouse


## Both DebugTour and the F1 menu follow the streamed-room contract.
## Callers restore their own pause state before asking for physics readiness.
func prepare_sauna_target(world: Node) -> Node:
	if not OS.is_debug_build() or SceneHandoff.busy or get_tree().paused \
			or not is_instance_valid(world) or world != get_tree().current_scene \
			or not world.has_method("ensure_sauna_ready"):
		return null
	if not await world.ensure_sauna_ready() or not is_instance_valid(world) \
			or world != get_tree().current_scene or SceneHandoff.busy:
		return null
	var sauna := world.get_node_or_null(WorldStream.SAUNA_NODE)
	return sauna.get_node_or_null(^"WashInteract") if sauna != null else null


func _test_sauna() -> void:
	if not OS.is_debug_build() or _jumping:
		return
	_jumping = true
	var wash := await prepare_sauna_target(get_tree().current_scene)
	_jumping = false
	if is_instance_valid(wash):
		wash.debug_start()
	elif is_instance_valid(_label) and _ui.visible:
		_label.text = "Баню не удалось подготовить в этой сцене"


func next_stop() -> void:
	if not OS.is_debug_build() or _jumping or SceneHandoff.busy:
		return
	var next := (_index + 1) % STOPS.size()
	var stop: Dictionary = STOPS[next]
	var target_scene: String = stop["scene"]
	if get_tree().current_scene == null or get_tree().current_scene.scene_file_path != target_scene:
		_jumping = true
		var arrival_day := 3 if stop.get("night3", false) else -1
		var result := await SceneHandoff.go(target_scene, SceneHandoff.NORMAL,
			_apply_stop_state.bind(stop), false, null, Callable(), false, arrival_day)
		_jumping = false
		if result != OK:
			_label.text = "Не удалось открыть: " + str(stop["name"])
			return
		# The new level owns its normal pointer mode; restore that on close.
		_previous_mouse = Input.mouse_mode
		if _ui.visible:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_apply_stop_state(stop)
	_index = next
	_label.text = stop["name"]

	if stop.get("dream_1_clearing", false):
		var dream := get_tree().current_scene
		if dream and "debug_start" in dream and dream.has_method("_check_start"):
			dream.debug_start = 3
			dream._check_start()

	if _index == 2:
		_test_sauna()
		return
	if stop.has("pos"):
		var player := get_tree().get_first_node_in_group("player")
		if player:
			player.global_position = stop["pos"]

	if stop.has("sfx"):
		var stream := load(stop["sfx"])
		if stream:
			_audio.stop()
			_audio.stream = stream
			_audio.play()


func _apply_stop_state(stop: Dictionary) -> void:
	if stop.has("ending"):
		GameState.last_ending = stop["ending"]
	if stop.get("night3", false):
		GameState.day = 3
		GameState.phase = GameState.Phase.NIGHT
		GameState.state_changed.emit()
