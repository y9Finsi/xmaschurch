extends Node
## Run in an isolated home: godot --path . res://tools/scene_handoff_smoke.tscn
const ENDING := "res://scenes/ui/ending_screen.tscn"
const MAIN := "res://main.tscn"
var _draws: Array[String] = []


func _ready() -> void:
	call_deferred("_run")


func _run() -> void:
	# Keep the harness, not the outgoing scene, alive across both changes.
	get_tree().current_scene = null
	SceneHandoff.destination_drawn.connect(func(path: String):
		assert(SceneHandoff.covering(path))
		var panel := SceneHandoff.get_node("PersistentSceneCover/OpaqueCover") as ColorRect
		assert(panel.color == Color.BLACK and panel.visible)
		_draws.append(path))
	var invoked := [false]
	var invalid := await SceneHandoff.go("res://tools/missing-test-destination.tscn",
		SceneHandoff.NORMAL, func(): invoked[0] = true)
	assert(invalid == ERR_CANT_OPEN and not SceneHandoff.busy and not invoked[0])
	GameState.trigger_ending("angel")
	assert(SceneHandoff.busy)
	assert(await SceneHandoff.go(MAIN) == ERR_BUSY)
	var finished: String = await SceneHandoff.destination_revealed
	assert(finished == ENDING and GameState.last_ending == "angel")
	assert(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and not SceneHandoff.busy)
	var ending := get_tree().current_scene
	ending.get_node("Center/VBox/RetryButton").pressed.emit()
	finished = await SceneHandoff.destination_revealed
	assert(finished == MAIN and GameState.last_ending.is_empty() and GameState.day == 0)
	assert(_draws == [ENDING, MAIN])
	assert(not SceneHandoff.get_node("PersistentSceneCover/OpaqueCover").visible)
	print("SCENE_HANDOFF smoke PASS: invalid/duplicate, ending and retry")
	get_tree().quit()
