extends WorldEnvironment

@onready var yard_light: DirectionalLight3D = $"../YardLight"

func _ready() -> void:
	GameState.state_changed.connect(_apply_phase)
	_apply_phase()

func _apply_phase() -> void:
	if environment == null:
		return
	var sky_mat: ProceduralSkyMaterial = null
	if environment.sky and environment.sky.sky_material is ProceduralSkyMaterial:
		sky_mat = environment.sky.sky_material

	match GameState.phase:
		GameState.Phase.DAY:
			environment.ambient_light_energy = 0.7
			environment.fog_light_color = Color(0.45, 0.52, 0.65)
			environment.fog_density = 0.025
			if sky_mat:
				sky_mat.sky_top_color = Color(0.22, 0.32, 0.48)
				sky_mat.sky_horizon_color = Color(0.55, 0.62, 0.74)
				sky_mat.ground_horizon_color = Color(0.55, 0.62, 0.74)
				sky_mat.ground_bottom_color = Color(0.18, 0.22, 0.30)
			if yard_light:
				yard_light.light_energy = 0.9
		GameState.Phase.EVENING:
			environment.ambient_light_energy = 0.35
			environment.fog_light_color = Color(0.18, 0.20, 0.34)
			environment.fog_density = 0.045
			if sky_mat:
				sky_mat.sky_top_color = Color(0.08, 0.10, 0.22)
				sky_mat.sky_horizon_color = Color(0.28, 0.22, 0.36)
				sky_mat.ground_horizon_color = Color(0.28, 0.22, 0.36)
				sky_mat.ground_bottom_color = Color(0.06, 0.07, 0.12)
			if yard_light:
				yard_light.light_energy = 0.35
		GameState.Phase.NIGHT:
			environment.ambient_light_energy = 0.12
			environment.fog_light_color = Color(0.05, 0.07, 0.12)
			environment.fog_density = 0.075
			if sky_mat:
				sky_mat.sky_top_color = Color(0.01, 0.015, 0.04)
				sky_mat.sky_horizon_color = Color(0.06, 0.08, 0.15)
				sky_mat.ground_horizon_color = Color(0.06, 0.08, 0.15)
				sky_mat.ground_bottom_color = Color(0.01, 0.01, 0.03)
			if yard_light:
				yard_light.light_energy = 0.08
