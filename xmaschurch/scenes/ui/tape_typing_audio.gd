extends RefCounted
## Short, dry key sound shared by both subtitle renderers and thoughts.
## Call only for newly revealed glyphs, never on instant reveal or held input.

const SAMPLE := preload("res://assets/audio/ui/typing_key.wav")
const PLAYER_NAME := &"TapeTypingTick"
const MIN_INTERVAL_MS := 92
const TEXT_VOLUME_DB := -27.0

static var _last_tick_ms := -MIN_INTERVAL_MS


static func tick(label: Control, thought := false) -> void:
	if not is_instance_valid(label) or not label.is_inside_tree():
		return
	if not label.can_process() or not label.is_visible_in_tree():
		return

	var now := Time.get_ticks_msec()
	if now - _last_tick_ms < MIN_INTERVAL_MS:
		return

	var player := label.get_node_or_null(NodePath(PLAYER_NAME)) as AudioStreamPlayer
	if not player:
		player = AudioStreamPlayer.new()
		player.name = PLAYER_NAME
		player.stream = SAMPLE
		player.bus = &"Master"
		label.add_child(player)
	_last_tick_ms = now
	player.volume_db = -19. if thought else TEXT_VOLUME_DB
	player.pitch_scale = randf_range(.83,.94) if thought else randf_range(.94,1.06)
	player.play()


static func stop(label: Control) -> void:
	if not is_instance_valid(label):
		return
	var player := label.get_node_or_null(NodePath(PLAYER_NAME)) as AudioStreamPlayer
	if player:
		player.stop()
