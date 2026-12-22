extends Node

## Tests the production choice and ending scene with synthetic boundary scores.
## Real routes and reset: smoke_campaign.tscn -- accept-final / accept-threshold
## Physical defeat and reset: smoke_dressing.tscn
const FinaleScene := preload("res://scenes/events/day_03/night3_finale.tscn")


func _ready() -> void:
	get_tree().create_timer(45.0).timeout.connect(func():
		push_error("ENDING_MATRIX timeout")
		get_tree().quit(1)
	)
	_run.call_deferred()


func _run() -> void:
	var tree := get_tree()
	tree.current_scene = null
	var cases := [
		[Vector2i(0, 2), true, "angel"],     # below both tests
		[Vector2i(1, 2), true, "angel"],     # exact equality, below threshold
		[Vector2i(1, 1), true, "demon"],     # strictly more temptation
		[Vector2i(2, 7), true, "demon"],     # reaches three despite higher faith
		[Vector2i(4, 0), false, "angel"],    # refusal wins even above the threshold
	]
	for c in cases:
		GameState.reset_game()
		var pair: Vector2i = c[0]
		var accepted: bool = c[1]
		GameState.temptation = pair.x
		GameState.faith = pair.y
		var holder := FinaleScene.instantiate()
		var choice := holder.get_node("DemonFinalInteract")
		holder.remove_child(choice)
		holder.free()
		add_child(choice)
		choice._show_final_choice(null)
		assert(choice._choice_ui)
		choice._finish(accepted, null)
		choice._finish(not accepted, null)
		await tree.scene_changed
		var after := Vector2i(GameState.temptation, GameState.faith)
		assert(after == pair + (Vector2i(1, 0) if accepted else Vector2i(0, 1)), str(after))
		assert(GameState.last_ending == c[2], str(c))
		print("ENDING_MATRIX pre=", pair, " post=", after, " accept=", accepted, " ending=", GameState.last_ending)
		choice.queue_free()
		tree.unload_current_scene()
		await tree.process_frame
		await tree.process_frame
	print("ENDING_MATRIX_RESULT fails=0 cases=", cases.size())
	tree.quit()
