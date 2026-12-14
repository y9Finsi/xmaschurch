extends GPUParticles3D

## Скрипт привязывает интенсивность снегопада к фазе дня из GameState.
## Используем amount_ratio вместо amount, чтобы не пересоздавать буфер на GPU.

func _ready() -> void:
	GameState.state_changed.connect(_apply_phase)
	_apply_phase()


func _apply_phase() -> void:
	match GameState.phase:
		GameState.Phase.DAY:
			amount_ratio = 0.45
			speed_scale = 0.85
		GameState.Phase.EVENING:
			amount_ratio = 0.75
			speed_scale = 1.0
		GameState.Phase.NIGHT:
			amount_ratio = 1.0
			speed_scale = 1.25
