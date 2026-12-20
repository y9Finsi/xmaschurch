extends Node3D

const Cues := preload("res://scripts/game_cues.gd")

const DOOR_CREAK := preload("res://assets/audio/foley_b/door_window_creak.ogg")
const WOOD_CREAK := preload("res://assets/audio/foley_b/snow_weight.ogg")
const MITTEN := preload("res://scenes/props/mitten.tscn")
const CROSS_CUE := preload("res://assets/audio/foley_b/cross_metal.ogg")
const FAR_WOLF := preload("res://assets/audio/foley_b/forest_wolf.ogg")

class MittenInspect extends StaticBody3D:
	var inspect: Callable

	func get_prompt() -> String:
		return "[E] Осмотреть варежку"

	func interact(actor: Node) -> void:
		if inspect.is_valid():
			inspect.call(actor)

@onready var player := $"%Игрок" as CharacterBody3D
@onready var head := player.get_node("Head") as Node3D
@onready var window: Marker3D = $"../Точки/У окна"
@onready var bath := $"../Двор/Сруб" as Node3D
@onready var figure: Sprite3D = $PorchFigure
@onready var portal: Node3D = bath.get_node("Крыльцо/Вход в баню")
@onready var mitten: Node3D = MITTEN.instantiate()

var _window_started := false
var _window_time := 0.0
var _window_seen := false
var _trail_built := false
var _approach_played := false
var _mitten_seen := false
var _mitten_inspect: MittenInspect
var _roof_seen := false
var _ladder_reveal := false
var _porch_position := Vector3.ZERO
var _last_cross_fixed := false
var _wolf_played := false

var _closed_door: Transform3D
var _closed_handle: Transform3D
var _door_tween: Tween


func _ready() -> void:
	var crop := figure.texture.get_image().get_used_rect()
	figure.region_enabled = true
	figure.region_rect = Rect2(crop)
	figure.pixel_size = 1.75 / maxf(1.0, crop.size.y)
	figure.global_position = bath.get_node("Силуэт у порога").global_position - Vector3.UP * 0.38
	_porch_position = figure.global_position
	$PassingLight.global_position = figure.global_position + Vector3(0.4, 0.22, 0.22)
	$DoorDark.global_position = portal.global_position + Vector3(0.225, 0.32, -0.194)
	_closed_door = portal.get_node("Door").transform
	_closed_handle = portal.get_node("Handle").transform
	add_child(mitten)
	mitten.global_position = $"../Исповедь/Точки движения/Bench".global_position
	_mitten_inspect = MittenInspect.new()
	_mitten_inspect.name = "MittenInspect"
	_mitten_inspect.inspect = _inspect_mitten
	_mitten_inspect.collision_mask = 0
	mitten.add_child(_mitten_inspect)
	var hit := CollisionShape3D.new()
	var size := BoxShape3D.new()
	size.size = Vector3(.24, .17, .27)
	hit.shape = size
	hit.position.y = .045
	_mitten_inspect.add_child(hit)
	GameState.state_changed.connect(_sync)
	_sync()


func _sync() -> void:
	var day := GameState.day
	var phase := GameState.phase
	mitten.visible = day == 2 and phase == GameState.Phase.DAY
	_mitten_inspect.collision_layer = 2 if mitten.visible else 0
	$BareTracks.visible = day == 2 and phase == GameState.Phase.NIGHT and GameState.washed_night_two
	if day != 1 or phase != GameState.Phase.NIGHT:
		_window_started = false
		_window_time = 0.0
		_window_seen = false
		$PassingLight.hide()
	if not GameState.needs_wash():
		_approach_played = false
	if day != 3 or phase != GameState.Phase.DAY:
		_roof_seen = false
		end_ladder_reveal()
	var fixed_now := day == 3 and GameState.completed_repairs.has("fix_cross")
	if fixed_now != _last_cross_fixed:
		_last_cross_fixed = fixed_now
		end_ladder_reveal()
		_set_door_open(fixed_now and phase == GameState.Phase.DAY)
		if fixed_now and phase == GameState.Phase.DAY:
			_sound(portal.global_position, preload("res://assets/audio/foley_b/door_bath_out.ogg"), 0.94, -13.0, 32.0)
	if phase != GameState.Phase.DAY and $DoorDark.visible:
		_set_door_open(false)
	if day != 1 or phase != GameState.Phase.NIGHT:
		figure.visible = _ladder_reveal


func _physics_process(delta: float) -> void:
	var feet := player.global_position
	_maybe_forest_wolf(feet)
	if GameState.day == 1 and GameState.phase == GameState.Phase.NIGHT:
		_observe_window(feet, delta)
	if GameState.needs_wash() and not _approach_played and feet.y >= -0.4:
		if feet.z < -12.7 and feet.z > -21.0 and feet.x > -0.4 and feet.x < 14.3:
			_approach_played = true
	if $BareTracks.visible and not _trail_built:
		_build_tracks()


func _maybe_forest_wolf(feet: Vector3) -> void:
	if _wolf_played or GameState.day != 1 or GameState.phase != GameState.Phase.DAY:
		return
	# The far side of the forecourt, out of the nave, cemetery and story triggers.
	if not player.is_fading and feet.y > -.4 and feet.y < -.08 and feet.z > 17.5 and feet.z < 29.0 and feet.x < -2.0 and feet.x > -12.0:
		_wolf_played = true
		_sound(Vector3(-15.5, 2.0, 38.0), FAR_WOLF, 1.0, -27.0, 33.0, 10.0)


func _observe_window(feet: Vector3, delta: float) -> void:
	var in_room := feet.y > -0.2 and feet.y < 0.5 and feet.x > 9.3 and feet.x < 14.8 and feet.z > -8.8 and feet.z < -3.2
	var can_look: bool = in_room and not player.is_fading
	if not _window_started and can_look:
		_window_started = true
		_sound(portal.global_position, DOOR_CREAK, .85, -19.0, 20.0)
	if not _window_seen and can_look:
		var aim := head.global_position.direction_to(figure.global_position)
		if feet.distance_to(window.global_position) < 3.8 and -head.global_basis.z.dot(aim) > .965 and _window_ray_clear():
			_window_seen = true
			Cues.scare(self,.91)
			_window_time = 2.0
	elif _window_seen:
		_window_time = maxf(_window_time - delta, 0.0) if can_look else 0.0
	# A missed glance does not consume the story beat; a confirmed sighting does.
	figure.visible = can_look and (not _window_seen or _window_time > 0.0)
	$PassingLight.visible = figure.visible
	$PassingLight.light_energy = 1.4 * (clampf(_window_time * 1.8, 0.0, 1.0) if _window_seen else 1.0)


func _window_ray_clear() -> bool:
	# Layer 1 occludes the view; the dedicated layer 3 guard is only for bodies.
	var query := PhysicsRayQueryParameters3D.create(head.global_position, figure.global_position, 1, [player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func begin_ladder_reveal() -> void:
	if _roof_seen:
		return
	_roof_seen = true
	_ladder_reveal = true
	Cues.scare(self,.81)
	figure.global_position = _porch_position
	figure.visible = true
	_sound(portal.global_position, preload("res://assets/audio/foley_b/roof_bath_creak.ogg"), 0.95, -17.0, 35.0)


func update_ladder_reveal(elapsed: float) -> void:
	if not _ladder_reveal:
		return
	var snow_y := _porch_position.y - 0.52
	var turn := Vector3(9.60, snow_y + .23, -18.0)
	var foot := get_node("../Двор/Леса/ScaffoldFoot") as Marker3D
	var end := Vector3(foot.global_position.x + .62, snow_y + .23, foot.global_position.z - .72)
	if elapsed < 2.05:
		figure.global_position = _porch_position.lerp(turn, smoothstep(.25, 2.05, elapsed))
	else:
		figure.global_position = turn.lerp(end, smoothstep(2.05, 6.6, elapsed))


func play_ladder_pressure() -> void:
	if _ladder_reveal and figure.visible:
		_sound(figure.global_position, WOOD_CREAK, .93, -13.0, 28.0)


func play_cross_cue() -> void:
	_sound(portal.global_position, CROSS_CUE, .95, -12.0, 42.0, 18.0)


func _inspect_mitten(actor: Node) -> void:
	if not mitten.visible or not is_instance_valid(actor) or not actor.has_method("show_temp_hint"):
		return
	actor.show_temp_hint("Та самая варежка. Она ждала, что он вернётся к ёлке." if not _mitten_seen else "Варежка всё ещё холодная.", 3.5)
	_mitten_seen = true


func end_ladder_reveal() -> void:
	if not _ladder_reveal:
		return
	_ladder_reveal = false
	figure.visible = false
	figure.global_position = _porch_position


func _set_door_open(open: bool) -> void:
	var door := portal.get_node("Door") as Node3D
	var handle := portal.get_node("Handle") as Node3D
	if _door_tween:
		_door_tween.kill()
	if not open:
		door.transform = _closed_door
		handle.transform = _closed_handle
		$DoorDark.hide()
		return
	$DoorDark.show()
	var pivot := _closed_door.origin - Vector3(0.48, 0, 0)
	_door_tween = create_tween()
	_door_tween.tween_method(func(angle: float):
		var swing := Basis(Vector3.UP, angle)
		door.transform = Transform3D(swing * _closed_door.basis, pivot + swing * (_closed_door.origin - pivot))
		handle.transform = Transform3D(swing * _closed_handle.basis, pivot + swing * (_closed_handle.origin - pivot))
	, 0.0, -1.3, 0.95)


func _sound(point: Vector3, stream: AudioStream, pitch: float, db: float, distance: float, unit := 7.0) -> void:
	var audio := AudioStreamPlayer3D.new()
	audio.stream = stream
	audio.pitch_scale = pitch
	audio.volume_db = db
	audio.unit_size = unit
	audio.max_distance = distance
	add_child(audio)
	audio.global_position = point
	audio.finished.connect(audio.queue_free)
	audio.play()


func _build_tracks() -> void:
	_trail_built = true
	var snow := preload("res://assets/materials/grounds/pressed_trace.tres")
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	mesh.radial_segments = 7
	mesh.rings = 1
	mesh.material = snow
	for path in [
		[Vector2(12.02, -19.22), Vector2(12.7, -16.3), Vector2(16.15, -12.1)],
		[Vector2(16.4, -3.1), Vector2(16.45, 3.85), Vector2(7.9, 4.32)],
		[Vector2(-2.2, 14.4), Vector2(-0.72, 13.0)],
	]:
		var step := 0
		for i in path.size() - 1:
			var start: Vector2 = path[i]
			var end: Vector2 = path[i + 1]
			var direction := start.direction_to(end)
			var normal := direction.orthogonal()
			for j in int(start.distance_to(end) / 0.64):
				var pos := start + direction * j * 0.64 + normal * (0.11 if step % 2 else -0.11)
				_add_print(mesh, pos, direction, step % 2 == 0)
				step += 1


func _add_print(mesh: Mesh, pos: Vector2, direction: Vector2, left: bool) -> void:
	var point := Vector3(pos.x, -0.2, pos.y)
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.65, point - Vector3.UP * 0.12, 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.y < 0.7:
		return
	var forward := Vector3(direction.x, 0, direction.y)
	var side := forward.cross(Vector3.UP) * (1.0 if left else -1.0)
	for part in [
		[Vector3(0.104, 0.005, 0.14), Vector3.ZERO],
		[Vector3(0.072, 0.005, 0.095), -forward * 0.099],
		[Vector3(0.039, 0.005, 0.043), forward * 0.091 + side * 0.037],
		[Vector3(0.069, 0.005, 0.028), forward * 0.078 - side * 0.021],
	]:
		var mark := MeshInstance3D.new()
		mark.mesh = mesh
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		$BareTracks.add_child(mark)
		mark.global_transform = Transform3D(Basis(Vector3.UP, atan2(direction.x, direction.y)) * Basis.from_scale(part[0]), hit.position + part[1] + Vector3.UP * 0.008)
