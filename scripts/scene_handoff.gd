extends Node
## One actual destination draw is required before releasing the cover.
## The opaque cover lives above gameplay, outside SceneTree.current_scene.
signal destination_drawn(path: String)
signal destination_revealed(path: String)
signal start_dawn_flight

const Dawn := preload("res://scenes/dreams/dream_1/dawn_effect.gd")
const DREAM_DAWN := &"dream1_dawn"
const MORNING := &"morning"
const NORMAL := &"normal"

var busy := false
var _destination := ""
var _origin := ""
var _style := NORMAL
var _panel: ColorRect
var _layer: CanvasLayer
var _draw_index := 0
var _dawn_paused_by_cover := false
var _actors: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.name = "PersistentSceneCover"
	_layer.layer = 100
	add_child(_layer)
	_panel = ColorRect.new()
	_panel.name = "OpaqueCover"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_panel)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_panel.hide()
	RenderingServer.frame_post_draw.connect(_on_draw)


func _input(_event: InputEvent) -> void:
	if busy:
		get_viewport().set_input_as_handled()


func covering(path: String) -> bool:
	return busy and path == _destination


func coming_from(path: String) -> bool:
	return busy and path == _origin


func dream_dawn_arrival() -> bool:
	return busy and _style == DREAM_DAWN


## Gameplay handoff. before_load (if supplied) mutates story state only after
## a valid destination is available, while the cover is already opaque.
func go(path: String, style := NORMAL, before_load := Callable(), already_black := false, cached: PackedScene = null) -> Error:
	if busy:
		return ERR_BUSY
	busy = true
	_destination = path
	var source := get_tree().current_scene
	_origin = source.scene_file_path if is_instance_valid(source) else ""
	_style = style
	_gate_actor()
	_panel.color = Color.BLACK if already_black else Color(0.0, 0.0, 0.0, 0.0)
	_panel.show()
	if not already_black:
		await _alpha(1.0, .61)

	var scene := cached
	if scene == null and ResourceLoader.exists(path, "PackedScene"):
		scene = load(path) as PackedScene
	if scene == null or not scene.can_instantiate():
		push_warning("Cannot switch to scene: " + path)
		await _alpha(0.0, .22)
		_release()
		return ERR_CANT_OPEN
	if before_load.is_valid():
		before_load.call()
	var tree := get_tree()
	# This one authored flight and the existing bell should not silently
	# elapse while a new renderer/scene is still producing its first frame.
	if style == DREAM_DAWN and not tree.paused:
		_dawn_paused_by_cover = true
		tree.paused = true
	var result := tree.change_scene_to_packed(scene)
	if result != OK:
		await _alpha(0.0, .22)
		_release()
		return result
	await tree.scene_changed
	# scene_changed is not a render fence. Let deferred morning teleport and
	# camera selection run, then wait for a draw with this cover still opaque.
	await tree.process_frame
	_gate_actor()
	var loaded := tree.current_scene
	if not is_instance_valid(loaded):
		_release()
		return ERR_CANT_CREATE
	var loaded_id := loaded.get_instance_id()
	if not await _wait_for_covered_draw(loaded_id):
		_release()
		return ERR_CANT_CREATE
	if style == DREAM_DAWN:
		_resume_dawn()
		start_dawn_flight.emit()
	destination_drawn.emit(path)

	if style == DREAM_DAWN:
		await Dawn.reveal(_layer, _panel, tree)
	elif style == MORNING:
		await _alpha(0.0, 1.65)
	else:
		await _alpha(0.0, .64)
	_release()
	destination_revealed.emit(path)
	return OK


func _alpha(value: float, seconds: float) -> void:
	var tw := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(_panel, "color:a", value, seconds)
	await tw.finished


func _on_draw() -> void:
	_draw_index += 1


func _wait_for_covered_draw(expected: int) -> bool:
	var tree := get_tree()
	if DisplayServer.get_name() == "headless":
		# Headless CLI validation has no visible frame to protect.
		await tree.process_frame
		return is_instance_id_valid(expected) and tree.current_scene == instance_from_id(expected)
	var begin := _draw_index
	# Prompt the first covered draw instead of allowing an idle/minimized
	# render loop to consume the already-live gameplay timers.
	RenderingServer.force_draw(true, 0.0)
	while _draw_index == begin:
		await tree.process_frame
		if not is_instance_id_valid(expected) or tree.current_scene != instance_from_id(expected):
			return false
		# A minimized renderer cannot reveal a grey frame: retain black until
		# it draws rather than guessing the renderer is awake from wall time.
	return is_instance_id_valid(expected) and tree.current_scene == instance_from_id(expected)


func _gate_actor() -> void:
	var player := get_tree().get_first_node_in_group("player")
	if is_instance_valid(player) and "is_fading" in player and not _actors.has(player.get_instance_id()):
		_actors[player.get_instance_id()] = player.is_fading
		player.is_fading = true


func _resume_dawn() -> void:
	if _dawn_paused_by_cover:
		_dawn_paused_by_cover = false
		get_tree().paused = false


func _release() -> void:
	_resume_dawn()
	for id: int in _actors:
		var player := instance_from_id(id) if is_instance_id_valid(id) else null
		if player != null and "is_fading" in player:
			player.is_fading = _actors[id]
	_actors.clear()
	_panel.hide()
	_panel.color = Color.BLACK
	_destination = ""
	_origin = ""
	_style = NORMAL
	busy = false
