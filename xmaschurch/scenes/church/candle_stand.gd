extends CSGBox3D

@onready var light: OmniLight3D = $"../CandleLight"

func interact() -> void:
	light.visible = not light.visible
