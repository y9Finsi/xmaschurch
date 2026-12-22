extends CSGCylinder3D
## The shallow ground slab would otherwise cap the Day 1 well. Keep this cut
## inside its unchanged finale collider, never in a walking surface.

func _ready() -> void:
	GameState.state_changed.connect(_sync)
	_sync()


func _sync() -> void:
	visible = GameState.day == 1
