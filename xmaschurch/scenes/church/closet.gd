extends Node3D

## Шкаф-укрытие в стиле Chilla's Art: по [E] камера перелетает внутрь,
## игрок смотрит наружу через щёлку (можно слегка крутить головой), ходьба блокируется.
@onready var pcam: Node3D = $PhantomCamera3D

var _inside: bool = false
var _cooldown: float = 0.0
var _base_rot: Vector3 = Vector3.ZERO
var _look_yaw: float = 0.0
var _look_pitch: float = 0.0


func _ready() -> void:
	if pcam:
		_base_rot = pcam.rotation


func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta


func _input(event: InputEvent) -> void:
	if not _inside:
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		_look_yaw = clamp(_look_yaw - event.relative.x * 0.002, deg_to_rad(-18.0), deg_to_rad(18.0))
		_look_pitch = clamp(_look_pitch - event.relative.y * 0.002, deg_to_rad(-12.0), deg_to_rad(12.0))
		if pcam:
			pcam.rotation = _base_rot + Vector3(_look_pitch, _look_yaw, 0.0)


func _unhandled_input(event: InputEvent) -> void:
	if _inside and _cooldown <= 0.0 and event.is_action_pressed("interact"):
		get_viewport().set_input_as_handled()
		_set_inside(false)


func get_prompt() -> String:
	return "[E] Выйти из шкафа" if _inside else "[E] Спрятаться в шкафу"


func interact() -> void:
	if not _inside and _cooldown <= 0.0:
		_set_inside(true)


func _set_inside(state: bool) -> void:
	_inside = state
	_cooldown = 0.25
	if _inside:
		_look_yaw = 0.0
		_look_pitch = 0.0
		if pcam:
			pcam.rotation = _base_rot
	if pcam:
		pcam.priority = 20 if _inside else 0
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		player = get_node_or_null("/root/ChurchGraybox/Player")
	if player and "can_move" in player:
		player.can_move = not _inside
