extends "res://tools/material_basis_audit.gd"
## Optional passive observer for real-route QA tooling. Only attach in a QA
## harness (never in production) and set output_folder to an existing folder.
## Geometry is visible in the tree, not guaranteed to be on-camera.

var output_folder: String = ""
var sample_campaign := false
var _previous: String = ""


func _ready() -> void:
	sampler_re.compile("uniform\\s+sampler2D\\s+(\\w+)\\s*([^;]*);")


func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	if output_folder.is_empty() or not is_instance_valid(scene):
		return
	var basename := scene.scene_file_path.get_file().get_basename()
	var signature: String
	if basename == "dream_1" and "stage" in scene and not sample_campaign:
		signature = "dream1_real_%s" % String(scene.Stage.keys()[scene.stage]).to_lower()
	elif sample_campaign and basename in ["main", "dream_1", "dream_2", "dream_3", "ending_screen"]:
		var state := str(GameState.day0_stage) if GameState.day == 0 else ""
		var done := ""
		if basename == "main":
			for task in GameState.current_tasks:
				if GameState.current_tasks[task]:
					done += "_" + String(task)
		if basename == "ending_screen":
			state = GameState.last_ending
		signature = "campaign_%s_%d_%d_%s%s" % [basename, GameState.day, GameState.phase, state, done]
	else:
		return
	if signature == _previous:
		return
	_previous = signature
	mat_stats.clear()
	mesh_stats.clear()
	texture_stats.clear()
	out = FileAccess.open(output_folder.path_join(signature + ".jsonl"), FileAccess.WRITE)
	if not out:
		return
	_walk(scene)
	_write({"t":"environment", "snapshot":signature, "source":"production_route",
		"day":GameState.day, "phase":GameState.phase})
	out.close()
