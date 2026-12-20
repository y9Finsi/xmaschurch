extends StaticBody3D

## Свеча за прихожанина у алтаря: E — зажечь.
## У некоторых прихожан (candle_fails) не зажигается с первого раза —
## решает ConfessionQueue.try_light_candle().

const FINISH := preload("res://scenes/church/church_finish_catalog.gd")

@export var queue_path: NodePath = ^".."
@export var slot_index: int = 0
@export var flame_path: NodePath = ^"Flame"
@export var light_path: NodePath = ^"Light"
@export var lit: bool = false

var _queue: Node = null
var _flame: Node3D = null
var _light: Light3D = null
var _flicker_t: float = 0.0
var _base_energy: float = 0.0


func _ready() -> void:
	$Stand.material_override = FINISH.candlestick_bronze()
	$Candle.material_override = FINISH.wax()
	$Wick.material_override = FINISH.wick()
	add_to_group("altar_candles")
	_queue = get_node_or_null(queue_path)
	if _queue == null:
		_queue = get_parent()
	_flame = get_node_or_null(flame_path) as Node3D
	_light = get_node_or_null(light_path) as Light3D
	if _light:
		_base_energy = _light.light_energy
	collision_layer = 2
	collision_mask = 0
	_apply_lit()


func get_prompt() -> String:
	if lit:
		return ""
	if _queue and _queue.has_method("can_light_candle_slot") and _queue.can_light_candle_slot(self):
		return "[E] Зажечь свечу"
	return ""


func interact() -> void:
	if lit:
		return
	if _queue and _queue.has_method("try_light_candle"):
		_queue.try_light_candle(self)


func set_lit(on: bool) -> void:
	lit = on
	_apply_lit()


func _apply_lit() -> void:
	if _flame:
		_flame.visible = lit
	if _light:
		_light.visible = lit
		_light.light_energy = _base_energy if lit else 0.0


## Неудачная попытка: свеча мигает и гаснет.
func fail_flicker() -> void:
	if _light == null or _flame == null:
		return
	_flame.visible = true
	_light.visible = true
	var tw := create_tween()
	tw.tween_property(_light, "light_energy", _base_energy * 0.7, 0.06)
	tw.tween_property(_light, "light_energy", 0.0, 0.18)
	tw.tween_callback(func():
		_flame.visible = lit
		_light.visible = lit
		_light.light_energy = _base_energy if lit else 0.0
	)


func _process(delta: float) -> void:
	if not lit or _light == null:
		return
	_flicker_t += delta
	_light.light_energy = _base_energy * (0.88 + sin(_flicker_t * 11.0) * 0.06 + sin(_flicker_t * 23.0) * 0.04)
