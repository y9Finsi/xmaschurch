@tool
extends RefCounted

# One integrator per actor. Position and velocity are normalized canvas units.
var offset := Vector2.ZERO
var velocity := Vector2.ZERO
var previous := Vector2.ZERO
var initialized := false
var facing := 0.0
var phase := 0.0
var look := Vector2.ZERO
var delay := Vector2.ZERO
var airflow := 0.0

func step(target: Vector2, dt: float) -> Vector2:
	if not initialized or dt > 0.2:
		initialized = true
		previous = target
		offset = target
		velocity = Vector2.ZERO
	if dt <= 0.0:
		return offset - previous
	var count := clampi(ceili(dt * 120.0), 1, 24)
	var h := minf(dt, 0.2) / count
	for i in count:
		var anchor := previous.lerp(target, float(i + 1) / count)
		velocity += (225.0 * (anchor - offset) - 19.0 * velocity) * h
		offset += velocity * h
	previous = target
	return (offset - target).limit_length(0.0036)

func track(relative: Vector3, height: float, dt: float) -> void:
	var angle := atan2(relative.x, relative.z)
	var error := wrapf(angle - facing, -PI, PI)
	var turn := (error - clampf(error, -0.17, 0.17)) * (1.0 - exp(-4.4 * dt))
	facing = angle - clampf(error - turn, -0.44, 0.44)
	var vertical := atan2(height * 0.89 - relative.y, maxf(0.25, Vector2(relative.x,relative.z).length()))
	var goal := Vector2(clampf((angle-facing)*2.6,-1,1), clampf(vertical*1.7,-1,1))
	look = look.lerp(goal, 1.0-exp(-15.0*dt))
	delay = delay.lerp(look, 1.0-exp(-6.0*dt))
	airflow = lerpf(airflow, clampf(turn*7.0,-1,1), 1.0-exp(-8.0*dt))
