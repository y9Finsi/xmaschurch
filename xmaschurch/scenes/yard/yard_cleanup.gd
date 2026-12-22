extends Node3D

const Cues := preload("res://scripts/game_cues.gd")

## Контроллер уборки двора (clean_yard) и нарастающих следов из леса по дням.

var _last_day: int = -1
var _spots: Array[Node] = []


func _ready() -> void:
	for child in get_children():
		if child.has_signal("cleaned"):
			_spots.append(child)
			child.cleaned.connect(_on_spot_cleaned)
	GameState.state_changed.connect(_on_state_changed)
	_on_state_changed()


func _on_state_changed() -> void:
	if GameState.day != _last_day:
		_last_day = GameState.day
		for s in _spots:
			if s.name == "Branch1":
				s.required_for_cleanup = GameState.day < 3
			if s.has_method("reset_for_new_day"):
				s.reset_for_new_day()

	$Landmarks/FootprintsDay2.visible = GameState.day >= 2
	$Landmarks/FootprintsDay3.visible = GameState.day >= 3


func _on_spot_cleaned(spot: Node) -> void:
	if not spot.required_for_cleanup:
		return
	var total := 0
	var done := 0
	for s in _spots:
		if s.required_for_cleanup and s.available_today():
			total += 1
			if s.is_cleaned:
				done += 1
	var player := get_tree().get_first_node_in_group("player")
	if player and player.has_method("show_temp_hint"):
		player.show_temp_hint("Уборка двора: %d из %d" % [done, total], 1.65, false, "")
	if GameState.day >= 2 and total > 0:
		GameState.report_task_progress("clean_yard", float(done) / total)
	if done == total and total > 0:
		GameState.complete_task("clean_yard")
	elif spot.name.begins_with("Snow") or "снег" in spot.prompt_text.to_lower():
		Cues.snow(self)
