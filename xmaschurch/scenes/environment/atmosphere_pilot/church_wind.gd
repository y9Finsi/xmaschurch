extends AudioStreamPlayer3D
## Occlude the existing outdoor recording at playable interior bounds.
## Phase fades and narrative ducks still own volume_db and playback.
## Coordinates are local to the temple instance; overlapping rooms avoid
## a false gust where the nave joins a wing or entrance vestibule.

const MAIN_ROOM := AABB(Vector3(-5.90, -.08, -11.90), Vector3(11.80, 11.68, 23.93))
const ORGAN_WING := AABB(Vector3(-9.90, -.08, -2.84), Vector3(4.85, 4.78, 5.68))
const RECTORY := AABB(Vector3(5.02, -.08, -8.84), Vector3(9.87, 4.09, 11.70))

@onready var _temple := get_node_or_null("../../Храм/Здание") as Node3D
@onready var _front_door := _room_node(^"Structure/Doors/MainDoor")
@onready var _side_door := _room_node(^"Structure/Doors/EastExitDoor")
@onready var _open_unit := unit_size
@onready var _open_max := max_db
@onready var _open_cutoff := attenuation_filter_cutoff_hz
@onready var _open_filter := attenuation_filter_db

var _cover := 0.0
var _has_listener := false
var _last_cover := -1.0
var _last_volume := INF


func _ready() -> void:
	_start_arrival_wind.call_deferred()


func _start_arrival_wind() -> void:
	var scene := get_tree().current_scene
	if await SceneHandoff.wait_until_revealed(scene) and not playing:
		play()


func _room_node(path: NodePath) -> Node3D:
	return _temple.get_node_or_null(path) as Node3D if _temple else null


func _process(delta: float) -> void:
	if get_tree().paused:
		return
	var listener := get_viewport().get_camera_3d()
	if not listener or not _temple:
		return
	var target := _acoustic_cover(listener.global_position)
	_cover = lerpf(_cover, target, 1.0 - exp(-delta / 0.24)) if _has_listener else target
	_has_listener = true

	if absf(_cover - target) < .0001:
		_cover = target
	var changed := not is_equal_approx(_cover, _last_cover)
	if changed:
		# Inverse distance responds linearly to unit_size at a fixed distance.
		# Multiply the day/scene mix, never overwrite its level.
		unit_size = _open_unit * db_to_linear(lerpf(0.0, -13.0, _cover))
		attenuation_filter_cutoff_hz = lerpf(_open_cutoff, 780.0, _cover)
		attenuation_filter_db = lerpf(_open_filter, -17.0, _cover)
		_last_cover = _cover
	if changed or not is_equal_approx(volume_db, _last_volume):
		# Avoid attenuation spikes near the emitter while retaining phase ducks.
		var cover_ceiling := volume_db - _cover * 15.0
		max_db = lerpf(_open_max, minf(_open_max, cover_ceiling), smoothstep(.05, .65, _cover))
		_last_volume = volume_db


func get_acoustic_cover() -> float:
	return _cover


func _acoustic_cover(location: Vector3) -> float:
	var p := _temple.to_local(location)
	var cover := maxf(_blend_room(p, MAIN_ROOM), maxf(_blend_room(p, ORGAN_WING), _blend_room(p, RECTORY)))
	if cover < .001:
		return 0.0
	var door_leak := maxf(_door_leak(location, _front_door, 2.1), _door_leak(location, _side_door, 1.22))
	return cover * (1.0 - .79 * door_leak)


func _blend_room(p: Vector3, room: AABB) -> float:
	var d := (p - room.get_center()).abs()
	var edges := room.size * .5 - d
	return smoothstep(-.12, .88, minf(edges.x, minf(edges.y, edges.z)))


func _door_leak(location: Vector3, door: Node3D, half_width: float) -> float:
	if not door or not door.get("is_open"):
		return 0.0
	var local := door.to_local(location)
	# Only the opening itself bleeds, not the whole side of the building.
	return (1.0 - smoothstep(0.6 * half_width, half_width + .35, absf(local.x))) \
		* (1.0 - smoothstep(0.2, 3.75, absf(local.z))) \
		* (1.0 - smoothstep(2.3, 3.1, local.y))
