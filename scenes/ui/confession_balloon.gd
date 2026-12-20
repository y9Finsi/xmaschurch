class_name ConfessionBalloon extends CanvasLayer

const UI := preload("res://scenes/ui/tape_ui.gd")
const TextReveal := preload("res://scenes/ui/tape_text_reveal.gd")
const SpokenLabel := preload("res://scenes/ui/spoken_dialogue_label.gd")
## A basic dialogue balloon for use with Dialogue Manager.


## The dialogue resource
@export var dialogue_resource: DialogueResource

## Start from a given cue when using balloon as a [Node] in a scene.
@export var start_from_cue: String = ""

## If running as a [Node] in a scene then auto start the dialogue.
@export var auto_start: bool = false

## If all other input is blocked as long as dialogue is shown.
@export var will_block_other_input: bool = true

## The action to use for advancing the dialogue
@export var next_action: StringName = &"ui_accept"

## The action to use to skip typing the dialogue
@export var skip_action: StringName = &"ui_cancel"

## A sound player for voice lines (if they exist).
@onready var audio_stream_player: AudioStreamPlayer = %AudioStreamPlayer

## Temporary game states
var temporary_game_states: Array = []
var keyboard_choices := true
var _choice_mouse := false
var _advancing := false
var _silence_pending := false
var _swallow_click_release := false
var typing_pace := 1.0
## Some authored sounds/silences must finish before E may move on.
var minimum_silence := 0.0
var _eligible: Array[Control] = []
var _prior_mouse := Input.MOUSE_MODE_CAPTURED

## See if we are waiting for the player
var is_waiting_for_input: bool = false

## See if we are running a long mutation and should hide the balloon
var will_hide_balloon: bool = false

## A dictionary to store any ephemeral variables
var locals: Dictionary = {}

var _locale: String = TranslationServer.get_locale()

## The current line
var dialogue_line: DialogueLine:
	set(value):
		if value:
			dialogue_line = value
			apply_dialogue_line()
		else:
			# The dialogue has finished so close the balloon
			if owner == null:
				queue_free()
			else:
				hide()
	get:
		return dialogue_line

## A cooldown timer for delaying the balloon hide when encountering a mutation.
var mutation_cooldown: Timer = Timer.new()

## The base balloon anchor
@onready var balloon: Control = %Balloon

## The label showing the name of the currently speaking character
@onready var character_label: RichTextLabel = %CharacterLabel

## The label showing the currently spoken dialogue
@onready var dialogue_label: SpokenLabel = %DialogueLabel

## The menu of responses
@onready var responses_menu: DialogueResponsesMenu = %ResponsesMenu

## Indicator to show that player can progress dialogue.
@onready var progress: Polygon2D = %Progress


## The confession caller also lets E/Enter and a captured click advance a line.
func prepare_keyboard_choices() -> void:
	keyboard_choices = true

func _ready() -> void:
	balloon.hide()
	balloon.visibility_changed.connect(_sync_world_hud)
	visibility_changed.connect(_sync_world_hud)
	var page := $Balloon/MarginContainer as MarginContainer
	page.offset_top = -44
	page.offset_bottom = -44
	page.grow_vertical = Control.GROW_DIRECTION_BEGIN
	var container := $Balloon/MarginContainer/PanelContainer as PanelContainer
	container.clip_children = CanvasItem.CLIP_CHILDREN_DISABLED
	container.size_flags_vertical = Control.SIZE_SHRINK_END
	container.add_theme_stylebox_override("panel", UI.panel(Color.TRANSPARENT, Color.TRANSPARENT, Vector2(9,4)))
	var inset := $Balloon/MarginContainer/PanelContainer/MarginContainer as MarginContainer
	for side in ["left", "right", "top", "bottom"]:
		inset.add_theme_constant_override("margin_" + side, 0)
	var column := character_label.get_parent() as VBoxContainer
	column.alignment = BoxContainer.ALIGNMENT_END
	column.add_theme_constant_override("separation", 8)
	character_label.modulate.a = 1
	_fit_dialogue()
	get_viewport().size_changed.connect(_fit_dialogue)
	TapePreferences.changed.connect(_fit_dialogue)
	progress.color = UI.EMPHASIS
	progress.scale = Vector2(.58,.58)
	responses_menu.auto_configure_focus = false
	responses_menu.auto_focus_first_item = false
	Engine.get_singleton("DialogueManager").mutated.connect(_on_mutated)

	# If the responses menu doesn't have a next action set, use this one
	if responses_menu.next_action.is_empty():
		responses_menu.next_action = next_action
	responses_menu.mouse_filter = Control.MOUSE_FILTER_PASS

	mutation_cooldown.timeout.connect(_on_mutation_cooldown_timeout)
	add_child(mutation_cooldown)

	if auto_start:
		if not is_instance_valid(dialogue_resource):
			assert(false, DMConstants.get_error_message(DMConstants.ERR_MISSING_RESOURCE_FOR_AUTOSTART))
		start()


func _fit_dialogue() -> void:
	var page := $Balloon/MarginContainer as MarginContainer
	UI.fit_caption_width(page)
	UI.style_spoken_caption(dialogue_label)
	UI.style_speaker(character_label)


func _input(event: InputEvent) -> void:
	if not visible or not balloon.is_visible_in_tree():
		return
	if _swallow_click_release and TextReveal.is_emulated_pointer(event):
		get_viewport().set_input_as_handled()
		return
	var click := TextReveal.is_pointer(event)
	if click and not event.is_pressed() and _swallow_click_release:
		_swallow_click_release = false
		get_viewport().set_input_as_handled()
		return
	if responses_menu.visible:
		if event.is_echo() and TextReveal.is_advance_event(event, next_action):
			get_viewport().set_input_as_handled()
		return
	if event.is_pressed() and TextReveal.is_advance_event(event, next_action):
		get_viewport().set_input_as_handled()
		if click:
			_swallow_click_release = true
		if not event.is_echo():
			_advance_from_input()


func _process(_delta: float) -> void:
	if is_instance_valid(dialogue_line):
		progress.visible = is_waiting_for_input


func _unhandled_input(_event: InputEvent) -> void:
	# Only the balloon is allowed to handle input while it's showing
	if will_block_other_input and visible and balloon.is_visible_in_tree():
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	## Detect a change of locale and update the current dialogue line to show the new language
	if what == NOTIFICATION_TRANSLATION_CHANGED and _locale != TranslationServer.get_locale() and is_instance_valid(dialogue_label):
		_locale = TranslationServer.get_locale()
		var visible_ratio: float = dialogue_label.visible_ratio
		if not is_instance_valid(dialogue_line):
			return
		await dialogue_line.refresh()
		if visible_ratio < 1:
			dialogue_label.skip_typing()


## Start some dialogue
func start(with_dialogue_resource: DialogueResource = null, cue: String = "", extra_game_states: Array = []) -> void:
	temporary_game_states = [self] + extra_game_states
	is_waiting_for_input = false
	if is_instance_valid(with_dialogue_resource):
		dialogue_resource = with_dialogue_resource
	if not cue.is_empty():
		start_from_cue = cue
	dialogue_line = await dialogue_resource.get_next_dialogue_line(start_from_cue, temporary_game_states)
	show()


## Apply any changes to the balloon given a new [DialogueLine].
func apply_dialogue_line() -> void:
	mutation_cooldown.stop()
	_advancing = false
	_silence_pending = false
	var shown_line := dialogue_line
	audio_stream_player.stop()

	progress.hide()
	is_waiting_for_input = false
	balloon.focus_mode = Control.FOCUS_ALL

	character_label.text = tr(dialogue_line.character, "dialogue")
	character_label.visible = not character_label.text.is_empty() and not UI.is_hero_speaker(dialogue_line.character)

	dialogue_label.hide()
	dialogue_label.dialogue_line = dialogue_line

	(character_label.get_parent() as VBoxContainer).add_theme_constant_override("separation", 8)
	responses_menu.hide()
	_restore_choice_mouse()
	_eligible.clear()
	responses_menu.responses = dialogue_line.responses
	for item in responses_menu.get_children():
		if not item is Button:
			continue
		UI.choice_button(item, item.text, 42.0, true)
		if not item.disabled:
			_eligible.append(item)
			item.pressed.connect(_on_responses_menu_response_selected.bind(item.get_meta("response")))
	UI.vertical_navigation(_eligible)

	# Show our balloon
	balloon.show()
	balloon.grab_focus()
	will_hide_balloon = false

	dialogue_label.show()
	if not dialogue_line.text.is_empty():
		var count := maxi(1, dialogue_label.get_total_character_count())
		var thought := UI.is_hero_speaker(dialogue_line.character) and dialogue_line.character == UI.HERO_THOUGHT
		dialogue_label.seconds_per_step = TextReveal.duration_for(count, TextReveal.MAX_SECONDS, thought) / (float(count) * clampf(typing_pace, .88, 1.15))
		# Authored [wait] tags still pace the reveal; ordinary punctuation does not pause.
		dialogue_label.pause_at_characters = ""
		dialogue_label.type_out()
		await dialogue_label.finished_typing
		if dialogue_line != shown_line:
			return

	# Wait for next line
	if dialogue_line.has_tag("voice"):
		audio_stream_player.stream = load(dialogue_line.get_tag_value("voice"))
		audio_stream_player.play()
	# Voice is optional ambience; it never advances a line.
	if not _eligible.is_empty():
		balloon.focus_mode = Control.FOCUS_NONE
		_prior_mouse = Input.mouse_mode
		_choice_mouse = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		(character_label.get_parent() as VBoxContainer).add_theme_constant_override("separation", 16)
		responses_menu.show()
		_eligible[0].grab_focus()
	else:
		# A scripted minimum silence is presentation, never an auto-turn.
		if minimum_silence > 0.0:
			_silence_pending = true
			await get_tree().create_timer(minimum_silence, false).timeout
			if dialogue_line != shown_line:
				return
			_silence_pending = false
		is_waiting_for_input = true
		balloon.focus_mode = Control.FOCUS_ALL
		balloon.grab_focus()


## Go to the next line
func next(next_id: String) -> void:
	if _advancing:
		return
	_advancing = true
	_silence_pending = false
	is_waiting_for_input = false
	dialogue_line = await dialogue_resource.get_next_dialogue_line(next_id, temporary_game_states)


#region Signals


func _on_mutation_cooldown_timeout() -> void:
	if will_hide_balloon:
		will_hide_balloon = false
		balloon.hide()


func _on_mutated(mutation: Dictionary) -> void:
	if not mutation.is_inline:
		is_waiting_for_input = false
		will_hide_balloon = true
		mutation_cooldown.start(0.1)


func _advance_from_input() -> void:
	if _advancing or not is_instance_valid(dialogue_line):
		return
	if dialogue_label.is_reveal_pending():
		dialogue_label.skip_typing()
		return
	if is_waiting_for_input and not _silence_pending and _eligible.is_empty():
		next(dialogue_line.next_id)


func _restore_choice_mouse() -> void:
	if _choice_mouse:
		_choice_mouse = false
		Input.mouse_mode = _prior_mouse


func _sync_world_hud(active := true) -> void:
	var player := get_tree().get_first_node_in_group("player")
	if is_instance_valid(player) and player.has_method("mask_world_hud"):
		player.mask_world_hud(active and visible and balloon.is_visible_in_tree(), get_instance_id())


func _exit_tree() -> void:
	_restore_choice_mouse()
	_sync_world_hud(false)


func _on_responses_menu_response_selected(response: DialogueResponse) -> void:
	if _advancing or not responses_menu.is_visible_in_tree():
		return
	responses_menu.hide()
	_restore_choice_mouse()
	next(response.next_id)


#endregion
