extends DialogueLabel

const UI := preload("res://scenes/ui/tape_ui.gd")
const TextReveal := preload("res://scenes/ui/tape_text_reveal.gd")
const TypingAudio := preload("res://scenes/ui/tape_typing_audio.gd")

var _reveal_generation := 0
var _pending_inline: Array[Dictionary] = []


func _ready() -> void:
	visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	spoke.connect(_on_glyph)
	add_theme_stylebox_override("normal", UI.panel(Color.TRANSPARENT, Color.TRANSPARENT, Vector2(18, 6)))
	UI.back_label(self, false, true)


func _on_glyph(letter: String, _index: int, _speed: float) -> void:
	if TextReveal.is_letter_or_number(letter):
		TypingAudio.tick(self, dialogue_line != null and dialogue_line.character == UI.HERO_THOUGHT)


func is_reveal_pending() -> bool:
	# DialogueLabel's public is_typing is temporarily false during authored waits.
	return _is_typing


func type_out() -> void:
	TypingAudio.stop(self)
	_reveal_generation += 1
	_is_awaiting_mutation = false
	_pending_inline.clear()
	super.type_out()


func skip_typing() -> void:
	if not _is_typing:
		return
	TypingAudio.stop(self)
	_reveal_generation += 1
	_is_awaiting_mutation = false
	var manager := Engine.get_singleton("DialogueManager")
	# The current command is already running. Only fast-forward siblings that
	# haven't started, and leave the next line independent of the old await.
	while not _pending_inline.is_empty():
		manager._run_mutation(_pending_inline.pop_front(), dialogue_line.extra_game_states, true)
	super.skip_typing()


func _mutate_inline_mutations(index: int) -> void:
	if dialogue_line.inline_mutations.is_empty() or _already_mutated_indices.has(index):
		return
	var commands: Array[Dictionary] = []
	for entry: Array in dialogue_line.inline_mutations:
		if entry[0] > index:
			break
		if entry[0] == index:
			commands.append(entry[1])
	if commands.is_empty():
		return
	_already_mutated_indices.append(index)
	var manager := Engine.get_singleton("DialogueManager")
	if _is_skipping_mutations:
		for command in commands:
			manager._run_mutation(command, dialogue_line.extra_game_states, true)
		return
	_pending_inline.assign(commands)
	_is_awaiting_mutation = true
	var generation := _reveal_generation
	var game_states: Array = dialogue_line.extra_game_states
	while not _pending_inline.is_empty():
		await manager._mutate(_pending_inline.pop_front(), game_states, true)
		if _reveal_generation != generation:
			return
	_is_awaiting_mutation = false


func _update_text() -> void:
	if not is_instance_valid(dialogue_line):
		text = ""
		return
	var thought: bool = dialogue_line.character == UI.HERO_THOUGHT
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if thought else HORIZONTAL_ALIGNMENT_LEFT
	visible_characters_behavior = TextServer.VC_CHARS_BEFORE_SHAPING if thought else TextServer.VC_CHARS_AFTER_SHAPING
	var speech := not UI.is_hero_speaker(dialogue_line.character)
	var copy: String = dialogue_line.text
	text = UI.BACKING.spaced_pairs(copy) if speech and not copy.contains("[") else copy
	if has_node("PlainBlack"):
		$PlainBlack.visible = speech
