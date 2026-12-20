extends RefCounted
## A zero-energy light does not contribute, but a visible instance can still
## participate in light clustering and shadow rendering. Never hide it early
## during a fade and never make a finished/never-enabled light visible again.

static func retarget(light: Light3D, energy: float, fade: Tween, duration: float) -> void:
	var off := is_zero_approx(energy)
	if fade == null or (off and (not light.visible or is_zero_approx(light.light_energy))):
		light.light_energy = energy
		light.visible = not off
		return
	if not light.visible:
		light.light_energy = 0.0
		light.visible = true
	fade.tween_property(light, ^"light_energy", energy, duration)
	if off:
		# The common parent tween is cancelled whenever a new phase wins.
		# chain() is not appropriate here: that would serialize every lamp.
		fade.tween_callback(_hide_finished.bind(light)).set_delay(duration)


static func _hide_finished(light: Light3D) -> void:
	if is_instance_valid(light) and is_zero_approx(light.light_energy):
		light.visible = false
