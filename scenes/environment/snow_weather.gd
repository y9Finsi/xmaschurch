extends GPUParticles3D

## Скрипт привязывает интенсивность снегопада к фазе дня из GameState.
## Используем amount_ratio вместо amount, чтобы не пересоздавать буфер на GPU.

@export_enum("None", "Church", "Dream stair and tunnel") var shell_mask := 1
@export var use_campaign_weather := true
var _flake_material: ShaderMaterial
var _authored_amount: int
var _authored_preprocess: float


func _ready() -> void:
	_authored_amount = amount
	_authored_preprocess = preprocess
	TapePreferences.changed.connect(_apply_render_budget)
	_apply_render_budget()
	var flake := draw_pass_1 as QuadMesh
	if flake and flake.material is ShaderMaterial:
		# Phase updates in one room never recolor another scene's flakes.
		var local_flake := flake.duplicate() as QuadMesh
		_flake_material = flake.material.duplicate() as ShaderMaterial
		_flake_material.set_shader_parameter("shell_mask", shell_mask)
		local_flake.material = _flake_material
		draw_pass_1 = local_flake
	if use_campaign_weather:
		GameState.state_changed.connect(_apply_phase)
		GameState.daylight_progress_changed.connect(_apply_phase)
		_apply_phase()


func _apply_phase() -> void:
	var storm := GameState.is_gate_open()
	if _flake_material:
		_flake_material.set_shader_parameter("soft_flakes", storm)
	if storm:
		amount_ratio = 1.0
		speed_scale = 1.35
		return
	match GameState.phase:
		GameState.Phase.DAY:
			var t := GameState.daylight_progress()
			amount_ratio = lerpf(.45,.75,t)
			speed_scale = lerpf(.85,1.,t)
		GameState.Phase.EVENING:
			amount_ratio = 0.75
			speed_scale = 1.0
		GameState.Phase.NIGHT:
			amount_ratio = 1.0
			speed_scale = 1.25




func _apply_render_budget() -> void:
	var low := TapePreferences.uses_low_render_budget()
	var wanted_amount := maxi(1, roundi(float(_authored_amount) * .40)) if low else _authored_amount
	var wanted_warmup := minf(_authored_preprocess, 1.1) if low else _authored_preprocess
	if preprocess != wanted_warmup:
		preprocess = wanted_warmup
	if amount != wanted_amount:
		amount = wanted_amount
