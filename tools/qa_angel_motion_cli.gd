extends SceneTree
## Headless production-atelier entrypoint, no user window/keyboard changes.
const ATELIER := preload("res://tools/character_atelier.tscn")
const VERIFY := preload("res://tools/qa_angel_motion.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var atelier := ATELIER.instantiate()
	root.add_child(atelier)
	var ok := await VERIFY.new().verify(atelier,OS.get_environment("GODOT_QA_OUTPUT"))
	atelier.queue_free()
	await process_frame
	quit(0 if ok else 1)
