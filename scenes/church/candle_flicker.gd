extends OmniLight3D

## Базовая яркость свечи (можно крутить в Инспекторе).
@export var base_energy: float = 1.2
## Насколько сильно огонь мерцает.
@export var flicker_amount: float = 0.25
## Скорость мерцания.
@export var flicker_speed: float = 8.0

var _time: float = 0.0
var _offset: float = 0.0


func _ready() -> void:
	# Случайный сдвиг, чтобы все свечи не мерцали синхронно.
	_offset = randf() * 100.0


func _process(delta: float) -> void:
	_time += delta * flicker_speed
	var wave := sin(_time + _offset) * 0.5 + sin((_time + _offset) * 2.3) * 0.5
	light_energy = base_energy + wave * flicker_amount
