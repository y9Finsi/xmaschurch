extends StaticBody3D

## Точка уборки во дворе: удерживать E hold_duration секунд.

signal cleaned(spot: Node)

@export var prompt_text: String = "Убрать"
@export var hold_duration: float = 1.6
@export var min_day: int = 1
@export var max_day: int = -1
@export var required_for_cleanup := true
@export var clean_sound: AudioStream
@export var whisper_on_clean: bool = false
@export var thought_on_clean: String = ""

var is_cleaned: bool = false


func _ready() -> void:
	GameState.state_changed.connect(refresh_for_day)
	refresh_for_day()


func available_today() -> bool:
	if GameState.day == 3: return false # A distinct set of delivery debris.
	if GameState.day2_waiting_for_breakfast():
		return false
	return GameState.day != 1 and GameState.day >= min_day and (max_day < 0 or GameState.day <= max_day)


func refresh_for_day() -> void:
	var active := available_today() and not is_cleaned
	if required_for_cleanup:
		active = active and GameState.current_tasks.has("clean_yard") and not GameState.current_tasks["clean_yard"]
	visible = active
	collision_layer = 2 if active else 0
	collision_mask = 0


func reset_for_new_day() -> void:
	is_cleaned = false
	refresh_for_day()


func get_prompt() -> String:
	return "[Удерживайте E] " + prompt_text


func get_hold_duration() -> float:
	return hold_duration


func hold_interact() -> void:
	if is_cleaned or not visible:
		return
	is_cleaned = true
	refresh_for_day()
	if clean_sound:
		_play_sound(clean_sound, 0.96, -10.5)
	elif whisper_on_clean:
		_play_sound(preload("res://assets/audio/foley_b/branch_lift.ogg"), 0.96, -13.0)
	if not thought_on_clean.is_empty():
		var player := get_tree().get_first_node_in_group("player")
		if player and player.has_method("show_temp_hint"):
			player.show_temp_hint(thought_on_clean, 3.2)
	cleaned.emit(self)


func _play_sound(stream: AudioStream, pitch: float, db: float) -> void:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.pitch_scale = pitch
	p.volume_db = db
	p.unit_size = 2.0
	p.max_distance = 9.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
