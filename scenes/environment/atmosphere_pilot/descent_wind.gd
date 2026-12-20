extends AudioStreamPlayer3D
## A small belt of wind between the yard and the burial ground. The main wind
## still owns phase and story silence; this only fills its spatial dead zone.

const SILENT_DB := -75.0
const FULL_DB := -21.0
const PLAY_FLOOR := 0.003

@onready var _world_wind := get_node_or_null("../../Окружение/Ветер") as AudioStreamPlayer3D
var _gain := 0.0


func _process(delta: float) -> void:
	var camera := get_viewport().get_camera_3d()
	var target := 0.0
	if camera and is_visible_in_tree() and GameState.phase == GameState.Phase.NIGHT \
			and is_instance_valid(_world_wind) and _world_wind.playing and not _world_wind.stream_paused:
		var listener := get_parent_node_3d().to_local(camera.global_position)
		var station := -listener.z
		target = smoothstep(48.0, 63.0, station) * (1.0 - smoothstep(76.0, 98.0, station))
		target *= 1.0 - smoothstep(10.0, 22.0, absf(listener.x - position.x))
	if not playing and target <= PLAY_FLOOR:
		return
	if not playing:
		# Start into the existing loop while the fade still masks the attack.
		_gain = 0.0
		volume_db = SILENT_DB
		play(3.1)
	_gain = lerpf(_gain, target, 1.0 - exp(-delta / (0.60 if target > _gain else 0.32)))
	volume_db = maxf(SILENT_DB, FULL_DB + linear_to_db(maxf(_gain, PLAY_FLOOR)))
	if target <= PLAY_FLOOR and _gain <= PLAY_FLOOR:
		stop()
