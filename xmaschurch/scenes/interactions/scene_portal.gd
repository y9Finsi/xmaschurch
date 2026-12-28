extends StaticBody3D

## Дверь-портал между фасадом бани (Cabin One во дворе) и её интерьером.

@export var prompt_text: String = "Войти в баню"
@export var destination: NodePath
@export var stream_sauna_before_entry := false

var _busy: bool = false


func get_prompt() -> String:
	var story := get_tree().get_first_node_in_group("day2_evening")
	if story and story.active(): return story.portal_prompt(global_position.y < -20.)
	return "[E] " + prompt_text


func interact(player: Node = null) -> void:
	var target := get_node_or_null(destination) as Marker3D
	var world := get_tree().current_scene
	var wait_for_bath: bool = stream_sauna_before_entry and is_instance_valid(world) \
			and world.has_method("ensure_sauna_ready") and (target == null or not world.sauna_is_ready())
	if (target == null and not wait_for_bath) or _busy or not player or ("is_fading" in player and player.is_fading):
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
		var arrival := target
		if wait_for_bath:
			if is_instance_valid(world) and await world.ensure_sauna_ready():
				arrival = get_node_or_null(destination) as Marker3D
		if not is_instance_valid(player) or not is_instance_valid(arrival):
			if is_instance_valid(player) and player.has_method("show_temp_hint"):
				player.show_temp_hint("Не удалось открыть баню. Попробуйте ещё раз.", 3.2, false, "")
			_busy = false
			return
		player.velocity = Vector3.ZERO
		var wash := get_node_or_null("../WashInteract")
		if wash:
			wash.cancel_wash()
		player.global_position = arrival.global_position
		player.rotation.y = arrival.global_rotation.y
		var head := player.get_node_or_null("Head") as Node3D
		if head:
			head.rotation.x = 0.0
		if player.has_method("reset_physics_interpolation"):
			player.reset_physics_interpolation()
		if is_instance_valid(story) and story.active(): story.portal_arrived(interior)
		_busy = false
	if player.has_method("sleep_fade"):
		if wait_for_bath:
			player.sleep_fade(do_tp, true)
		else:
			player.sleep_fade(do_tp)
	else:
		do_tp.call()
