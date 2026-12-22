extends Node3D

## Универсальная дверь для модулей GothicLikeStructures (одно- и двустворчатые).
## Автоматически вешает InteractProxy на коллайдеры створок Door_* и вращает полотна вокруг их петель.

@export var open_angle_deg: float = 90.0
@export var is_locked: bool = false
@export var locked_prompt: String = "Заперто"
@export var manual_open_away := false
@export var heavy_temple_timbre := false
@export_enum("Без отделки","Главный портал","Храмовое крыло","Боковой выход","Кухня","Спальня") var psx_door_finish := 0
const DOOR_STYLE := preload("res://scenes/props/main_door_hardware.gd")

signal open_changed(open: bool)
var is_open: bool = false:
	set(value):
		is_open = value
		open_changed.emit(value)
var story_open_requested: Callable
var story_interact_prompt := ""
var _leaves: Array[Dictionary] = []
var _audio: AudioStreamPlayer3D
var _tween: Tween
var _pass_actor: PhysicsBody3D
var _leaf_exceptions: Array[PhysicsBody3D] = []
var _settle_ticks := 0


func _ready() -> void:
	set_physics_process(false)
	var proxy_script: Script = preload("res://scenes/interactions/interact_proxy.gd")
	for child in get_children():
		if child is MeshInstance3D and not child.name.ends_with("_Frame"):
			_leaves.append({
				"node": child,
				"base_rot_y": child.rotation.y,
				"bodies": child.find_children("*", "StaticBody3D", true, false),
			})
			for body in _leaves.back()["bodies"]:
				body.set_script(proxy_script)
				body.target_path = body.get_path_to(self)

	if psx_door_finish > 0:
		DOOR_STYLE.dress_gls(self,_leaves,psx_door_finish-1)

	_audio = AudioStreamPlayer3D.new()
	_audio.max_distance = 17.0
	_audio.volume_db = -4.0
	add_child(_audio)


## Открыть дверь для катсцены: медленно, без собственного звука (звук играет катсцена).
func open_slowly(duration: float = 1.3) -> void:
	if is_open:
		return
	is_open = true
	if _tween and _tween.is_running():
		_tween.kill()
	_begin_leaf_pass_through()
	_tween = create_tween().set_parallel(true).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	var angle_rad := deg_to_rad(open_angle_deg)
	for i in range(_leaves.size()):
		var leaf: Dictionary = _leaves[i]
		var node: Node3D = leaf["node"]
		var base_y: float = leaf["base_rot_y"]
		var dir := -1.0 if (_leaves.size() == 2 and i == 0) else 1.0
		_tween.tween_property(node, "rotation:y", base_y + angle_rad * dir, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Rock already-open leaves around their actual hinges after a story passage.
## The existing interaction state, locked flag and collision layers stay owned
## by the door. A player input cancels this tween via the normal door code.
func rock_open_leaves() -> void:
	if not is_open or _leaves.is_empty():
		return
	if _tween and _tween.is_running():
		_tween.finished.connect(rock_open_leaves, CONNECT_ONE_SHOT)
		return
	_tween = create_tween().set_parallel(true).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for i in _leaves.size():
		var leaf := _leaves[i]
		var node := leaf["node"] as Node3D
		var rest := node.rotation.y
		var sign_y := signf(rest - float(leaf["base_rot_y"]))
		var sway := deg_to_rad(7.5 if i == 0 else 4.5) * sign_y
		var delay := float(i) * .09
		_tween.tween_property(node, "rotation:y", rest - sway, .26).set_delay(delay)
		_tween.tween_property(node, "rotation:y", rest + sway * .52, .34).from(rest - sway).set_delay(.26 + delay)
		_tween.tween_property(node, "rotation:y", rest - sway * .18, .30).from(rest + sway * .52).set_delay(.60 + delay)
		_tween.tween_property(node, "rotation:y", rest, .29).from(rest - sway * .18).set_delay(.90 + delay)


## Приоткрыть дверь на заданный угол (катсцены Дня 0). angle_deg <= 0 — закрыть.
func set_ajar(angle_deg: float, duration: float = 0.8, inward := false) -> void:
	if _tween and _tween.is_running():
		_tween.kill()
	is_open = angle_deg > 1.0
	var angle_rad := deg_to_rad(-angle_deg if inward else angle_deg)
	_begin_leaf_pass_through()
	_tween = create_tween().set_parallel(true).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	for i in range(_leaves.size()):
		var leaf: Dictionary = _leaves[i]
		var node: Node3D = leaf["node"]
		var base_y: float = leaf["base_rot_y"]
		var dir := -1.0 if (_leaves.size() == 2 and i == 0) else 1.0
		_tween.tween_property(node, "rotation:y", base_y + angle_rad * dir, maxf(duration, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Мгновенно выставить состояние двери (например, закрыть за спиной во время титра).
func set_open_immediate(open: bool) -> void:
	if _tween and _tween.is_running():
		_tween.kill()
	is_open = open
	var angle_rad := deg_to_rad(open_angle_deg)
	for i in range(_leaves.size()):
		var leaf: Dictionary = _leaves[i]
		var node: Node3D = leaf["node"]
		var base_y: float = leaf["base_rot_y"]
		var dir := -1.0 if (_leaves.size() == 2 and i == 0) else 1.0
		node.rotation.y = base_y + (angle_rad * dir if open else 0.0)


func get_prompt() -> String:
	if story_open_requested.is_valid():
		return story_interact_prompt if not story_interact_prompt.is_empty() else "[E] Толкнуть дверь"
	if is_locked:
		return locked_prompt
	if not is_open and get_meta(&"day3_offer_open",false):return "[E] Оставить двери храма открытыми"
	return "[E] Закрыть дверь" if is_open else "[E] Открыть дверь"


func _manual_swing_sign() -> float:
	if not manual_open_away:
		return 1.0
	var actor := get_tree().get_first_node_in_group("player") as Node3D
	if not actor or actor.global_position.distance_squared_to(global_position) > 10.24:
		return 1.0
	var aim := actor.get_node_or_null("Head/RayCast3D") as RayCast3D
	var contact := aim.get_collider() as Node if aim else null
	if not contact or not is_ancestor_of(contact):
		# Automated/story callers keep the authored opening direction.
		return 1.0
	return -1.0 if to_local(actor.global_position).z > 0.0 else 1.0


func interact() -> void:
	if story_open_requested.is_valid():
		story_open_requested.call()
		return
	if is_locked:
		return
	var opening := not is_open
	var swing := _manual_swing_sign() if opening else 1.0
	is_open = opening
	if _audio:
		if heavy_temple_timbre:
			_audio.stream = preload("res://assets/audio/foley_b/door_temple_open.ogg") if opening else preload("res://assets/audio/foley_b/door_temple_close.ogg")
		else:
			_audio.stream = preload("res://assets/audio/foley_b/door_inner_open.ogg") if opening else preload("res://assets/audio/foley_b/door_inner_close.ogg")
		_audio.pitch_scale = randf_range(0.95, 1.05)
		_audio.play()
	if _tween and _tween.is_running():
		_tween.kill()
	_begin_leaf_pass_through()
	_tween = create_tween().set_parallel(true).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)

	var angle_rad := deg_to_rad(open_angle_deg) * swing
	for i in range(_leaves.size()):
		var leaf: Dictionary = _leaves[i]
		var node: Node3D = leaf["node"]
		var base_y: float = leaf["base_rot_y"]
		# Для двустворчатых дверей (A и B) открываем в противоположные стороны
		var dir := -1.0 if (_leaves.size() == 2 and i == 0) else 1.0
		var target_y := base_y + (angle_rad * dir if is_open else 0.0)
		_tween.tween_property(node, "rotation:y", target_y, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


## Only the local player's collision pair with the swinging leaves is disabled.
## RayCast3D, frames and other bodies keep their original masks and interaction.
func _begin_leaf_pass_through() -> void:
	_settle_ticks = 2
	var actor := get_tree().get_first_node_in_group("player") as PhysicsBody3D
	if not is_instance_valid(actor):
		return
	if actor == _pass_actor:
		return
	_end_leaf_pass_through()
	_pass_actor = actor
	var existing := actor.get_collision_exceptions()
	for leaf in _leaves:
		for body: PhysicsBody3D in leaf["bodies"]:
			if body not in existing:
				actor.add_collision_exception_with(body)
				_leaf_exceptions.append(body)
	set_physics_process(not _leaf_exceptions.is_empty())


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_pass_actor):
		_end_leaf_pass_through()
		return
	if _tween and _tween.is_running():
		return
	if _settle_ticks > 0:
		_settle_ticks -= 1
		return
	# An overlapping player must be able to step out of a stationary leaf
	# before it becomes solid again. This also handles closing mid-swing.
	var world := get_world_3d()
	if world == null:
		_end_leaf_pass_through()
		return
	var layer_mask := 0
	for body in _leaf_exceptions:
		if is_instance_valid(body):
			layer_mask |= body.collision_layer
	if layer_mask != 0:
		for shape_node: CollisionShape3D in _pass_actor.find_children("*", "CollisionShape3D", true, false):
			if shape_node.disabled or shape_node.shape == null or shape_node.get_parent() != _pass_actor:
				continue
			# These imported leaves use one-sided concave collision. The physics
			# overlap query can miss a capsule already inside that thin shell.
			# Conservatively hold the exception until it also clears the leaf's
			# oriented visual bounds. No other body or query is affected.
			var capsule := shape_node.shape as CapsuleShape3D
			if capsule:
				var size := Vector3(capsule.radius * 2.0, capsule.height, capsule.radius * 2.0)
				var capsule_bounds := AABB(-size * 0.5, size)
				for leaf in _leaves:
					var mesh := leaf["node"] as MeshInstance3D
					if not is_instance_valid(mesh):
						continue
					var local_capsule: AABB = (mesh.global_transform.affine_inverse() * shape_node.global_transform) * capsule_bounds
					if mesh.get_aabb().grow(0.016).intersects(local_capsule):
						return
			var query := PhysicsShapeQueryParameters3D.new()
			query.shape = shape_node.shape
			query.transform = shape_node.global_transform
			query.collision_mask = layer_mask
			query.margin = 0.015
			query.exclude = [_pass_actor.get_rid()]
			for hit: Dictionary in world.direct_space_state.intersect_shape(query, 64):
				var body := hit.collider as PhysicsBody3D
				if body != null and body in _leaf_exceptions:
					return
	_end_leaf_pass_through()


func _exit_tree() -> void:
	_end_leaf_pass_through()


func _end_leaf_pass_through() -> void:
	if is_instance_valid(_pass_actor):
		for body in _leaf_exceptions:
			if is_instance_valid(body):
				_pass_actor.remove_collision_exception_with(body)
	_leaf_exceptions.clear()
	_pass_actor = null
	set_physics_process(false)
