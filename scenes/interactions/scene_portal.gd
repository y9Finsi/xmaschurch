extends StaticBody3D

## Дверь-портал между фасадом бани (Cabin One во дворе) и её интерьером.

@export var prompt_text: String = "Войти в баню"
@export var destination: NodePath

var _busy: bool = false


func get_prompt() -> String:
	var story := get_tree().get_first_node_in_group("day2_evening")
	if story and story.active(): return story.portal_prompt(global_position.y < -20.)
	return "[E] " + prompt_text


func interact(player: Node = null) -> void:
	var target := get_node_or_null(destination) as Marker3D
	if not target or _busy or not player or ("is_fading" in player and player.is_fading):
		return
	var interior := global_position.y < -20.
	var story := get_tree().get_first_node_in_group("day2_evening")
	if story and story.active() and not story.portal_allows(interior): return
	_busy = true
	var sound := AudioStreamPlayer3D.new()
	sound.stream = preload("res://assets/audio/foley_b/door_bath_out.ogg") if global_position.y < -20.0 else preload("res://assets/audio/foley_b/door_bath_in.ogg")
	sound.volume_db = -9.0
	sound.max_distance = 8.0
	add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()
	var do_tp := func():
		player.velocity = Vector3.ZERO
		if not is_instance_valid(target):
			_busy = false
			return
		var wash := get_node_or_null("../WashInteract")
		if wash:
			wash.cancel_wash()
		player.global_position = target.global_position
		player.rotation.y = target.global_rotation.y
		var head := player.get_node_or_null("Head") as Node3D
		if head:
			head.rotation.x = 0.0
		if player.has_method("reset_physics_interpolation"):
			player.reset_physics_interpolation()
		if is_instance_valid(story) and story.active(): story.portal_arrived(interior)
		_busy = false
	if player.has_method("sleep_fade"):
		player.sleep_fade(do_tp)
	else:
		do_tp.call()
