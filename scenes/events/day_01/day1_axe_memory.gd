extends CanvasLayer
## A momentary reenactment built from the established pine scene, not an
## imported video or image. Render it on a small, isolated 3D viewport.
const TREE := preload("res://scenes/props/spruce_a.tscn")
const SNOW := preload("res://assets/materials/grounds/snow.tres")

func play() -> void:
	layer = 19
	var backdrop := ColorRect.new()
	backdrop.color = Color(.018, .024, .034)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if DisplayServer.get_name() == "headless":
		await get_tree().create_timer(.46, false).timeout
		queue_free()
		return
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
	var root := Node3D.new()
	viewport.add_child(root)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(.064,.083,.105)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(.36,.48,.65)
	env.environment.ambient_light_energy = .62
	root.add_child(env)
	var key := DirectionalLight3D.new()
	key.light_color = Color(.74,.82,1.0)
	key.light_energy = .7
	key.rotation_degrees = Vector3(-28, 32, 0)
	root.add_child(key)
	var prism := BoxMesh.new()
	prism.size = Vector3(24.0,.09,24.0)
	var ground := MeshInstance3D.new()
	ground.mesh = prism
	ground.material_override = SNOW
	root.add_child(ground)
	var tree := TREE.instantiate() as Node3D
	root.add_child(tree)
	tree.rotation_degrees = Vector3(13.0, 0.0, 8.0)
	for point in [Vector3(-4,0,-6),Vector3(5.2,0,-9)]:
		var distant := TREE.instantiate() as Node3D
		root.add_child(distant)
		distant.position = point
		distant.scale = Vector3.ONE * .72
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.position = Vector3(-1.4,.8,5.2)
	eye.look_at(Vector3(.14,4.3,0))
	eye.fov = 63.0
	eye.make_current()
	var cut := create_tween().set_parallel(true)
	cut.tween_property(tree, "rotation_degrees", Vector3(23.0, 0.0, -47.0), .49).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	cut.tween_property(eye, "rotation:z", .12, .49)
	cut.tween_property(box, "modulate:a", 0.0, .16).set_delay(.33)
	await cut.finished
	queue_free()
