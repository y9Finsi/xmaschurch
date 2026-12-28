class_name DreamDawnEffect
extends RefCounted
## Isolated lens and one quiet waking inhale. No new bell or replacement camera.
const WAKE_SECONDS := 3.38
const EYE := preload("res://scenes/dreams/dream_0/dawn_eye.gdshader")
const INHALE := preload("res://assets/audio/story_a/intro_breath.ogg")


static func close_material() -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = EYE
	return mat


static func reveal(layer: CanvasLayer, panel: ColorRect, tree: SceneTree) -> void:
	# Copy the scene including its existing PSX screen pass. The blur must not
	# read the earlier screen copy made by another canvas shader.
	var copy := BackBufferCopy.new()
	copy.name = "BedroomScreenCopy"
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	layer.add_child(copy)
	layer.move_child(copy, panel.get_index())
	var eye := close_material()
	eye.set_shader_parameter("waking", true)
	panel.material = eye
	var breath := AudioStreamPlayer.new()
	breath.name = "Dream1WakingBreath"
	breath.stream = INHALE
	breath.volume_db = -22.0
	breath.pitch_scale = .97
	layer.add_child(breath)
	breath.finished.connect(breath.queue_free, CONNECT_ONE_SHOT)
	var wake := tree.create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS).set_ignore_time_scale(true)
	wake.tween_interval(.085)
	wake.tween_callback(breath.play)
	wake.tween_method(func(value: float): eye.set_shader_parameter("progress", value), 0.0, 1.0, WAKE_SECONDS)
	await wake.finished
	panel.hide()
	panel.material = null
	copy.queue_free()
