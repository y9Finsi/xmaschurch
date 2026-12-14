extends CSGBox3D

func interact() -> void:
	var player := get_tree().current_scene.find_child("Player", true, false)
	if player and player.has_method("sleep_fade"):
		player.sleep_fade(func():
			GameState.advance_phase()
			player._update_hud()
		)
	else:
		GameState.advance_phase()
