extends CanvasLayer
## Replay the authored Sleep 0 clearing without ever running its campaign
## controller or adding its player. All scenery lives in a separate World3D.
const DREAM := "res://scenes/dreams/dream_1.tscn"
const DREAM_CHOP := preload("res://assets/audio/story_a/tree_axe_1.wav")
const TREE_FALL := preload("res://assets/audio/story_a/tree_falling.wav")
const TREE_IMPACT := preload("res://assets/audio/story_a/tree_lands.wav")
const EYE := Vector3(-.58, 1.63, -10.43)

func play() -> void:
	layer = 19
	var scene := load(DREAM) as PackedScene
	if not scene:
		queue_free()
		return
	var authored := scene.instantiate()
	var box := SubViewportContainer.new()
	box.stretch = true
	box.stretch_shrink = 2
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	box.add_child(viewport)
	var clearing := authored as Node3D
	clearing.name = "SleepZeroClearing"
	clearing.set_script(null)
	const CLEARING_CONTENT := [&"WorldEnvironment", &"MoonLight", &"Floor", &"Forest", &"TreeInteract", &"SnowParticles", &"TreeGlow", &"Approach", &"CutsceneCam"]
	for piece in clearing.get_children():
		if piece.name not in CLEARING_CONTENT:
			piece.free()
	viewport.add_child(clearing)
	var tree = clearing.get_node("TreeInteract")
	var bough := tree.get_node("TreeVisual") as Node3D
	var pine := bough.get_node("Spruce") as MeshInstance3D
	if DisplayServer.get_name() != "headless":
		pine.set_instance_shader_parameter(&"fixed_frost", true)
	var moon := clearing.get_node("MoonLight") as DirectionalLight3D
	moon.light_energy = .105
	var wind_snow := clearing.get_node("SnowParticles") as GPUParticles3D
	wind_snow.emitting = true
	var first_person := Camera3D.new()
	first_person.fov = 75.0
	first_person.near = .030
	clearing.add_child(first_person)
	first_person.position = EYE
	first_person.look_at(bough.global_position + Vector3.UP * 1.72)
	first_person.make_current()
	# The same apron, impact camera, final (third) strike and hinge as
	# Sleep 0. One short mnemonic insert, with its own isolated viewport.
	tree.set_process(false)
	var under_bough := clearing.get_node("CutsceneCam") as Camera3D
	under_bough.current = false
	_qa_mark("axe-memory-start")
	await get_tree().create_timer(.12, false).timeout
	_qa_mark("axe-memory-chop")
	_voice(DREAM_CHOP, -7.0, 1.0)
	tree._emit_chips()
	tree._emit_branch_snow(bough, false)
	tree._fade_tree_glow()
	var flinch := create_tween()
	flinch.tween_property(bough, "rotation:z", .023, .066)
	flinch.tween_property(bough, "rotation:z", 0.0, .11)
	await flinch.finished

	var toward := EYE - bough.global_position
	var direction := atan2(toward.x, toward.z)
	var hinge := Vector3(cos(direction), 0.0, -sin(direction))
	var duration: float = tree.fall_duration
	tree._open_impact_camera(bough)
	_qa_mark("axe-memory-crack")
	_voice(TREE_FALL, -7.0, 1.0)
	var fall := create_tween().set_parallel(true)
	fall.tween_property(bough, "quaternion", Quaternion(hinge, deg_to_rad(tree.fall_angle_deg)), duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	fall.tween_callback(tree._emit_branch_snow.bind(bough, true)).set_delay(duration * .62)
	await fall.finished
	_qa_mark("axe-memory-impact")
	_voice(TREE_IMPACT, -9.0, 1.0)
	var eye := viewport.get_camera_3d()
	if eye:
		var hit := eye.global_transform
		hit.origin += Vector3.DOWN * .48 + hit.basis.x * .065 + hit.basis.z * .056
		hit.basis = hit.basis.rotated(hit.basis.z, -.11)
		var compress := create_tween()
		compress.tween_property(eye, "global_transform", hit, .145).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		await compress.finished
	# A blink gives the actual authored snow-level view, with the bough
	# still down and a narrow strip of sky. Keep that view separate from
	# the impact instead of dissolving immediately at the first hit.
	var black := ColorRect.new()
	black.color = Color(0, 0, 0, 0)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blink := create_tween()
	blink.tween_property(black, "color:a", 1.0, .075)
	await blink.finished
	under_bough.make_current()
	# Only the frame moves here; unlike the longer dream, the crown remains
	# over the player until the memory ends.
	_qa_mark("axe-memory-under-bough")
	var leave := create_tween()
	leave.tween_property(black, "color:a", 0.0, .095)
	leave.tween_interval(.35)
	leave.tween_property(box, "modulate:a", 0.0, .13)
	await leave.finished
	_qa_mark("axe-memory-end")
	queue_free()


func _voice(sample: AudioStream, gain: float, pitch: float) -> void:
	var cue := AudioStreamPlayer.new()
	cue.stream = sample
	cue.volume_db = gain
	cue.pitch_scale = pitch
	add_child(cue)
	cue.play()


func _qa_mark(label: String) -> void:
	if OS.get_environment("XMAS_QA_CAPTURE") == "1":
		print("QA_MARK ", Engine.get_process_frames(), " ", label)
