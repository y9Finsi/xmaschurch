@tool
extends RefCounted

const SHARED_GRADE_META := &"xmas_shared_camera_grade"
const CANVAS_GRADE_META := &"xmas_camera_canvas_owns_grade"
## Measured native Texture3D grades. Signed amount crosses an exact bypass at
## zero; it is not a graded screen overlay or a second tone mapper.
const DAY: Array[Texture3D] = [
	preload("res://assets/luts/xerion86/day_1.png"),
	preload("res://assets/luts/xerion86/day_2.png"),
	preload("res://assets/luts/xerion86/day_3.png"),
	preload("res://assets/luts/xerion86/day_4.png"),
	preload("res://assets/luts/xerion86/day_5.png"),
	preload("res://assets/luts/xerion86/day_6.png"),
	preload("res://assets/luts/xerion86/day_7.png"),
	preload("res://assets/luts/xerion86/day_8.png"),
]
const NIGHT: Array[Texture3D] = [
	preload("res://assets/luts/xerion86/night_1.png"),
	preload("res://assets/luts/xerion86/night_2.png"),
	preload("res://assets/luts/xerion86/night_3.png"),
	preload("res://assets/luts/xerion86/night_4.png"),
	preload("res://assets/luts/xerion86/night_5.png"),
	preload("res://assets/luts/xerion86/night_6.png"),
	preload("res://assets/luts/xerion86/night_7.png"),
	preload("res://assets/luts/xerion86/night_8.png"),
]

var _environment: Environment
var _fade: Tween
var _current := 0.0
var _goal := 2.0
var _last_bin := 99
var _can_grade := false


func retarget(host: Node, env: Environment, signed_amount: float, seconds: float, instant: bool) -> void:
	# Only Forward+ uses the color response verified by the native ramp.
	if RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	if _environment != env:
		if _fade:
			_fade.kill()
		# Don't stack with a preexisting adjustment/grade or an unknown path.
		_environment = env
		var shared_grade := env.get_meta(SHARED_GRADE_META) as Texture3D if env != null and env.has_meta(SHARED_GRADE_META) else null
		var neutral := env != null and not env.adjustment_enabled and env.adjustment_color_correction == null
		_can_grade = (neutral or shared_grade != null) and is_equal_approx(env.adjustment_brightness, 1.0) \
			and is_equal_approx(env.adjustment_contrast, 1.0) and is_equal_approx(env.adjustment_saturation, 1.0)
		_current = 0.0
		_goal = 2.0
		_last_bin = 99
	if not _can_grade:
		return
	var target := clampf(signed_amount, -1.0, 1.0)
	if not instant and is_equal_approx(target, _goal):
		return
	_goal = target
	if _fade:
		_fade.kill()
		_fade = null
	if instant or is_equal_approx(_current, target):
		_apply(target)
		return
	_fade = host.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_fade.tween_method(_apply, _current, target, seconds)


func _apply(value: float) -> void:
	_current = value
	var bin := clampi(roundi(value * 8.0), -8, 8)
	if bin == _last_bin:
		return
	_last_bin = bin
	# A genuine no-LUT state: also avoids ever quantizing the neutral scenes.
	# Match the exposure trim to the native grade, including the neutral crossing.
	_environment.adjustment_brightness = 1.0 - (.095 if bin > 0 else .13) * absf(float(bin)) / 8.
	# The selected global look replaces just the old color table. Keep the
	# phase-specific exposure protection, including the neutral crossing.
	var shared_grade := _environment.get_meta(SHARED_GRADE_META) as Texture3D if _environment.has_meta(SHARED_GRADE_META) else null
	if shared_grade != null:
		# WorldCameraLook owns the single grading pass for night interiors.
		# Keep the phase brightness trim, but never stack the native LUT.
		_environment.adjustment_color_correction = null if _environment.has_meta(CANVAS_GRADE_META) else shared_grade
		_environment.adjustment_enabled = true
		return
	if bin == 0:
		_environment.adjustment_enabled = false
		_environment.adjustment_color_correction = null
		return
	var lut: Texture3D = DAY[bin - 1] if bin > 0 else NIGHT[-bin - 1]
	_environment.adjustment_color_correction = lut
	_environment.adjustment_enabled = true
