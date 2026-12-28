extends Node3D

const Cues := preload("res://scripts/game_cues.gd")
## Historical optional beat, retained for an explicitly seeded legacy fixture.
## The current Day 3 has no breakfast task; it must leave the fixture untouched.

const SIGHT_DWELL := 0.20
const TARGET_DEPTH := 0.72
const MAX_DISTANCE := 5.35
const DROP_IMPACT := preload("res://assets/audio/foley_b/pendant_impact.ogg")
const SOUTH_PANE := Vector3(12.49, 2.19, 2.943)
const EAST_PANE := Vector3(14.943, 2.19, -0.47)

var _rest_rotation := Vector3.ZERO
var _watch_time := 0.0
var _played := false
var _landed := false
var _motion: Tween
var _player: CharacterBody3D
var _figure: Marker3D
var _pane: MeshInstance3D
var _impact: AudioStreamPlayer3D
@onready var _fixture: Node3D = $"Модель светильника"
@onready var _bulb: OmniLight3D = $Свет


func _ready() -> void:
	_rest_rotation = rotation
	GameState.state_changed.connect(_update_gate)
	_update_gate()


func _prepare_legacy_beat() -> void:
	# Marker gives line-of-sight/debug tools a world point; drawing is in the glass shader.
	_figure = Marker3D.new()
	_figure.name = "DemonessAtPane"
	_figure.top_level = true
	_figure.hide()
	add_child(_figure)

	_impact = AudioStreamPlayer3D.new()
	_impact.name = "PendantHitsFloor"
	_impact.stream = DROP_IMPACT
	_impact.volume_db = -12.0
	_impact.unit_size = 2.0
	_impact.max_distance = 9.0
	add_child(_impact)


func _eligible() -> bool:
	return GameState.day == 3 and GameState.phase == GameState.Phase.DAY and bool(GameState.current_tasks.get("cook", false))


func _update_gate() -> void:
	var armed := _eligible()
	if armed and not is_instance_valid(_figure):
		_prepare_legacy_beat()
	set_physics_process(armed and not _played)
	if not armed:
		_watch_time = 0.0
		if _motion and _motion.is_valid():
			_motion.kill()
			if not _landed:
				_finish_fall(false)
		_set_figure(false)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not is_instance_valid(_player) or not _player.can_move or _player.is_fading \
			or _player._interaction_hidden or _player._overlay_masks_hud:
		_watch_time = 0.0
		return
	var local_feet := to_local(_player.global_position)
	if local_feet.x < -2.4 or local_feet.x > 3.05 or local_feet.z < -4.75 \
			or local_feet.z > 1.14 or local_feet.y < -4.4 or local_feet.y > -2.45:
		_watch_time = 0.0
		return
	var camera := get_viewport().get_camera_3d()
	var detail := to_global(Vector3.DOWN * TARGET_DEPTH)
	if not camera or not _player.is_ancestor_of(camera) \
			or camera.global_position.distance_squared_to(detail) > MAX_DISTANCE * MAX_DISTANCE \
			or not camera.is_position_in_frustum(detail) or not _clear_view(camera, detail):
		_watch_time = 0.0
		return
	# Reserve the beat for an angle where the fixture AND one real pane are in shot.
	var pane := _pick_pane(camera)
	if pane == Vector3.ZERO:
		_watch_time = 0.0
		return
	_watch_time += delta
	if _watch_time >= SIGHT_DWELL:
		_play(pane)


func _clear_view(camera: Camera3D, target: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, target, 1, [_player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _pick_pane(camera: Camera3D) -> Vector3:
	var best := Vector3.ZERO
	var best_dot := -1.0
	for point: Vector3 in [SOUTH_PANE, EAST_PANE]:
		if not camera.is_position_in_frustum(point) or not _clear_view(camera, point):
			continue
		var facing := (-camera.global_basis.z).dot(camera.global_position.direction_to(point))
		if facing > best_dot:
			best_dot = facing
			best = point
	return best


func _play(pane: Vector3) -> void:
	_played = true
	_watch_time = 0.0
	set_physics_process(false)
	_figure.global_position = pane
	var glazing := get_node_or_null("../../../Храм/Здание/Structure/Glazing")
	_pane = glazing.get_node_or_null("Pane0" if pane == EAST_PANE else "Pane2") as MeshInstance3D if glazing else null
	if _pane:
		var center := _pane.to_local(pane)
		_pane.set_instance_shader_parameter("window_actor_center", Vector2(center.x, center.y))
	_motion = create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_motion.tween_property(self, "rotation", _rest_rotation + Vector3(0.09, 0.0, -0.23), 0.18).set_trans(Tween.TRANS_SINE)
	_motion.tween_property(self, "rotation", _rest_rotation + Vector3(-0.04, 0.0, 0.11), 0.22).set_trans(Tween.TRANS_SINE)
	_motion.tween_callback(_detach_fixture)
	_motion.tween_method(_fall, 0.0, 1.0, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_motion.tween_callback(_finish_fall.bind(true))
	_motion.tween_interval(0.39)
	_motion.tween_callback(_set_figure.bind(false))
	_motion.tween_interval(0.075)
	_motion.tween_callback(_set_figure.bind(true))
	_motion.tween_interval(0.46)
	_motion.tween_callback(_set_figure.bind(false))


var _released := false
var _fall_start := Transform3D.IDENTITY
var _fall_end := Transform3D.IDENTITY


func _detach_fixture() -> void:
	if _released:
		return
	_released = true
	_fall_start = _fixture.global_transform
	_fixture.top_level = true
	_fixture.global_transform = _fall_start
	# Clear floor in the gap between the worktop and dining table, not through either.
	var posture := Basis.from_euler(Vector3(0.18, -0.29, PI * 0.5))
	var rest := Vector3(13.25, 0.025 - _fixture_bottom(posture), 1.00)
	_fall_end = Transform3D(posture, rest)
	_bulb.light_energy = 0.0


func _fixture_bottom(posture: Basis) -> float:
	var low := INF
	for mesh: MeshInstance3D in _fixture.find_children("*", "MeshInstance3D", true, false):
		var box := mesh.get_aabb()
		var relative := _fixture.global_transform.affine_inverse() * mesh.global_transform
		for corner in 8:
			low = minf(low, (posture * (relative * box.get_endpoint(corner))).y)
	return low if is_finite(low) else -0.24


func _fall(alpha: float) -> void:
	_fixture.global_transform = _fall_start.interpolate_with(_fall_end, alpha)


func _finish_fall(cue: bool) -> void:
	_detach_fixture()
	_fixture.global_transform = _fall_end
	_landed = true
	_impact.global_position = _fall_end.origin
	if cue:
		Cues.scare(self,1.09)
		_impact.play()
		_set_figure(true)


func _set_figure(show_actor: bool) -> void:
	if is_instance_valid(_figure):
		_figure.visible = show_actor and is_instance_valid(_pane)
	if is_instance_valid(_pane):
		_pane.set_instance_shader_parameter("window_actor", 1.0 if show_actor else 0.0)
