extends Node

## Presentation matrix only: the production story now chooses at SnowRoad,
## not through the removed altar score threshold. Real route and transition
## checks live in smoke_campaign and manual_dialogue_routes_probe.
const Ending := preload("res://scenes/ui/ending_screen.tscn")


func _ready() -> void:
	get_tree().create_timer(50.0, true, false, true).timeout.connect(func():
		push_error("ENDING_MATRIX timeout")
		get_tree().quit(1)
	)
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.current_scene = null
	var cases := [
		["family", "Дальше ты сам", "active", Vector2i(7, 0)],
		["father", "Конец", "active", Vector2i(0, 7)],
		["angel", "Дальше ты сам", "archive-card", Vector2i(4, 0)],
		["demon", "Новый пастырь", "archive-card", Vector2i(0, 4)],
		["bad", "Под ёлкой", "archive-card", Vector2i(1, 1)],
	]
	for c: Array in cases:
		GameState.reset_game()
		var id: String = c[0]
		var scores: Vector2i = c[3]
		GameState.temptation = scores.x
		GameState.faith = scores.y
		GameState.last_ending = id
		if id == "family":
			# Verify the actual family wake commit under a high temptation score.
			GameState.wake_after_snow_road(GameState.SnowRoadChoice.FAMILY)
			assert(GameState.day == 4 and GameState.phase == GameState.Phase.DAY)
			assert(GameState.snow_road_choice == GameState.SnowRoadChoice.FAMILY and GameState.last_ending.is_empty())
			GameState.last_ending = id # The presentation fixture begins after Day 4.
		var screen := Ending.instantiate() as CanvasLayer
		add_child(screen)
		assert(screen.title_label.text == c[1] and GameState.last_ending == id)
		assert(Vector2i(GameState.temptation, GameState.faith) == scores, "Outcome presentation must not remap or change scores")
		assert(not screen.retry_btn.visible, "Restart remains blocked before credits")
		print("ENDING_MATRIX id=", id, " scope=", c[2], " scores=", scores)
		screen.queue_free()
		await tree.process_frame
		await tree.process_frame
	GameState.reset_game()
	print("ENDING_MATRIX_RESULT fails=0 cases=", cases.size(), " scope=presentation")
	tree.quit()
