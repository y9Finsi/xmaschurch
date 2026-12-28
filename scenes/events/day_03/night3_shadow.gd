extends StaticBody3D

## Тень в Ночь 3: движется жуткими рывками (стоп-моушен в духе японских хорроров),
## при ударе отскакивает назад, изгоняется быстрой молитвой (удержание E 1.25 сек).

signal banished(shadow: Node)
signal reached_player(shadow: Node)

@export var move_speed: float = 0.78
@export var hit_distance: float = 1.45

var active: bool = false
var _player: Node = null
var _hit_cooldown: float = 0.0
var _sway_t: float = 0.0
var _base_scale: Vector3 = Vector3.ONE
var _engaged := false
var _bounds: Rect2
var _well: Node3D

@onready var sprite: Sprite3D = $Sprite3D


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	if sprite:
		_base_scale = sprite.scale
		var profile := preload("res://scenes/characters/profiles/apparition.tres")
		# CharacterSprite already owns the live material; LiveCutout deliberately
		# refuses to attach to one. Use the shadow's profile on that actor.
		if sprite is CharacterSprite:
			sprite.actor_id = "night3_apparition"
			sprite.motion_profile = profile.duplicate(false)
		else:
			preload("res://addons/sprite_rig/live/cutout.gd").attach(sprite, .85, profile)


func spawn(player: Node, speed: float, bounds: Rect2) -> void:
	_player = player
	move_speed = speed
	_bounds = bounds
	_well = get_tree().get_first_node_in_group("finale_well") as Node3D
	active = true
	visible = true
	_sway_t = randf() * 10.0
	if sprite:
		sprite.scale = _base_scale
		sprite.modulate = Color(0.08, 0.05, 0.11, 0.0)
		var tw := create_tween()
		tw.tween_property(sprite, "modulate:a", 0.88, 0.65)


func set_engaged(engaged: bool) -> void:
	_engaged = engaged
	collision_layer = 2 if engaged and active else 0


func _physics_process(delta: float) -> void:
	if not active or not _engaged or not _player:
		return
	_sway_t += delta
	if _hit_cooldown > 0.0:
		_hit_cooldown -= delta

	var to_p: Vector3 = _player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()

	# Жуткое стоп-моушен движение: короткие шаги-рывки вместо ровного скольжения
	var pulse := 1.0 if sin(_sway_t * 3.4) > -0.25 else 0.15
	if dist > 0.05:
		_move_inside(_steer(to_p) * move_speed * pulse * delta)

	if sprite:
		sprite.position.x = sin(_sway_t * 2.6) * 0.12
		sprite.position.y = 1.35 + sin(_sway_t * 4.2) * 0.07
		var alpha := 0.72 + sin(_sway_t * 5.0) * 0.18
		sprite.modulate = Color(0.1 + (0.12 if dist < 4.0 else 0.0), 0.05, 0.1, alpha)

	if dist <= hit_distance and _hit_cooldown <= 0.0 and not _well_blocks(global_position, _player.global_position, 0.0):
		_hit_cooldown = 2.4
		# Откидываем тень чуть назад, чтобы не зажимала игрока в углу
		if dist > 0.01:
			_move_inside(-to_p.normalized() * 2.6)
		reached_player.emit(self)


func _steer(toward: Vector3) -> Vector3:
	if not _well_blocks(global_position, global_position + toward, 0.27):
		return toward.normalized()
	var away := global_position - _well.global_position
	away.y = 0.0
	away = away.normalized()
	var tangent := Vector3(-away.z, 0.0, away.x)
	if tangent.dot(toward) < -0.00001:
		tangent = -tangent
	return (tangent + away * 0.18).normalized()


func _well_blocks(a: Vector3, b: Vector3, buffer: float) -> bool:
	if not is_instance_valid(_well):
		return false
	var center := Vector2(_well.global_position.x, _well.global_position.z)
	var near := Geometry2D.get_closest_point_to_segment(center, Vector2(a.x, a.z), Vector2(b.x, b.z))
	return near.distance_to(center) < float(_well.get_meta("radius")) + buffer


func _move_inside(offset: Vector3) -> void:
	var next := global_position + offset
	if _well_blocks(global_position, next, 0.06):
		return
	global_position = Vector3(clampf(next.x, _bounds.position.x, _bounds.end.x), next.y,
		clampf(next.z, _bounds.position.y, _bounds.end.y))


func get_prompt() -> String:
	return "[Удерживайте E] Читать молитву"


func get_hold_duration() -> float:
	return 1.25


func hold_interact() -> void:
	if not active or not _engaged:
		return
	active = false
	collision_layer = 0
	collision_mask = 0
	if sprite:
		sprite.modulate = Color(1.0, 0.92, 0.68, 1.0)
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(sprite, "modulate:a", 0.0, 0.42)
		tw.tween_property(sprite, "scale", Vector3(_base_scale.x * 0.35, _base_scale.y * 1.9, _base_scale.z), 0.42)
		await tw.finished
	visible = false
	banished.emit(self)
