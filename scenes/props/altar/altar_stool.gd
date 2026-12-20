extends StaticBody3D

const item_id := "stool"
var moved := false
@onready var _queue := get_node("%Аналой")
@onready var _home_parent := get_parent()
@onready var _home := global_position
@onready var _place: Marker3D = $"%Точки движения/StoolPlace"


func get_prompt() -> String:
	return "[E] Взять стул" if not moved and _queue.can_use_altar_props() else ""


func interact(player: Node) -> void:
	if not get_prompt().is_empty():
		player.hold_item(self)


func on_picked_up(slot: Node3D) -> void:
	collision_layer = 0
	reparent(slot)
	transform = Transform3D(Basis.IDENTITY, Vector3(0.14, -0.82, -0.27))


func can_place(player: Node3D) -> bool:
	var distance := player.global_position.distance_to(_place.global_position)
	return _queue.can_use_altar_props() and distance >= 0.55 and distance <= 1.55 and player.global_position.y < 0.2


func placement_prompt(player: Node3D) -> String:
	var distance := player.global_position.distance_to(_place.global_position)
	if distance > 1.55 or player.global_position.y >= 0.2:
		return "Подойдите к посетителю"
	if distance < 0.55:
		return "Отступите на шаг"
	return "[E] Поставить стул"


func on_dropped(_where: Transform3D, _impulse: Vector3) -> void:
	moved = can_place(_queue.get_node("%Игрок"))
	reparent(_home_parent)
	global_transform = Transform3D(Basis.IDENTITY, _place.global_position if moved else _home)
	collision_layer = 2
	_play_scrape()
	if moved:
		_queue.notify_interaction("stool")


func _play_scrape() -> void:
	var path := "res://assets/audio/foley_b/stool_move.ogg"
	if not ResourceLoader.exists(path):
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = load(path)
	p.pitch_scale = 1.4
	p.volume_db = -18.0
	add_child(p)
	p.play()
	p.finished.connect(p.queue_free)
