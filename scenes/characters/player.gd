extends CharacterBody3D

const UI := preload("res://scenes/ui/tape_ui.gd")
const ObjectiveHUD := preload("res://scenes/ui/objective_hud.gd")
const TextReveal := preload("res://scenes/ui/tape_text_reveal.gd")
const StepMix := preload("res://scripts/player_step_mix.gd")
const FirstPersonGait := preload("res://scenes/characters/first_person_gait.gd")
const MotionProfile := preload("res://scenes/characters/first_person_motion_profile.gd")
const DEFAULT_MOTION := preload("res://scenes/characters/first_person_motion_default.tres")

@export var speed: float = 3.5
@export var jump_velocity: float = 4.5
@export var mouse_sensitivity: float = 0.0025
## Optional per-scene movement and gait preset; free roam uses the shared default.
@export var first_person_motion: MotionProfile
## The church composes its PSX/VHS on a dedicated layer before the HUD.
@export var use_personal_post := false

@onready var status_label: ObjectiveHUD = $CanvasLayer/StatusLabel
@onready var fade_rect: ColorRect = $CanvasLayer/FadeRect
@onready var head: Node3D = $Head
@onready var _player_lens: Node3D = $Head/PlayerPhantomCamera
@onready var _lens_rest: Transform3D = _player_lens.transform
@onready var raycast: RayCast3D = $Head/RayCast3D
@onready var hand_slot: Node3D = $Head/HandSlot
@onready var prompt_label: Label = $CanvasLayer/PromptLabel
@onready var hold_bar: ProgressBar = $CanvasLayer/HoldProgressBar
@onready var toast_bar: ColorRect = $CanvasLayer/ToastBar
@onready var toast_sweet_spot: ColorRect = $CanvasLayer/ToastBar/SweetSpot
@onready var toast_cursor: ColorRect = $CanvasLayer/ToastBar/Cursor
@onready var hint_label: Label = $CanvasLayer/HintLabel
@onready var crosshair: ColorRect = $CanvasLayer/Crosshair
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var _dream_local := false
var _dream_inside := false
var _hint_speaker: Label
var _hint_continue: Label
var _hint_manual := false
var _hint_fade_seconds := .45
var _hint_serial := 0
var _hint_swallow_prompt_release := false

func _enter_tree() -> void:
	# Debug spawns can be on opposite sides of the terrain. Skip the initial
	# camera flight before PhantomCamera reads its settings in _enter_tree.
	if DebugMenu.is_debug_spawn():
		$Head/PlayerPhantomCamera.tween_on_load = false


func _ready() -> void:
	# RayCast3D's default exclude_parent skips Head, not this capsule.
	# A fast re-aim after restoring may otherwise hit our own body first.
	raycast.add_exception(self)
	var screen := get_node_or_null("WorldOptics/ColorRect") as ColorRect
	if screen:
		screen.visible = use_personal_post
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_step_player = AudioStreamPlayer3D.new()
	_step_player.name = "GroundFootsteps"
	_step_player.unit_size = 2.8
	_step_player.max_distance = 9.0
	_step_player.position = Vector3(0.0, 0.10, 0.0)
	_step_player.volume_db = StepMix.WALK_DB
	_footstep_wind = get_parent().get_node_or_null("Окружение/Ветер") as AudioStreamPlayer3D
	add_child(_step_player)
	GameState.state_changed.connect(_update_hud)
	UI.prompt(prompt_label)
	UI.subtitle(hint_label)
	hint_label.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	_hint_speaker = UI.label("", 16, UI.EMPHASIS, true)
	_hint_speaker.name = "Speaker"
	_hint_speaker.autowrap_mode = TextServer.AUTOWRAP_OFF
	_hint_speaker.hide()
	hint_label.add_child(_hint_speaker)
	hint_label.resized.connect(_place_hint_speaker)
	_hint_continue = UI.label("ЛКМ / E — дальше", 15, UI.DIM)
	_hint_continue.name = "CaptionContinue"
	_hint_continue.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_continue.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_continue.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint_continue.offset_bottom = 31.0
	_hint_continue.offset_top = 3.0
	_hint_continue.hide()
	hint_label.add_child(_hint_continue)
	UI.meter(hold_bar)
	hold_bar.anchor_top = .735
	hold_bar.anchor_bottom = .735
	hold_bar.offset_top = 0
	hold_bar.offset_bottom = 4
	toast_bar.color = Color.BLACK
	toast_bar.offset_top = 40
	toast_bar.offset_bottom = 48
	toast_sweet_spot.color = Color("#676767")
	toast_sweet_spot.offset_bottom = 8
	toast_cursor.color = UI.INK
	toast_cursor.offset_top = -2
	toast_cursor.offset_bottom = 10
	_create_timing_marks()
	crosshair.color.a = .28
	TapePreferences.changed.connect(_sync_presentation)
	get_viewport().size_changed.connect(_sync_hint_style)
	_sync_presentation()
	phase_thoughts_enabled = not GameState.is_gate_open()
	# Дни 1+: утреннюю мысль показывает DayFlow после fade-in — не дублируем её на спавне.
	if GameState.day >= 1 and GameState.phase == GameState.Phase.DAY and not GameState.skip_day_spawn:
		_last_thought_phase_key = "%d_%d" % [GameState.day, GameState.phase]
	_update_hud()
	if GameState.is_gate_open():
		set_hud_suppressed(true)

func _update_hud() -> void:
	_update_objective_hud()
	_check_phase_thought()


var _cemetery_objective := ""

func set_cemetery_objective(copy: String) -> void:
	if copy != _cemetery_objective:
		_cemetery_objective = copy
		_update_objective_hud()


func _update_objective_hud() -> void:
	var copy := _dream_objective if _dream_local else (GameState.day0_objective() if GameState.day == 0 else _routine_objective)
	if not _cemetery_objective.is_empty():
		copy = _cemetery_objective
	status_label.set_objective(copy, not _hud_suppressed and not _overlay_masks_hud)


## Dreams write into the same HUD slot, without borrowing the current day.
func set_dream_objective(text: String) -> void:
	_dream_objective = text
	_update_objective_hud()


## A day-specific stage owns this copy; unlike thoughts it never times out.
func set_routine_objective(text: String) -> void:
	_routine_objective = text
	_update_hud()


## A seated fixture or a moving camera may temporarily own interaction, but uses
## the ordinary player hold bar and E input. Null returns to the normal ray.
func set_scripted_interaction(target: Node) -> void:
	if _scripted_interaction == target:
		return
	if _hold_target != target:
		_stop_hold()
	_scripted_interaction = target


func lock_interact_until_released() -> void:
	_interact_release_gate = Input.is_action_pressed("interact")


func set_scripted_pause_allowed(allowed: bool) -> void:
	_scripted_pause_allowed = allowed


func allows_scripted_pause() -> bool:
	return _scripted_pause_allowed


func set_hud_suppressed(suppressed: bool) -> void:
	_hud_suppressed = suppressed
	if suppressed:
		_update_objective_hud()
		prompt_label.visible = false
		hold_bar.visible = false
		toast_bar.visible = false
		hint_label.visible = false
		crosshair.visible = false
	else:
		crosshair.visible = TapePreferences.aim
		_update_hud()


## Скрыть подсказки взаимодействия (чтение записки, катсцена, диалог).
func set_interaction_hidden(hidden: bool) -> void:
	_interaction_hidden = hidden
	if hidden:
		prompt_label.visible = false
		_stop_hold()


## Разрешить/запретить обзор мышью (поворот камеры в катсцене).
func set_look_enabled(enabled: bool) -> void:
	_look_enabled = enabled
	if not enabled:
		_reset_camera_gait()


func set_phase_thoughts_enabled(enabled: bool) -> void:
	phase_thoughts_enabled = enabled
	if enabled:
		_last_thought_phase_key = "%d_%d" % [GameState.day, GameState.phase]


## An opt-in path for a dream staged outside the main map's physical zones.
func set_dream_conventions(active: bool, is_inside: bool) -> void:
	_dream_local = active
	_dream_inside = is_inside
	set_phase_thoughts_enabled(not active)
	_update_hud()


func clear_temp_hint() -> void:
	_hint_timer = 0.0
	_hint_serial += 1
	_hint_manual = false
	_hint_continue.hide()
	_hint_reveal.reset()
	_hint_chars = 0.0
	_hint_full_text = ""
	hint_label.hide()


func _check_phase_thought() -> void:
	if not phase_thoughts_enabled or GameState.day == 0:
		return
	var key := "%d_%d" % [GameState.day, GameState.phase]
	if key == _last_thought_phase_key:
		return
	_last_thought_phase_key = key
	var thoughts := {
		"2_0": "Мне показалось, или ночью кто-то стоял за дверью?",
		"3_0": "За дверью шелестит бумага.",
		"2_1": "У аналоя пусто. Только трубы скрипят.",
		"3_1": "Последний вечер. Выдержу.",
		"3_2": "Почти всё закончилось.",
	}
	if thoughts.has(key):
		show_temp_hint(thoughts[key], 3.4)

var is_fading: bool = false:
	set(value):
		is_fading = value
		if value:
			_reset_camera_gait()

func sleep_fade(on_midpoint: Callable, await_midpoint := false) -> void:
	if is_fading:
		return
	is_fading = true
	var tween := create_tween()
	tween.tween_property(fade_rect, "color:a", 1.0, 0.4)
	if await_midpoint:
		await tween.finished
		await on_midpoint.call()
		if not is_inside_tree():
			return
		tween = create_tween()
	else:
		tween.tween_callback(on_midpoint)
	tween.tween_interval(0.25)
	tween.tween_property(fade_rect, "color:a", 0.0, 0.4)
	tween.tween_callback(func(): is_fading = false)

func _input(event: InputEvent) -> void:
	# A modal scripted caption uses the same input contract as the balloons.
	# Never steal a click, E or Enter for a free-roaming thought.
	if _hint_swallow_prompt_release and TextReveal.is_emulated_pointer(event):
		get_viewport().set_input_as_handled()
		return
	var pointer := TextReveal.is_pointer(event)
	if pointer and not event.is_pressed() and _hint_swallow_prompt_release:
		_hint_swallow_prompt_release = false
		get_viewport().set_input_as_handled()
		return
	if not _hint_manual or not hint_label.is_visible_in_tree() or not TextReveal.is_advance_event(event):
		return
	if not event.is_pressed():
		return
	get_viewport().set_input_as_handled()
	if pointer:
		_hint_swallow_prompt_release = true
	if event.is_echo():
		return
	if _hint_reveal.complete_if_active():
		_place_hint_speaker()
		_hint_continue.show()
		return
	lock_interact_until_released()
	clear_temp_hint()


func _unhandled_input(event: InputEvent) -> void:
	# A locked non-modal thought may be completed, but never advances a scene.
	if (not can_move or _interaction_hidden) and hint_label.is_visible_in_tree() \
			and TextReveal.is_pointer(event) and event.is_pressed() and _hint_reveal.complete_if_active():
		get_viewport().set_input_as_handled()
		_place_hint_speaker()
		return
	if _look_enabled and event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_y(-event.relative.x * mouse_sensitivity * TapePreferences.look)
		head.rotate_x(-event.relative.y * mouse_sensitivity * TapePreferences.look)
		head.rotation.x = clamp(head.rotation.x, deg_to_rad(-80), deg_to_rad(80))

func _sync_hint_style() -> void:
	UI.fit_caption_width(hint_label)
	UI.style_spoken_caption(hint_label)
	UI.style_speaker(_hint_speaker)
	_place_hint_speaker.call_deferred()


func _place_hint_speaker() -> void:
	if _hint_speaker.text.is_empty() or hint_label.visible_characters == 0:
		_hint_speaker.hide()
		return
	var first := hint_label.get_character_bounds(0)
	if not first.has_area():
		_hint_speaker.hide()
		return
	_hint_speaker.position = Vector2(first.position.x, first.position.y - _hint_speaker.get_minimum_size().y - 6.0)
	_hint_speaker.show()


func _sync_presentation() -> void:
	_sync_hint_style()
	if not _hud_suppressed and not _interaction_hidden and not _overlay_masks_hud:
		crosshair.visible = TapePreferences.aim


var _timing_kind := ""
var _timing_name: Label
var _timing_forks: Array[ColorRect] = []


func _create_timing_marks() -> void:
	_timing_name = UI.label("", 13, UI.INK, true)
	_timing_name.position = Vector2(0,-27)
	_timing_name.autowrap_mode = TextServer.AUTOWRAP_OFF
	toast_bar.add_child(_timing_name)
	UI.back_label(_timing_name)
	for i in 2:
		var notch := ColorRect.new()
		notch.color = Color("#cecece")
		notch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		notch.hide()
		toast_bar.add_child(notch)
		_timing_forks.append(notch)


var _overlay_masks_hud := false
var _overlay_owners: Dictionary = {}
var _overlay_visibility: Array[CanvasItem] = []


func is_world_hud_masked() -> bool:
	return _overlay_masks_hud


func mask_world_hud(mask: bool, source: int = 0) -> void:
	if mask:
		_overlay_owners[source] = true
	else:
		_overlay_owners.erase(source)
	var has_owner := not _overlay_owners.is_empty()
	if _overlay_masks_hud == has_owner:
		return
	_overlay_masks_hud = has_owner
	_update_hud()
	if has_owner:
		for item: CanvasItem in [crosshair, hint_label, prompt_label, hold_bar, toast_bar,
				get_node_or_null("CanvasLayer/LadderClimbPrompt")]:
			if is_instance_valid(item) and item.visible:
				_overlay_visibility.append(item)
				item.hide()
	else:
		for item in _overlay_visibility:
			if not is_instance_valid(item) or (item == hint_label and not has_active_hint()) or (item == crosshair and (not TapePreferences.aim or _interaction_hidden or _hud_suppressed)):
				continue
			item.show()
		_overlay_visibility.clear()
		hint_label.visible = has_active_hint()


var _routine_objective := ""
var _dream_objective := ""
var _scripted_interaction: Node
var _interact_release_gate := false
var _scripted_pause_allowed := false

var can_move: bool = true:
	set(value):
		if can_move == value:
			return
		can_move = value
		if not value:
			_reset_ground_velocity = true
			_reset_camera_gait()
signal hand_occupancy_changed
var held_item: Node = null
var _scripted_hand_owner: Node
var _gait := FirstPersonGait.new()
var _gait_applied := false
var _reset_ground_velocity := false
enum FootSurface {SNOW, WOOD, STONE}
var _step_player: AudioStreamPlayer3D
var _footstep_wind: AudioStreamPlayer3D
var _step_scene_trim_db := 0.0
var _last_step := [-1, -1, -1]
const FOOTSTEPS := [
	[preload("res://assets/audio/foley_b/step_snow_01.ogg"), preload("res://assets/audio/foley_b/step_snow_02.ogg"), preload("res://assets/audio/foley_b/step_snow_03.ogg"), preload("res://assets/audio/foley_b/step_snow_04.ogg")],
	[preload("res://assets/audio/foley_b/step_wood_01.ogg"), preload("res://assets/audio/foley_b/step_wood_02.ogg"), preload("res://assets/audio/foley_b/step_wood_03.ogg"), preload("res://assets/audio/foley_b/step_wood_04.ogg")],
	[preload("res://assets/audio/foley_b/step_stone_01.ogg"), preload("res://assets/audio/foley_b/step_stone_02.ogg"), preload("res://assets/audio/foley_b/step_stone_03.ogg")],
]
var _hold_time: float = 0.0
var _hold_target: Node = null
var _drop_hold_time: float = 0.0
var _hint_timer: float = 0.0
var _hint_reveal := TextReveal.new()
var _hint_uses_reveal := false
var _hint_full_text: String = ""
var _hint_chars: float = 0.0
var _hint_chars_per_second := TextReveal.HINT_CHARACTERS_PER_SECOND
var _last_thought_phase_key: String = ""
var _hud_suppressed: bool = false
var _interaction_hidden: bool = false
var _look_enabled: bool = true
var phase_thoughts_enabled: bool = true


## Scripted inventory props and ordinary pickups share one occupancy decision.
## An owner may replace its own tool, never somebody else's payload.
func has_scripted_hands() -> bool:
	return is_instance_valid(_scripted_hand_owner) and not _scripted_hand_owner.is_queued_for_deletion()


func hands_available(owner: Node = null) -> bool:
	return not is_instance_valid(held_item) and (not has_scripted_hands() or _scripted_hand_owner == owner)


func claim_scripted_hands(owner: Node) -> bool:
	if not is_instance_valid(owner) or not hands_available(owner):
		return false
	if _scripted_hand_owner != owner:
		_scripted_hand_owner = owner
		hand_occupancy_changed.emit()
	return true


func release_scripted_hands(owner: Node) -> void:
	if _scripted_hand_owner == owner:
		_scripted_hand_owner = null
		hand_occupancy_changed.emit()


func hold_item(item: Node3D) -> bool:
	return _receive_hand_item(item, true)


## A scripted gift must never silently discard the item the player is using.
## Its caller keeps the original node and can offer it again when hands are free.
func give_new_item(item: Node3D) -> bool:
	return _receive_hand_item(item, false)


func _receive_hand_item(item: Node3D, allow_ordinary_swap: bool) -> bool:
	if not is_instance_valid(item) or item.is_queued_for_deletion() or has_scripted_hands():
		return false
	if held_item == item:
		return true
	if is_instance_valid(held_item):
		# Placement-only items must reach their authored destination; a second
		# pickup cannot treat them as normal trash or invoke their drop callback.
		if not allow_ordinary_swap or held_item.has_method("placement_prompt"):
			return false
		drop_held_item()
		if not hands_available() or not is_instance_valid(item) or item.is_queued_for_deletion():
			return false
	held_item = item
	if item.has_method("on_picked_up"):
		item.on_picked_up(hand_slot)
	else:
		if item.get_parent() == null:
			hand_slot.add_child(item)
		elif item.get_parent() != hand_slot:
			item.reparent(hand_slot, false)
		if item is RigidBody3D:
			item.freeze = true
			item.collision_layer = 0
			item.collision_mask = 0
		if "is_held" in item:
			item.is_held = true
		item.transform = Transform3D.IDENTITY
	hand_occupancy_changed.emit()
	return true


func hand_item_to(item: Node3D, recipient: Node3D) -> bool:
	if not is_instance_valid(item) or item.is_queued_for_deletion() or held_item != item \
			or not is_instance_valid(recipient) or not recipient.is_inside_tree() \
			or recipient.is_queued_for_deletion() or item.get_parent() != hand_slot \
			or recipient == item or recipient == hand_slot or item.is_ancestor_of(recipient):
		return false
	item.reparent(recipient, false)
	held_item = null
	hand_occupancy_changed.emit()
	return true


func consume_held_item() -> void:
	var item := held_item
	held_item = null
	if is_instance_valid(item):
		item.queue_free()
		hand_occupancy_changed.emit()


func drop_held_item() -> void:
	if held_item == null or not is_instance_valid(held_item):
		held_item = null
		return
	var item := held_item
	held_item = null
	var forward := -head.global_transform.basis.z.normalized()
	var drop_xform := Transform3D(Basis.IDENTITY, head.global_position + forward * 0.75)
	if item.has_method("on_dropped"):
		item.on_dropped(drop_xform, forward * 3.0 + Vector3.UP * 1.2)
	else:
		var root := get_tree().current_scene
		if item.get_parent():
			item.get_parent().remove_child(item)
		root.add_child(item)
		item.global_transform = drop_xform
	hand_occupancy_changed.emit()


func update_toast_bar(progress: float, min_spot: float, max_spot: float, show_bar: bool, kind := "toast") -> void:
	toast_bar.visible = show_bar
	if not show_bar:
		return
	if kind != _timing_kind:
		_timing_kind = kind
		var anchor_width := 151.0 if kind == "cross" else 119.0
		toast_bar.offset_left = -anchor_width
		toast_bar.offset_right = anchor_width
		toast_bar.offset_bottom = 44 if kind == "cross" else 53
		toast_sweet_spot.color = Color("#929292") if kind == "cross" else Color("#565656")
		toast_sweet_spot.size.y = 4 if kind == "cross" else 13
		toast_cursor.position.y = -8 if kind == "cross" else -2
		toast_cursor.size = Vector2(2,20) if kind == "cross" else Vector2(5,17)
		_timing_name.text = "Крепление креста" if kind == "cross" else "Тостер"
		_timing_name.reset_size()
		for notch in _timing_forks:
			notch.visible = kind == "cross"
			notch.size = Vector2(2,13)
			notch.position.y = -5
	var bar_w := toast_bar.size.x
	toast_sweet_spot.position.x = min_spot * bar_w
	toast_sweet_spot.size.x = (max_spot - min_spot) * bar_w
	toast_cursor.position.x = clampf(progress, 0.0, 1.0) * bar_w - toast_cursor.size.x*.5
	if kind == "cross":
		_timing_forks[0].position.x = min_spot * bar_w
		_timing_forks[1].position.x = max_spot * bar_w


func has_active_hint() -> bool:
	return _hint_manual or _hint_timer > 0.0


func show_manual_caption(text: String, speaker := UI.HERO_THOUGHT) -> void:
	show_temp_hint(text, 0.0, speaker != UI.HERO_THOUGHT, speaker, true)


func wait_for_manual_caption() -> void:
	var line := _hint_serial
	while _hint_manual and _hint_serial == line and is_inside_tree():
		await get_tree().physics_frame


func say_manual_line(text: String, speaker := UI.HERO_THOUGHT) -> void:
	show_manual_caption(text, speaker)
	await wait_for_manual_caption()


func show_temp_hint(text: String, duration: float = 2.8, spoken := false, speaker := UI.HERO_THOUGHT, manual := false) -> void:
	# World feedback cannot replace a line that is still awaiting the player.
	if _hint_manual and not manual:
		return
	_hint_serial += 1
	_hint_manual = manual
	_hint_continue.hide()
	var hero := UI.is_hero_speaker(speaker)
	var backing := hint_label.get_node("PlainBlack")
	backing.visible = not hero
	backing.group_phrases = spoken or not speaker.is_empty()
	_hint_reveal.reset()
	_hint_uses_reveal = spoken or not speaker.is_empty()
	_hint_full_text = text
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if speaker == UI.HERO_THOUGHT else HORIZONTAL_ALIGNMENT_LEFT
	_hint_chars = 0.0
	hint_label.text = UI.BACKING.spaced_pairs(text) if backing.visible and backing.group_phrases else text
	hint_label.visible_characters = 0
	_hint_speaker.text = "" if hero else speaker
	_hint_speaker.reset_size()
	_hint_speaker.hide()
	hint_label.modulate.a = 1.0
	hint_label.visible = not _overlay_masks_hud
	if _hint_uses_reveal:
		var thought := speaker == UI.HERO_THOUGHT and not spoken
		_hint_fade_seconds = TextReveal.THOUGHT_FADE_SECONDS if thought else .45
		var reveal_seconds := _hint_reveal.start(hint_label, TextReveal.MAX_SECONDS, true, manual or hero or spoken, speaker == UI.HERO_THOUGHT)
		# Thoughts stay fully legible after typing, then disappear softly.
		var hold := maxf(duration + 1.2, 3.15 + float(text.length()) * .017) if thought else maxf(duration, .95)
		_hint_timer = reveal_seconds + hold + (_hint_fade_seconds if thought else 0.0)
	else:
		_hint_fade_seconds = .45
		# Match the speed chosen for ordinary text without changing how
		# speaker-less feedback is styled or handled by input.
		_hint_chars_per_second = TextReveal.HINT_CHARACTERS_PER_SECOND * (1.0 if manual else TapePreferences.text_speed)
		_hint_timer = duration + float(text.length()) / _hint_chars_per_second


func _call_interact(target: Node) -> void:
	for m in target.get_method_list():
		if m.name == "interact":
			if m.args.size() >= 1:
				target.interact(self)
			else:
				target.interact()
			return


func _stop_hold() -> void:
	var ending := _hold_target
	_hold_time = 0.0
	_drop_hold_time = 0.0
	_hold_target = null
	hold_bar.visible = false
	if is_instance_valid(ending) and ending.has_method("end_hold"):
		ending.end_hold()


func _foot_surface() -> int:
	if _dream_local:
		return FootSurface.WOOD if _dream_inside else FootSurface.SNOW
	var feet := global_position
	if feet.y < -20.0: # physical bath rooms are staged below the courtyard
		return FootSurface.STONE
	if feet.y > 3.1: # roof planks and proposed traverse
		return FootSurface.WOOD
	if feet.y < -.085:
		return FootSurface.SNOW
	if (feet.x > 6.27 and feet.x < 15.0 and feet.z < 3.0 and feet.z > -9.0) or (feet.x > 9.0 and feet.z < -18.25):
		return FootSurface.WOOD
	return FootSurface.STONE


func set_footstep_scene_trim(db: float) -> void:
	_step_scene_trim_db = minf(0.0,db)


func _play_ground_step() -> void:
	if not _step_player:
		return
	var surface := _foot_surface()
	var choices: Array = FOOTSTEPS[surface]
	var previous: int = _last_step[surface]
	var idx := randi_range(0, choices.size() - 1)
	if previous >= 0:
		idx = (previous + randi_range(1, choices.size() - 1)) % choices.size()
	_last_step[surface] = idx
	_step_player.volume_db = StepMix.WALK_DB + _step_scene_trim_db
	if surface == FootSurface.SNOW:
		_step_player.volume_db += StepMix.SNOW_TRIM_DB
	if _dream_local and _dream_inside:
		_step_player.volume_db += StepMix.DREAM_INTERIOR_TRIM_DB
	elif is_instance_valid(_footstep_wind) and _footstep_wind.has_method("get_acoustic_cover"):
		_step_player.volume_db += float(_footstep_wind.call("get_acoustic_cover")) * StepMix.COVER_TRIM_DB
	_step_player.stream = choices[idx]
	_step_player.pitch_scale = randf_range(0.964, 1.045)
	_step_player.play()


func _physics_process(delta: float) -> void:
	_update_hint(delta)
	if not Input.is_action_pressed("interact"):
		_interact_release_gate = false
	if is_fading or (not can_move and not is_instance_valid(_scripted_interaction)):
		_stop_hold()
		return
	if can_move:
		_move_player(delta)
	_update_interaction(delta)


func _move_player(delta: float) -> void:
	var profile: MotionProfile = first_person_motion if first_person_motion else DEFAULT_MOTION
	var grounded := is_on_floor()
	var jumping := grounded and Input.is_action_just_pressed("ui_accept")
	if not grounded:
		velocity.y -= gravity * delta
	elif jumping:
		velocity.y = jump_velocity

	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var world_dir := transform.basis * Vector3(input_dir.x, 0, input_dir.y)
	var intent := Vector2(world_dir.x, world_dir.z).normalized() * input_dir.length()
	var ground_speed := speed * profile.walk_speed_scale
	# Keep the authored takeoff/air control and range, including the roof and Christmas tree.
	var ground_walk := grounded and not jumping
	var desired := intent * (ground_speed if ground_walk else speed)
	var planar := Vector2(velocity.x, velocity.z)
	if _reset_ground_velocity:
		planar = Vector2.ZERO
		_reset_ground_velocity = false
	var rate := profile.braking if intent.is_zero_approx() else profile.acceleration
	planar = planar.move_toward(desired, rate * delta) if ground_walk and rate > 0.0 else desired
	velocity.x = planar.x
	velocity.z = planar.y
	move_and_slide()

	var pace := 0.0
	if ground_walk and is_on_floor() and not intent.is_zero_approx():
		# Measure actual travel relative to the floor: no steps or sway into a wall,
		# in the air or while simply riding a moving platform.
		var floor_relative := get_real_velocity() - get_platform_velocity()
		pace = minf(Vector2(floor_relative.x, floor_relative.z).length(), ground_speed)
	var stepped := _gait.advance(delta, pace, ground_speed, profile)
	if stepped:
		_play_ground_step()
	if _look_enabled:
		_apply_camera_gait()
	else:
		_restore_lens()


func _apply_camera_gait() -> void:
	if _gait.offset.is_zero_approx() and _gait.angles.is_zero_approx():
		_restore_lens()
		return
	# Keep Head/RayCast3D/HandSlot stable; this is only PhantomCamera's player lens.
	_player_lens.transform = _lens_rest * Transform3D(Basis.from_euler(_gait.angles), _gait.offset)
	_gait_applied = true


func _restore_lens() -> void:
	if _gait_applied and is_instance_valid(_player_lens):
		_player_lens.transform = _lens_rest
	_gait_applied = false


func _reset_camera_gait() -> void:
	if _gait:
		_gait.reset()
	_restore_lens()


func _update_interaction(delta: float) -> void:
	if _interaction_hidden or _overlay_masks_hud:
		prompt_label.visible = false
		_stop_hold()
		return
	var gated := _interact_release_gate
	var scripted := is_instance_valid(_scripted_interaction)
	if not scripted and is_instance_valid(held_item) and held_item.has_method("placement_prompt"):
		prompt_label.text = held_item.placement_prompt(self)
		prompt_label.visible = true
		hold_bar.visible = false
		if not gated and Input.is_action_just_pressed("interact") and held_item.can_place(self):
			drop_held_item()
		return
	var target: Node = _scripted_interaction if scripted else raycast.get_collider() as Node
	if _hold_target and (_hold_target != target or not Input.is_action_pressed("interact")):
		_stop_hold()
	if target and target.has_method("hold_interact") and (not target.has_method("requires_hold") or target.requires_hold()):
		_drop_hold_time = 0.0
		var duration: float = target.get_hold_duration() if target.has_method("get_hold_duration") else 1.5
		var hold_prompt: String = target.get_prompt() if target.has_method("get_prompt") else "[Удерживайте E]"
		prompt_label.text = hold_prompt
		prompt_label.visible = hold_prompt != ""
		if not gated and hold_prompt != "" and Input.is_action_pressed("interact"):
			if _hold_target != target:
				_hold_target = target
				if target.has_method("begin_hold"):
					target.begin_hold()
				_hold_time = 0.0
			_hold_time += delta
			hold_bar.visible = true
			hold_bar.value = clampf(_hold_time / maxf(duration, 0.01), 0.0, 1.0)
			if target.has_method("update_hold_progress"):
				target.update_hold_progress(hold_bar.value)
			if _hold_time >= duration:
				_hold_time = 0.0
				_hold_target = null
				hold_bar.visible = false
				if target.has_method("requires_release_after_hold") and target.requires_release_after_hold():
					lock_interact_until_released()
				target.hold_interact()
		else:
			_stop_hold()
	elif target and target.has_method("interact"):
		_hold_time = 0.0
		_hold_target = null
		_drop_hold_time = 0.0
		hold_bar.visible = false
		var prompt: String = target.get_prompt() if target.has_method("get_prompt") else "[E] Взаимодействовать"
		prompt_label.text = prompt
		prompt_label.visible = prompt != ""
		if not gated and prompt != "" and Input.is_action_just_pressed("interact"):
			_call_interact(target)
	else:
		_hold_time = 0.0
		_hold_target = null
		if not scripted and is_instance_valid(held_item):
			prompt_label.text = held_item.drop_prompt() if held_item.has_method("drop_prompt") else "[Удерживайте E] Выбросить предмет"
			prompt_label.visible = true
			if not gated and Input.is_action_pressed("interact"):
				_drop_hold_time += delta
				hold_bar.visible = true
				hold_bar.value = clampf(_drop_hold_time / 0.45, 0.0, 1.0)
				if _drop_hold_time >= 0.45:
					_drop_hold_time = 0.0
					hold_bar.visible = false
					drop_held_item()
			else:
				_drop_hold_time = 0.0
				hold_bar.visible = false
		else:
			_drop_hold_time = 0.0
			hold_bar.visible = false
			prompt_label.visible = false


func _update_hint(delta: float) -> void:
	if _overlay_masks_hud or not has_active_hint():
		return
	if not _hint_manual:
		_hint_timer -= delta
	if _hint_uses_reveal:
		if _hint_reveal.is_active():
			var before := hint_label.visible_characters
			_hint_reveal.advance(delta)
			if before != hint_label.visible_characters:
				_place_hint_speaker()
	elif _hint_chars < _hint_full_text.length():
		_hint_chars = minf(_hint_chars + _hint_chars_per_second * delta, float(_hint_full_text.length()))
		hint_label.visible_characters = int(_hint_chars)
		_place_hint_speaker()
	if _hint_manual:
		_hint_continue.visible = not _hint_reveal.is_active()
		return
	if _hint_timer < _hint_fade_seconds:
		hint_label.modulate.a = maxf(_hint_timer / _hint_fade_seconds, 0.0)
	if _hint_timer <= 0.0:
		hint_label.visible = false
