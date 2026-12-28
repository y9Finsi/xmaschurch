extends Node3D
## Reuse the opening forest without starting its story or creating a second player.
const CLEARING := "res://scenes/dreams/dream_0/forest_clearing.tscn"
const Needles := preload("res://scenes/dreams/dream_0/clearing_needle_finish.gd")
const Field = preload("res://scenes/dreams/dream_0/forest_ground.gd")
const Air = preload("res://scripts/winter_air.gd")
var _air: AudioStreamPlayer


func fade_air_into_ending() -> void:
	if not is_instance_valid(_air) or not _air.playing:
		return
	var fade := create_tween().set_trans(Tween.TRANS_SINE)
	fade.tween_property(_air, "volume_db", -56.0, .65)
	fade.tween_callback(_air.stop)


func wake(cam:Camera3D, gift:Node3D, player:CharacterBody3D) -> void:
	var cover:ColorRect = player.get("fade_rect")
	var source := (load(CLEARING) as PackedScene).instantiate()
	Needles.apply(source.get_node("TreeInteract/TreeVisual/Spruce"),
		[source.get_node("Approach/ForestPassage"), source.get_node("Approach/PineRim"), source.get_node("Forest")])
	var tree := source.get_node("TreeInteract") as StaticBody3D
	var root := tree.position
	var feet := GameState.tree_impact
	if not feet.is_finite():
		feet = root+Vector3.BACK*1.85
	feet.y = Field.height_at(feet.x,feet.z)
	var yaw := atan2(feet.x-root.x,feet.z-root.z)
	var fir := tree.get_node("TreeVisual") as Node3D
	var angle := deg_to_rad(tree.fall_angle_deg)
	var shift := deg_to_rad(tree.side_shift_deg)
	cam.environment = source.get_node("WorldEnvironment").environment.duplicate()
	cam.far = 115.
	cam.near = .025
	for path in ["Floor","Forest","Approach","MoonLight","SnowParticles","TreeGlow","TreeInteract/TreeVisual"]:
		var part := source.get_node(path)
		part.owner = null
		for child in part.find_children("*","",true,false):
			if child.owner == source: child.owner = null
		part.get_parent().remove_child(part)
		add_child(part)
	source.free()
	$Approach/AxePose.hide()
	$Approach/AxeGlint.hide()
	$MoonLight.light_energy = .20
	$SnowParticles.position = feet + Vector3.UP*7.
	$SnowParticles.emitting = true
	$SnowParticles.amount_ratio = .78
	Air.bank($Forest,Vector3(-4,1.2,-18),Vector3(31,7,9),.39,true)
	Air.bank($Forest,Vector3(8,1.35,-15),Vector3(13,6,17),.28,true)
	Air.bank($Forest,Vector3(-3,.17,-14.65),Vector3(14,1.7,3.4),.24,true)
	fir.position = root
	fir.rotation = Vector3(angle,yaw+shift,0)
	var frame := Node3D.new()
	add_child(frame)
	frame.position = feet
	frame.rotation.y = yaw
	player.global_position = feet
	player.rotation.y = yaw
	player.reset_physics_interpolation()
	cam.reparent(frame,false)
	gift.reparent(frame,false)
	gift.position = Vector3(-.82,.01,-.52)
	gift.position.y = Field.height_at(gift.global_position.x,gift.global_position.z)-feet.y+.008
	var warm := OmniLight3D.new()
	frame.add_child(warm)
	warm.position = gift.position + Vector3(-.48,1.15,.34)
	warm.light_color = Color("#ffdbac")
	warm.light_energy = 1.1
	warm.omni_range = 2.65
	warm.shadow_enabled = true
	_air = AudioStreamPlayer.new()
	add_child(_air)
	_air.stream = preload("res://assets/audio/story_a/dream_1_under_tree.ogg")
	_air.volume_db = -20
	_air.play()
	var breath := AudioStreamPlayer.new()
	add_child(breath)
	breath.stream = preload("res://assets/audio/story_a/intro_breath.ogg")
	breath.volume_db = -13
	breath.play()
	cam.position = Vector3(0,.21,.3)
	cam.rotation = Vector3(.61,-.62,-.22)
	cam.fov = 68.
	cam.reset_physics_interpolation()
	var blink := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	blink.tween_property(cover,"color:a",.34,.44)
	blink.tween_property(cover,"color:a",.96,.18)
	blink.tween_property(cover,"color:a",0.,.91)
	blink.parallel().tween_property(cam,"rotation",Vector3(.08,-.69,-.12),1.21)
	blink.tween_interval(.5)
	blink.tween_property(cam,"rotation",Vector3(-.045,.75,.04),1.82)
	blink.parallel().tween_property(cam,"position",Vector3(-.11,.35,.36),1.82)
	blink.tween_interval(.32)
	blink.tween_property(cam,"position",gift.position+Vector3(.05,.98,.79),1.68)
	blink.parallel().tween_property(cam,"rotation",Vector3(-.8,.055,0),1.68)
	blink.parallel().tween_property(cam,"fov",53.,1.68)
	await blink.finished
