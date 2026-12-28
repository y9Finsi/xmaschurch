extends StaticBody3D

## Тостер с мини-игрой: положить хлеб (E) -> вовремя остановить (E) -> забрать тост (E).

const Breakfast := preload("res://scenes/living_wing/breakfast_rules.gd")

enum State { IDLE, TOASTING, READY, BURNT }

@export var toast_scene: PackedScene
@export var toasted_scene: PackedScene
@export var sweet_spot_min: float = 0.55
@export var sweet_spot_max: float = 0.80
@export var toast_speed: float = 0.42

@onready var slot_point: Marker3D = $ToastSlot
@onready var _bread_point := get_node_or_null("../BreadPoint") as Marker3D

var state: State = State.IDLE
var progress: float = 0.0
var _toast_mesh: Node3D = null
var _player: Node = null
# Only one playable slice belongs to this routine, even after a manual recovery.
var _portion: Node3D


func _ready() -> void:
	set_process(false)
	GameState.state_changed.connect(_on_state_changed)
	if _bread_point:
		for child in _bread_point.get_children():
			if child is Node3D and child.get("item_id") == "toast":
				_portion = child as Node3D
				break


func _on_state_changed() -> void:
	if Breakfast.is_open() or state == State.IDLE:
		return
	state = State.IDLE
	progress = 0.0
	set_process(false)
	_clear_slot_mesh()
	if is_instance_valid(_player) and _player.has_method("update_toast_bar"):
		_player.update_toast_bar(0.0, sweet_spot_min, sweet_spot_max, false)


func _process(delta: float) -> void:
	if not Breakfast.is_open():
		_on_state_changed()
		return
	progress += toast_speed * delta
	if is_instance_valid(_player) and _player.has_method("update_toast_bar"):
		_player.update_toast_bar(progress, _window().x, _window().y, true)
	if progress >= 1.0:
		_burn_toast()


func get_prompt() -> String:
	if not Breakfast.is_open():
		return ""
	match state:
		State.IDLE:
			return "[E] Достать запасной ломтик" if _empty_slot_can_be_restocked() else "[E] Положить хлеб в тостер"
		State.TOASTING:
			return "[E] Остановить тостер!"
		State.READY:
			return "[E] Забрать готовый тост"
		State.BURNT:
			return "[E] Выкинуть сгоревший тост"
	return ""


func interact(player: Node = null) -> void:
	if not Breakfast.is_open():
		return
	if player:
		_player = player
	match state:
		State.IDLE:
			var held: Node = player.get("held_item") if player else null
			if held and held.get("item_id") == "toast":
				player.consume_held_item()
				_portion = null
				_start_toasting()
			elif player and _empty_slot_can_be_restocked():
				_restock()
				if player.has_method("show_temp_hint"):
					player.show_temp_hint("Запасной ломтик на столе")
			elif player and player.has_method("show_temp_hint"):
				player.show_temp_hint("Сначала возьми хлеб со стола")
		State.TOASTING:
			if progress >= _window().x and progress <= _window().y:
				_finish_toast()
			else:
				_burn_toast()
		State.READY:
			if player and player.has_method("hold_item") and toasted_scene and _bread_point:
				var item := toasted_scene.instantiate() as Node3D
				if not item:
					return
				# PickupItem remembers its parent in _ready(). Start it at the
				# counter so a dropped toast is never reattached to HandSlot.
				_bread_point.add_child(item)
				if not player.hold_item(item):
					_bread_point.remove_child(item)
					item.queue_free()
					return
				_clear_slot_mesh()
				_portion = item
				state = State.IDLE
		State.BURNT:
			_clear_slot_mesh()
			state = State.IDLE
			_restock()
			if player and player.has_method("show_temp_hint"):
				player.show_temp_hint("Выбросил сгоревший тост. Хлеб — на столе")


func _empty_slot_can_be_restocked() -> bool:
	if not _bread_point or not toast_scene or not Breakfast.is_open():
		return false
	if not is_instance_valid(_portion) or _portion.is_queued_for_deletion():
		return true
	if _portion.get("is_held"):
		return false
	# A raw slice still parked on its marker is already available. Once
	# dropped elsewhere it may be behind furniture or below the floor.
	return _portion.get("item_id") != "toast" or _portion.global_position.distance_to(_bread_point.global_position) > 0.34


func _restock() -> void:
	if not _bread_point or not toast_scene:
		return
	if is_instance_valid(_portion) and not _portion.is_queued_for_deletion():
		if _portion.get("is_held"):
			return
		_portion.queue_free()
	var slice := toast_scene.instantiate() as Node3D
	if not slice:
		return
	_bread_point.add_child(slice)
	_portion = slice

func _window() -> Vector2:
	return Vector2(sweet_spot_min, sweet_spot_max)


func _start_toasting() -> void:
	state = State.TOASTING
	set_process(true)
	progress = 0.0
	_spawn_slot_mesh(toast_scene, Color.WHITE)
	if is_instance_valid(_player) and _player.has_method("update_toast_bar"):
		_player.update_toast_bar(0.0, _window().x, _window().y, true)


func _finish_toast() -> void:
	state = State.READY
	set_process(false)
	if is_instance_valid(_player) and _player.has_method("update_toast_bar"):
		_player.update_toast_bar(0.0, sweet_spot_min, sweet_spot_max, false)
	_spawn_slot_mesh(toasted_scene, Color.WHITE)
	if is_instance_valid(_player) and _player.has_method("show_temp_hint"):
		_player.show_temp_hint("Забери тост и подойди к банке, чтобы поесть")


func _burn_toast() -> void:
	state = State.BURNT
	set_process(false)
	if is_instance_valid(_player) and _player.has_method("update_toast_bar"):
		_player.update_toast_bar(0.0, sweet_spot_min, sweet_spot_max, false)
	_spawn_slot_mesh(toasted_scene, Color(0.18, 0.14, 0.12))
	if is_instance_valid(_player) and _player.has_method("show_temp_hint"):
		_player.show_temp_hint("Сгорел! Выкинь и попробуй снова")


func _spawn_slot_mesh(scene: PackedScene, tint: Color) -> void:
	_clear_slot_mesh()
	if not scene or not slot_point:
		return
	var node := scene.instantiate()
	if node is RigidBody3D:
		node.freeze = true
		node.collision_layer = 0
		node.collision_mask = 0
	slot_point.add_child(node)
	node.transform = Transform3D.IDENTITY
	if tint != Color.WHITE:
		for child in node.find_children("*", "MeshInstance3D", true, false):
			var mat := StandardMaterial3D.new()
			mat.albedo_color = tint
			child.material_override = mat
	_toast_mesh = node


func _clear_slot_mesh() -> void:
	if is_instance_valid(_toast_mesh):
		_toast_mesh.queue_free()
	_toast_mesh = null
