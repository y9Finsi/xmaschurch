extends Node3D

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or DisplayServer.get_name()=="headless":
		get_tree().quit(2)
		return
	var log := FileAccess.open(args[0], FileAccess.WRITE)
	var camera := Camera3D.new()
	add_child(camera)
	camera.position = Vector3(0,1.0,3.1)
	camera.look_at(Vector3(0,1.0,0))
	camera.make_current()
	var actor = (load("res://scenes/characters/demon_girl_3d.tscn") as PackedScene).instantiate()
	actor.playing = false
	actor.camera_parallax = false
	add_child(actor)
	actor.get_rig().set_process(false)
	for i in 4:
		actor.emotion = i
		for f in 18:
			await get_tree().process_frame
		var image: Image = actor._viewport.get_texture().get_image()
		if not image or image.is_empty() or image.get_used_rect().size.x == 0:
			push_error("Blank pose %d" % i)
			get_tree().quit(3)
			return
		var h := HashingContext.new()
		h.start(HashingContext.HASH_SHA256)
		h.update(image.get_data())
		var digest := h.finish().hex_encode()
		var msg := "RIG_PIXEL %d %s %s normal=%s" % [i,str(image.get_size()),digest,bool(actor._material.normal_enabled)]
		log.store_line(msg)
		print(msg)
	log.close()
	get_tree().quit(0)
