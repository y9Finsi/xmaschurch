extends RefCounted
## Scene-local winter optics. No autoload, camera, environment, gameplay
## trigger, save state or frame callback is created by this component.

const AIR := preload("res://scenes/dreams/marusia_festive_dream/shaders/festive_air.gdshader")
const ALPINE := preload("res://scenes/dreams/marusia_festive_dream/shaders/winter_ridge.gdshader")
const POWDER := preload("res://assets/textures/pbr_refboard/snow_powder_color_roughness.png")
const STONE := preload("res://assets/textures/refboard_stone_reset/worn_sandstone_color.png")
const MainMountainRidges := preload("res://scenes/environment/mountain_ridges.gd")
const MainLighting := preload("res://scripts/day_night_lighting.gd")
const MainGrade := preload("res://scripts/church_world_lut.gd")
# Use the parish's Filmic baseline. Dream progression only changes the
# scene's light, exposure and existing airborne scattering.
const CHURCH_EXPOSURE := 1.0
const CHURCH_WHITE := 2.8
const LIFT_SECONDS := 2.55

var _env: Environment
var _sky: ShaderMaterial
var _key: DirectionalLight3D
var _rim: DirectionalLight3D
var _air := ShaderMaterial.new()
var _grade := MainGrade.new()
var _lattice: ImageTexture
var _noise := FastNoiseLite.new()
var _lift_time := 0.0
var _started := false

func _init() -> void:
	# Deterministic low basin under the forest; the skyline comes from main.
	_noise.seed = 723
	_noise.frequency = .006
	_noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_noise.fractal_octaves = 6
	_noise.fractal_gain = .39

func install(host: Node3D, env: Environment, sky: ShaderMaterial, key: DirectionalLight3D, rim: DirectionalLight3D) -> void:
	_env = env
	_sky = sky
	_key = key
	_rim = rim
	# Don't multiply a second optical depth over the Snow Road style pass.
	_env.fog_enabled = false
	_env.volumetric_fog_enabled = false
	_install_church_response(host)
	var carrier := MeshInstance3D.new()
	carrier.name = "ValleyAir"
	var quad := QuadMesh.new()
	quad.size = Vector2(2.,2.)
	carrier.mesh = quad
	carrier.custom_aabb = AABB(Vector3(-320.,-135.,-400.), Vector3(640.,310.,760.))
	carrier.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	carrier.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	_lattice = _weather_lattice()
	_air.shader = AIR
	_air.set_shader_parameter(&"airflow", _lattice)
	# Opaque firs and landings contribute real depth. Nearby transparent
	# portraits, ice/glass and doorway wisps retain their own alpha on top.
	_air.render_priority = -100
	carrier.material_override = _air
	host.add_child(carrier)
	set_climb(0.)

func _install_church_response(host: Node3D) -> void:
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.tonemap_white = CHURCH_WHITE
	_env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	# Same restrained bloom and contact shading as main.tscn. Native fog
	# stays disabled because ValleyAir already integrates the dense bank.
	_env.glow_enabled = true
	_env.glow_intensity = .61
	_env.glow_strength = .78
	_env.glow_hdr_scale = 1.29
	_env.glow_hdr_luminance_cap = 2.0
	var glow_levels := [0.0, .80, .40, .10, 0.0, 0.0, 0.0]
	for i in glow_levels.size():
		_env.set_glow_level(i, glow_levels[i])
	_env.ssao_enabled = true
	_env.ssao_radius = .76
	_env.ssao_intensity = 2.35
	_env.ssao_power = 1.5
	_env.ssao_detail = .50
	_env.ssao_horizon = .06
	_env.ssao_sharpness = .98
	_env.ssao_light_affect = .23
	# One native night grade at the same strength as the church, not a
	# fullscreen screen tint stacked with a second contrast/saturation grade.
	_grade.retarget(host, _env, -1.0, 0.0, true)


func set_climb(steady: float) -> void:
	# The route supplies only a time-smoothed, already-earned climb. Camera
	# position, speed, jumps and render delta never enter this film response.
	var t := smoothstep(0., 1., clampf(steady,0.,1.))
	var dusk: Dictionary = MainLighting.PROFILES[GameState.Phase.EVENING]
	var night: Dictionary = MainLighting.PROFILES[GameState.Phase.NIGHT]
	var toward_night := lerpf(.80, 1.0, t)
	var fog_tint := (dusk.fog as Color).lerp(night.fog, toward_night)
	var horizon := (dusk.horizon as Color).lerp(night.horizon, toward_night)
	var sky_fill := (dusk.ambient_tint as Color).lerp(night.ambient_tint, toward_night)
	_env.tonemap_exposure = CHURCH_EXPOSURE * lerpf(1.0, .72, t)
	# Warm practicals still lead to the first jump, with neutral fill
	# supporting the cold upper route. Fade smoothly by earned height.
	_env.ambient_light_color = sky_fill.lerp(Color.WHITE, lerpf(.70, .53, t))
	_env.ambient_light_energy = lerpf(.61, .42, t)
	_key.light_color = Color("#ffe4bb").lerp(night.sun_color, .79 * t)
	_key.light_energy = lerpf(1.05, .49, t)
	_key.shadow_opacity = lerpf(.51, .28, t)
	_rim.light_color = (night.sun_color as Color).lerp(Color.WHITE, lerpf(.55, .20, t))
	_rim.light_energy = lerpf(.30, .23, t)
	# The bank uses the same sky/fog colors, but density, lift timing and
	# visibility around the route remain the dream's own.
	_air.set_shader_parameter(&"bank_light", fog_tint.lerp(Color.WHITE, lerpf(.42, .19, t)))
	_air.set_shader_parameter(&"high_light", fog_tint.lerp(horizon, .45).lerp(Color.WHITE, lerpf(.55, .29, t)))
	_sky.set_shader_parameter(&"zenith", (dusk.top as Color).lerp(night.top, toward_night))
	_sky.set_shader_parameter(&"horizon", horizon)
	_sky.set_shader_parameter(&"nadir", (dusk.bottom as Color).lerp(night.bottom, toward_night))
	_sky.set_shader_parameter(&"cloud_weight", lerpf(dusk.cloud, night.cloud, toward_night))
	_sky.set_shader_parameter(&"horizon_blush", lerpf(dusk.blush, night.blush, toward_night))

func advance_reveal(delta: float, on_axe: bool) -> float:
	_started = _started or on_axe
	if not _started:
		return 0.
	if _lift_time >= LIFT_SECONDS:
		return 1.
	_lift_time = minf(LIFT_SECONDS, _lift_time + maxf(delta, 0.))
	var u := clampf(_lift_time / LIFT_SECONDS, 0., 1.)
	# Minimum-jerk travel; both speed and acceleration settle at the ends.
	var revealed := u*u*u*(10.+u*(6.*u-15.))
	revealed = clampf(revealed, 0., 1.)
	_air.set_shader_parameter(&"unveiled", revealed)
	return revealed

func ground_at(x: float, z: float) -> float:
	var radius := Vector2(x, (z + 39.0) * .80).length()
	return -28.0 + 8.5 * _noise.get_noise_2d(x, z) - 60.0 * smoothstep(235.0, 286.0, radius)

func build_valley(host: Node3D) -> void:
	# Only the low basin is local. Both visible mountain layers use the
	# main church scene's original mountain generator, not a copy.
	const SECTORS := 72
	const RADII := [25.,45.,64.,83.,106.,130.,160.,197.,235.,262.,300.]
	var rings := RADII.size()
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	vertices.resize(1+rings*SECTORS)
	normals.resize(vertices.size())
	indices.resize(SECTORS*(1+(rings-1)*2)*3)
	vertices[0] = Vector3(0.,ground_at(0.,-39.),-39.)
	normals[0] = Vector3.UP
	for j in rings:
		var r: float = RADII[j]
		for i in SECTORS:
			var a := TAU*float(i)/float(SECTORS)
			var x := r*sin(a)
			var z := r*cos(a)/.80-39.
			vertices[1+j*SECTORS+i] = Vector3(x,ground_at(x,z),z)
	var at := 0
	for j in rings:
		for i in SECTORS:
			var k := 1+j*SECTORS+i
			var left := 1+j*SECTORS+(i+SECTORS-1)%SECTORS
			var right := 1+j*SECTORS+(i+1)%SECTORS
			var outside := mini(k+SECTORS,1+(rings-1)*SECTORS+i)
			var inside := 0 if j==0 else k-SECTORS
			normals[k] = (vertices[outside]-vertices[inside]).cross(vertices[right]-vertices[left]).normalized()
			if j==0:
				indices[at]=0; indices[at+1]=right; indices[at+2]=k; at+=3
			else:
				indices[at]=k-SECTORS; indices[at+1]=right-SECTORS; indices[at+2]=right
				indices[at+3]=k-SECTORS; indices[at+4]=right; indices[at+5]=k; at+=6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = ALPINE
	mat.set_shader_parameter(&"powder", POWDER)
	mat.set_shader_parameter(&"crag", STONE)
	var landscape := MeshInstance3D.new()
	landscape.name = "ContinuousSnowBasin"
	landscape.mesh = mesh
	landscape.material_override = mat
	landscape.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	landscape.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	host.add_child(landscape)

	var ridges := MainMountainRidges.new()
	ridges.name = "MainSceneMountainRidges"
	ridges.position = Vector3(0.0, -6.0, -39.0)
	ridges.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ridges.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var ridge_material := StandardMaterial3D.new()
	ridge_material.vertex_color_use_as_albedo = true
	ridge_material.roughness = 1.0
	ridges.material_override = ridge_material
	host.add_child(ridges)

func _weather_lattice() -> ImageTexture:
	# Hardware-linear read from a deterministic wrapped field. One texture
	# is shared between the valley and the small plume in the doorway.
	var rng := RandomNumberGenerator.new()
	rng.seed = 723050
	var pixels := PackedByteArray()
	pixels.resize(64*64)
	for i in pixels.size():
		pixels[i] = rng.randi() & 255
	return ImageTexture.create_from_image(Image.create_from_data(64,64,false,Image.FORMAT_R8,pixels))

func install_door_fog(threshold: Node3D) -> void:
	# A closed analytic local volume; the box is only the fragment footprint,
	# never the visible prop. The old physical door, hinge and trigger remain.
	var enclosure := BoxMesh.new()
	enclosure.size = Vector3(3.60,3.98,4.40)
	var plume := MeshInstance3D.new()
	plume.name = "Outbreath"
	plume.position = Vector3(0.,1.65,1.52)
	plume.mesh = enclosure
	plume.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	plume.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# The material fades before this cut; the localized integration doesn't
	# consume fill-rate from the starting table.
	plume.visibility_range_end = 42.
	var smoke := ShaderMaterial.new()
	smoke.shader = preload("res://scenes/dreams/marusia_festive_dream/shaders/door_outbreath.gdshader")
	smoke.set_shader_parameter(&"airflow",_lattice)
	smoke.render_priority = 4
	plume.material_override = smoke
	threshold.add_child(plume)
