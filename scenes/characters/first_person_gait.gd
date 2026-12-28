extends RefCounted
## Pure two-step gait model. Drives only the first-person lens, never the player or aim.

const Profile := preload("res://scenes/characters/first_person_motion_profile.gd")
const START_PHASE := 0.76
const MIN_PACE := 0.24
const SETTLED := 0.002

var offset := Vector3.ZERO
var angles := Vector3.ZERO
var _phase := START_PHASE
var _strength := 0.0


func advance(delta: float, pace: float, full_speed: float, profile: Profile) -> bool:
	var stepped := false
	var active := pace >= MIN_PACE
	if active:
		var step_delta := pace * delta / maxf(profile.step_distance, 0.3)
		var advanced := _phase + step_delta
		stepped = floori(advanced) != floori(_phase)
		_phase = fposmod(advanced, 2.0)
	var goal := sqrt(clampf(pace / maxf(full_speed, MIN_PACE), 0.0, 1.0)) if active else 0.0
	var time_constant := profile.ease_in if goal > _strength else profile.ease_out
	_strength = lerpf(_strength, goal, 1.0 - exp(-delta / maxf(time_constant, 0.02)))
	if not active and _strength < SETTLED:
		reset()
		return false
	var side := sin(_phase * PI)
	var lift := -cos(_phase * TAU)
	offset = Vector3(side * profile.sway, lift * profile.rise, 0.0) * _strength
	angles = Vector3(lift * deg_to_rad(profile.pitch_degrees), 0.0,
		-side * deg_to_rad(profile.roll_degrees)) * _strength
	return stepped


func reset() -> void:
	offset = Vector3.ZERO
	angles = Vector3.ZERO
	_strength = 0.0
	_phase = START_PHASE
