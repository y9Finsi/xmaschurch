extends StaticBody3D

const Cues := preload("res://scripts/game_cues.gd")
const DemonIdentity := preload("res://scenes/characters/demon_identity.gd")
const Demon := preload("res://scenes/characters/demon_girl_3d.gd")

const STEAM := preload("res://assets/audio/foley_b/stove_steam.ogg")
const WASH := preload("res://assets/audio/foley_b/wash_loop.ogg")
const REST := preload("res://assets/audio/foley_b/steam_air.ogg")
const GLASS := preload("res://assets/audio/foley_b/wash_glass.ogg")
const STOVE_BED := preload("res://assets/audio/foley_b/stove_bed.ogg")

const UI := preload("res://scenes/ui/tape_ui.gd")

@export_enum("undress", "steam", "relax", "wash") var action_kind: String = "steam"
@export var prompt_text: String = "Поддать пару"
@export var hold_duration: float = 1.4

var _used := false
var _at_glass := false
var _fallback_demoness: Demon
var _choice_ui: CanvasLayer
var _player: Node
var _mouse_mode: Input.MouseMode
var _was_processing: Node.ProcessMode
var _water: AudioStreamPlayer3D
var _stove: AudioStreamPlayer3D
var _steam_room_occupant: Node3D


func _ready() -> void:
	if action_kind == "steam":
		_watch_stove_range()
	if action_kind == "wash":
		GameState.state_changed.connect(_check_phase)
		# Keep the marker used by the alternate Day 2 route. The old ghost
		# drawing is never enabled, even on a restored fallback wash.
		var marker := $"../SaunaScareSprite" as Sprite3D
		marker.texture = null


func _check_phase() -> void:
	if not GameState.needs_wash():
		cancel_wash()


func _night_story() -> Node:
	var story := get_tree().get_first_node_in_group("day2_evening")
	return story if story and story.active() else null


func get_prompt() -> String:
	var scene := _night_story()
	if scene: return scene.bath_prompt(action_kind)
	if _choice_ui:
		return ""
	if _at_glass:
		return "[E] Протереть стекло"
	if action_kind == "undress" and _used:
		return "[E] Одеться обратно"
	return "[Удерживайте E] " + prompt_text if requires_hold() else "[E] " + prompt_text


func requires_hold() -> bool:
	if _night_story(): return action_kind == "wash" and GameState.day2_bath in [GameState.Day2Bath.LOCKED,GameState.Day2Bath.SECOND_LADLE]
	return action_kind in ["relax", "wash"] and not _at_glass


func get_hold_duration() -> float:
	return hold_duration


func interact(player: Node = null) -> void:
	var scene := _night_story()
	if scene:
		scene.bath_action(action_kind)
		return
	if _at_glass and player and not _choice_ui and GameState.needs_wash():
		_show_choice(player)
	elif action_kind == "undress":
		_used = not _used
		_say(player, "Холод с плеч…" if _used else "Оделся. Пора обратно в мороз.")
	elif action_kind == "steam":
		_foley(STEAM, -7.0, "LadleSteam")
		_say(player, "Камни зашипели…")


func begin_hold() -> void:
	if _night_story(): return
	if action_kind == "wash" and not _at_glass:
		_water = _foley(WASH, -9.5, "ShowerWater")


func end_hold() -> void:
	if is_instance_valid(_water):
		_water.stop()
		_water.queue_free()
		_water = null


func hold_interact() -> void:
	var scene := _night_story()
	if scene:
		scene.bath_action(action_kind)
		return
	var player := get_tree().get_first_node_in_group("player")
	if action_kind == "relax":
		_foley(REST, -14.0, "BenchSteam")
		_say(player, "Наконец-то согрелся.")
	elif action_kind == "wash" and not _at_glass:
		end_hold()
		if GameState.needs_wash():
			_at_glass = true
			_show_fallback_demoness()
			Cues.scare(self,1.14)
			_set_stove_quiet(true)
			_say(player, "«А жена купила ёлку без тебя…»", "Шёпот за стеклом")
		else:
			_say(player, "Смыл с себя всю грязь и воск.")


func _show_fallback_demoness() -> void:
	var marker := $"../SaunaScareSprite" as Sprite3D
	if not is_instance_valid(_fallback_demoness):
		_fallback_demoness = load(DemonIdentity.SCENE).instantiate() as Demon
		_fallback_demoness.name = "CanonicalSaunaDemoness"
		_fallback_demoness.world_height = 1.74
		_fallback_demoness.prepare_window_staging(1)
		_fallback_demoness.prepare_window_scare_pose()
		marker.add_child(_fallback_demoness)
		_fallback_demoness.position = Vector3(-.085, -1.36, -.095)
		_fallback_demoness.rotation.y = -.13
		_fallback_demoness.set_window_ink(true)
	marker.show()


func _show_choice(player: Node) -> void:
	_player = player
	_was_processing = player.process_mode
	_mouse_mode = Input.mouse_mode
	player.set_interaction_hidden(true)
	player.hint_label.hide()
	player.mask_world_hud(true)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	$"../SaunaScareSprite".visible = false
	_foley(GLASS, -9.0, "WipeGlass")
	_choice_ui = UI.choices(self, "За стеклом пусто. Голос за спиной шепчет:\n«Брось её наставления — я освобожу тебя».", [
		["Отвергнуть", _choose.bind(false)], ["Поддаться", _choose.bind(true)],
	], true, "Голос за спиной")


func _choose(accepted: bool) -> void:
	if not _choice_ui:
		return
	var player := _player
	cancel_wash()
	if GameState.finish_wash(accepted):
		_say(player, "…может, я правда уже не живой." if accepted else "Нет. Убирайся из моей головы.")


func _input(event: InputEvent) -> void:
	if _choice_ui and event.is_action_pressed("ui_cancel") and not DebugMenu.is_pause_press(event):
		get_viewport().set_input_as_handled()
		cancel_wash()


func cancel_wash() -> void:
	end_hold()
	_set_stove_quiet(false)
	if _at_glass:
		_at_glass = false
		$"../SaunaScareSprite".visible = false
	if _choice_ui:
		_choice_ui.queue_free()
		_choice_ui = null
		Input.mouse_mode = _mouse_mode
		if is_instance_valid(_player):
			_player.process_mode = _was_processing
			_player.set_interaction_hidden(false)
			_player.mask_world_hud(false)
		_player = null


func _exit_tree() -> void:
	if _choice_ui:
		Input.mouse_mode = _mouse_mode


func _say(player: Node, text: String, speaker := "ГГ · мысль") -> void:
	if player and player.has_method("show_temp_hint"):
		player.show_temp_hint(text, 3.2, text.contains("«"), speaker)


func _foley(stream: AudioStream, volume_db: float, label: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = label
	p.max_distance = 7.0
	p.stream = stream
	p.volume_db = volume_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
	return p


func debug_start() -> void:
	if not OS.is_debug_build():
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if not player:
		return
	cancel_wash()
	GameState.day = 2
	GameState.day2_story_active = false
	GameState.day2_stage = GameState.Day2Stage.MORNING
	GameState.day2_bath = GameState.Day2Bath.NONE
	GameState.bath_answer = GameState.BathAnswer.UNSET
	GameState.washed_night_two = false
	GameState.phase = GameState.Phase.NIGHT
	GameState._load_tasks_for_day(2)
	GameState.state_changed.emit()
	player.global_position = global_position + Vector3(-0.2, -1.03, 1.92)
	player.rotation.y = 0.0
	player.get_node("Head").rotation.x = 0.0
	player.reset_physics_interpolation()
	hold_interact()


func _set_stove_quiet(quiet: bool) -> void:
	var steam := get_node_or_null("../SteamInteract")
	if steam and is_instance_valid(steam._stove):
		steam._stove.volume_db = -43.0 if quiet else -16.0


# Slightly larger than the six-metre acoustic radius: begin before the stove is audible.
func _watch_stove_range() -> void:
	var area := Area3D.new()
	area.name = "StoveAudioRange"
	area.collision_layer = 0
	area.collision_mask = 1
	area.monitorable = false
	var shape := CollisionShape3D.new()
	var radius := SphereShape3D.new()
	radius.radius = 7.0
	shape.shape = radius
	area.add_child(shape)
	add_child(area)
	area.body_entered.connect(_on_stove_listener_entered)
	area.body_exited.connect(_on_stove_listener_exited)


func _on_stove_listener_entered(body: Node3D) -> void:
	if not body.is_in_group("player"):
		return
	_steam_room_occupant = body
	if not is_instance_valid(_stove):
		_stove_loop()
	elif not _stove.playing:
		_stove.play()


func _on_stove_listener_exited(body: Node3D) -> void:
	if body != _steam_room_occupant:
		return
	# Disabling the player for the choice removes its physics body from the
	# Area, not its ears from the room. Keep the already-ducked voice in place.
	if not body.can_process() and body.global_position.distance_to(global_position) < 7.0:
		return
	_steam_room_occupant = null
	if is_instance_valid(_stove):
		_stove.stop()


# Instantiate only near the listener, and reuse the recorded loop on return.
func _stove_loop() -> void:
	_stove = AudioStreamPlayer3D.new()
	_stove.name = "RecordedStoveBed"
	_stove.stream = STOVE_BED
	_stove.max_distance = 6.0
	_stove.volume_db = -16.0
	add_child(_stove)
	_stove.play()
