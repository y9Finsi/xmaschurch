extends StaticBody3D

## Потухшая свеча на подсвечнике candle_pillar (Ночь 3).
## Зажигается на удержание E (0.8 сек) с живой анимацией мерцания огня.

signal lit(candle: Node)

var is_lit: bool = false
var _active: bool = false
var _flicker_t: float = 0.0

@onready var flame_light: OmniLight3D = $Light
@onready var flame_mesh: Node3D = $Flame


func _ready() -> void:
	_flicker_t = randf() * 20.0
	set_process(false)


func _process(delta: float) -> void:
	if not is_lit:
		return
	_flicker_t += delta
	var n := sin(_flicker_t * 9.5) * 0.14 + sin(_flicker_t * 17.3) * 0.08
	if flame_light:
		flame_light.light_energy = 1.85 + n * 2.2
	if flame_mesh:
		var s := 1.0 + n * 0.9
		flame_mesh.scale = Vector3(s, 1.0 + absf(n) * 1.4, s)
		flame_mesh.position.x = sin(_flicker_t * 11.0) * 0.008


func set_active(on: bool) -> void:
	_active = on
	is_lit = false
	set_process(false)
	visible = on
	# У модели подсвечника есть собственное физическое тело.
	for body in $Model.find_children("*", "StaticBody3D", true, false):
		body.collision_layer = 1 if on else 0
		body.collision_mask = 1 if on else 0
	collision_layer = 2 if on else 0
	collision_mask = 0
	if flame_light:
		flame_light.visible = false
	if flame_mesh:
		flame_mesh.visible = false


func get_prompt() -> String:
	return "[Удерживайте E] Зажечь свечу"


func get_hold_duration() -> float:
	return 0.8


func hold_interact() -> void:
	if not _active or is_lit:
		return
	is_lit = true
	set_process(true)
	collision_layer = 0
	collision_mask = 0
	if flame_light:
		flame_light.visible = true
	if flame_mesh:
		flame_mesh.visible = true
	lit.emit(self)
