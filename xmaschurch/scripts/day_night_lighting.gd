@tool
extends WorldEnvironment

const PhaseLight := preload("res://scripts/phase_light.gd")
const DayFlow := preload("res://scripts/day_flow.gd")
const WorldLut := preload("res://scripts/church_world_lut.gd")
const GLASS: ShaderMaterial = preload("res://assets/materials/chapel_glass.tres")
const VALLEY_SNOW: ShaderMaterial = preload("res://scenes/cemetery/trail_snow.tres")
# Daylight distance haze: less bright sky scatter, with nearer lights unchanged.
const PARISH_FOG_GRAIN: Texture3D = preload("res://scenes/environment/parish_fog_grain.tres")
const OUTDOOR_SKYLIGHT := [0.86, 0.70, 0.59]
const DAY_FOG_FILTER := Color(.95, .98, 1.)
const DAY_HORIZON_FILTER := Color(0.84, 0.90, 0.98)
const DAY_FOG_MAX_SKY_MIX := 0.10
# Match the separate night opening of winter_night_sky rather than reusing the sun azimuth.
const MOON_FROM := Vector3(-0.39, 0.37, -0.85)
const ORGAN_AIR := AABB(Vector3(-9.85, 0.0, -2.95), Vector3(4.2, 4.9, 5.9))
# Compact interior reflection volumes; match the authored room boundaries.
# Full-world captures or continually updating probes are intentionally avoided.
const AAA_REFLECTION_ROOMS := [
	# Nave ends at the inner arch at z=6; the adjoining narthex extends to
	# the exterior portal at z=12. Keep independent inset capture volumes.
	AABB(Vector3(-5.3, 0.0, -11.2), Vector3(10.6, 5.2, 17.0)),
	AABB(Vector3(-5.3, 0.0, 6.2), Vector3(10.6, 5.1, 5.2)),
	ORGAN_AIR,
	AABB(Vector3(9.05, 0.0, -2.80), Vector3(5.75, 3.20, 5.60)),
	AABB(Vector3(9.05, 0.0, -8.70), Vector3(5.75, 3.20, 5.60)),
]
const AAA_CONTACT_SETTINGS := {
	&"reflected_light_source": Environment.REFLECTION_SOURCE_SKY,
	&"ssao_radius": 0.52,
	&"ssao_intensity": 2.0,
	&"ssao_light_affect": 0.08,
	&"ssao_detail": 0.65,
	&"ssao_sharpness": 0.92,
	&"ssao_horizon": 0.075,
	&"volumetric_fog_temporal_reprojection_amount": 0.82,
}
const AAA_PROBE_INTENSITY := 0.38

# Cold bounced skylight, a lower warm horizon only at blue hour, and
# stage-authored amber lights left free to define near-field contrast.
const PROFILES := [
	{ "ambient": .27, "ambient_tint": Color(.51,.61,.76), "fog": Color(.61,.63,.66), "scatter": .53, "density": .014, "vol_density": .0043,
	  "top": Color(.14,.25,.42), "horizon": Color(.77,.70,.63), "bottom": Color(.16,.20,.255),
	  "cloud": .46, "blush": .0, "sun_color": Color(.98,.935,.865), "mountain_tint": Color(.88,.92,.97),
	  "sun": .83, "sun_disc": .0, "sun_blur": 1.75, "glass": Color(.75,.85,1.0), "radiance": 1.12 },
	{ "ambient": .17, "ambient_tint": Color(.335,.38,.47), "fog": Color(.49,.51,.535), "scatter": .31, "density": .018, "vol_density": .0051,
	  "top": Color(.09,.12,.19), "horizon": Color(.41,.389,.395), "bottom": Color(.074,.084,.13),
	  "cloud": .66, "blush": .43, "sun_color": Color(.91,.76,.62), "mountain_tint": Color(.82,.90,.98),
	  "sun": .29, "sun_disc": .9, "sun_blur": 1.0, "glass": Color(1.0,.78,.48), "radiance": 1.52 },
	{ "ambient": .085, "ambient_tint": Color(.31,.36,.47), "fog": Color(.38,.395,.424), "scatter": .18, "density": .022, "vol_density": .0055,
	  "top": Color(.050,.065,.096), "horizon": Color(.21,.249,.294), "bottom": Color(.029,.04,.065),
	  "cloud": .81, "blush": .0, "sun_color": Color(.655,.76,.94), "mountain_tint": Color(.72,.83,.97),
	  "sun": .115, "sun_disc": 1.2, "sun_blur": 1.0, "glass": Color(1.0,.06,.06), "radiance": .72 },
	{ "ambient": .105, "ambient_tint": Color(.51,.55,.61), "fog": Color(.29,.305,.33), "scatter": .25, "density": .035, "vol_density": .0075,
	  "top": Color(.057,.077,.118), "horizon": Color(.174,.205,.267), "bottom": Color(.058,.073,.10),
	  "cloud": .72, "blush": .0, "sun_color": Color(.70,.80,.96), "mountain_tint": Color(.72,.80,.91),
	  "sun": .115, "sun_disc": .95, "sun_blur": 1.05, "glass": Color(1.0,.78,.48), "radiance": 1.15 },
]

@export_range(1.0, 30.0) var transition_seconds := 8.0
## Multiplier of deliberately weak max Bodycam (.20) and Gloom (.08) grades.
@export_range(0.0, 1.0, 0.125) var day_lut_weight := 1.0
@export_range(0.0, 1.0, 0.125) var night_lut_weight := 1.0
var _world_lut := WorldLut.new()
@onready var yard_light: DirectionalLight3D = $"%Солнце"
@onready var _authored_fog_sky_mix: float = environment.fog_aerial_perspective if environment else 0.0
@onready var _phase_ambient: float = environment.ambient_light_energy if environment else 0.0
var _room_ambient := 1.0
var _camera_outdoor_mix := 1.0
# The nave was already art-directed. Carry two phase-animated air profiles
# through the doorway rather than globally replacing its mist with yard air.
var _street_air := Vector3.ZERO # scatter energy, distance density, volume density
var _room_air := Vector3.ZERO
var _glass_levels := Vector2.ZERO # exterior reflection vs. light transmitted toward the nave
var _last_glass := -1.0
var _street_tint := Color.WHITE
var _room_tint := Color.WHITE
var _street_vol_tint := Color.WHITE
var _room_vol_tint := Color.WHITE
var _last := Vector4i(-1, -1, -1, -1)
var _last_overcast := false
var _fade: Tween
var _day_energy := {}
# The sauna is a sealed set below the world, not a dip in the outdoor fog bank.
const SAUNA_INTERIOR := AABB(Vector3(-3.45, -0.02, -2.45), Vector3(6.90, 2.92, 4.83))
@onready var _sauna := get_node_or_null("../../Двор/Баня") as Node3D
var _outside_height_fog := 0.0
var _sauna_height_fog_bypassed := false
const Air := preload("res://scripts/winter_air.gd")
const ParishLights := preload("res://scripts/parish_lights.gd")
var _drift_banks: Array[FogVolume] = []
var _bank_origins: Array[Vector3] = []
var _weather_clock := 0.0
var _next_drift := 0.0
var _strings: ParishLights
var _original_rotation := Vector3.ZERO
var _aperture_energy := {}
var _rectory_keys: Dictionary = {}
var _night_banks: Dictionary[FogMaterial, Vector2] = {}
var _cemetery_mist: FogVolume
var _east_valley_mist: FogMaterial
var _forest_floor_mist: Array[FogMaterial] = []
var _aaa_lighting_enabled := false
var _aaa_profile_active := false
var _aaa_environment_baseline: Dictionary = {}
var _aaa_sky_key := MOON_FROM
var _aaa_sky_color := Color(0.66, 0.76, 0.94)
var _aaa_sky_radiance := 0.0
var _aaa_probe: ReflectionProbe
var _aaa_probe_room := -1
var _aaa_room_candidate := -1
var _aaa_room_dwell := 0.0
var _aaa_probe_capture_wait := 0.0
var _aaa_probe_phase := Vector3i(-1, -1, -1)



func _ready() -> void:
	if Engine.is_editor_hint():
		set_process(false)
		return
	if environment:
		for property in AAA_CONTACT_SETTINGS:
			_aaa_environment_baseline[property] = environment.get(property)
	add_to_group(&"aaa_lighting_controller")
	_strings = ParishLights.new()
	add_child(_strings)
	_weather_bank(_strings, Vector3(-13,.4,19), Vector3(14,2.9,24), .115)
	_weather_bank(_strings, Vector3(16,.1,23), Vector3(25,3.4,12), .14)
	var church_bank := _weather_bank(_strings, Vector3(-16,.65,-11), Vector3(15,3.7,26), .13)
	_night_banks[church_bank.material as FogMaterial] = Vector2(.13, .148)
	_weather_bank(_strings, Vector3(8,.3,-26), Vector3(27,3.3,11), .14)
	# Follow the outer bank at the descent's bend; leave the path and lamps clear.
	var cemetery := get_node_or_null("../../Старое кладбище") as Node3D
	if cemetery:
		_install_east_valley_skirt(cemetery)
	if cemetery and RenderingServer.get_current_rendering_method() == "forward_plus":
		_cemetery_mist = Air.bank(cemetery, Vector3(-19.7,-.95,-66.), Vector3(6.6,1.45,10.8), 0.)
		_cemetery_mist.name = "NightDescentGroundMist"
		_cemetery_mist.hide()
		_night_banks[_cemetery_mist.material as FogMaterial] = Vector2(0., .072)
		# A low bank at the eastern break in the valley, below and off the main trail.
		# It uses the existing froxel fog; nothing full-screen or collision-bearing is added.
		var valley := Air.bank(cemetery, Vector3(25., 1.9, -51.), Vector3(55., 15., 44.), 0.)
		valley.name = "EastValleyFootMist"
		_east_valley_mist = valley.material as FogMaterial
		_east_valley_mist.edge_fade = 1.65
		_east_valley_mist.albedo = Color(.67, .75, .86)
		_east_valley_mist.emission = Color(.082, .115, .158)
		# Three ground-hugging swales off both walking lines, not a camera blanket.
		var regions := [
			[Vector3(-29.0, -2.3, -95.0), Vector3(21.0, 5.0, 45.0)],
			[Vector3(14.5, -2.9, -104.0), Vector3(16.0, 5.6, 49.0)],
			[Vector3(-21.0, -5.0, -137.0), Vector3(35.0, 4.8, 24.0)],
		]
		for i in regions.size():
			var pocket := _weather_bank(cemetery, regions[i][0], regions[i][1], 0.0)
			pocket.name = "ForestFloorMist%d" % i
			var material := pocket.material as FogMaterial
			material.edge_fade = 1.82
			material.albedo = Color(.81, .84, .88)
			material.emission = Color(.012, .014, .016)
			_forest_floor_mist.append(material)
	for light in get_tree().get_nodes_in_group("day_window_lights"):
		_day_energy[light] = light.light_energy
	for light in get_tree().get_nodes_in_group("aperture_window_lights"):
		if light.name == "WestApertureKey":
			light.light_projector = Air.rose()
		_aperture_energy[light] = light.light_energy
	_bind_rectory_keys()
	GameState.state_changed.connect(_apply_phase)
	GameState.daylight_progress_changed.connect(_apply_phase)
	_apply_phase()


# The authored land and collision end at x = 34. Join that exact visual edge to a
# low outer slope so the roof view doesn't drop through an abrupt cut in the snow.
# This background-only mesh cannot change a trail, a physics hit or a story gate.
func _install_east_valley_skirt(cemetery: Node3D) -> void:
	const STRIPS := 22
	const SEGMENT_WIDTH := STRIPS + 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const FIRST_STATION := -46
	for d in range(FIRST_STATION, 87):
		var bank: float = cemetery.call(&"_terrain_bank", d, 34.0)
		var shoulder: Vector3 = cemetery.call(&"_terrain_vertex", d, 34.0, bank)
		var woodline: float = cemetery.call(&"_woodline", d)
		for column in SEGMENT_WIDTH:
			var t := float(column) / STRIPS
			var width := 112.0 * t
			var x := 34.0 + width
			var relief := sin(d * 0.095 + t * 9.0) * 3.2 + sin(d * 0.181 - t * 6.0) * 1.2
			var drop := 61.0 * pow(t, 1.42) - relief * smoothstep(0.0, 0.38, t)
			var tint := (Color.WHITE * (1.0 - bank * 0.34)).lerp(Color(0.59, 0.65, 0.74), smoothstep(0.05, 0.82, t))
			st.set_color(tint)
			st.set_uv(Vector2(x, d))
			st.set_uv2(Vector2(x - woodline, d - FIRST_STATION + 2))
			st.add_vertex(shoulder + Vector3(width, -drop, 0.0))
			if d > FIRST_STATION and column > 0:
				var i := (d - FIRST_STATION) * SEGMENT_WIDTH + column
				for index in [i - SEGMENT_WIDTH - 1, i - 1, i, i - SEGMENT_WIDTH - 1, i, i - SEGMENT_WIDTH]:
					st.add_index(index)
	st.generate_normals()
	var skirt := MeshInstance3D.new()
	skirt.name = "EastValleyTerrainSkirt"
	skirt.mesh = st.commit()
	skirt.material_override = VALLEY_SNOW
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	skirt.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	cemetery.add_child(skirt)


# Retain the already placed banks, native shape, density slider and lamp scattering.
# One shared 32³ tile on seven volumes; no screen layer, extra froxel pass or geometry.
func _weather_bank(parent: Node3D, at: Vector3, extent: Vector3, density: float) -> FogVolume:
	var bank := Air.bank(parent, at, extent, density)
	var medium := bank.material as FogMaterial
	medium.density_texture = PARISH_FOG_GRAIN
	medium.albedo = Color(.86, .885, .91)
	medium.emission = Color(.079, .085, .093) # Residual sky scatter in the sheltered sides, never a self-lit sheet.
	_drift_banks.append(bank)
	_bank_origins.append(at)
	return bank


func _process(delta: float) -> void:
	if not environment:
		return
	_weather_clock += delta
	if _weather_clock >= _next_drift and environment.volumetric_fog_enabled:
		_next_drift = _weather_clock + .12
		for i in _drift_banks.size():
			if not _drift_banks[i].visible or (_drift_banks[i].material as FogMaterial).density <= .00001:
				continue
			var f := _weather_clock * (.055 + i * .002) + float(i) * 1.9
			_drift_banks[i].position = _bank_origins[i] + Vector3(.68*sin(f), .065*sin(f*.78), .27*cos(f*.84))
	if not is_instance_valid(_sauna):
		_sauna = get_node_or_null("../../Двор/Баня") as Node3D
	var camera := get_viewport().get_camera_3d()
	var inside := is_instance_valid(camera) and is_instance_valid(_sauna) and SAUNA_INTERIOR.has_point(_sauna.to_local(camera.global_position))
	_update_room_ambient(camera, inside, delta)
	_update_aaa_local_reflection(camera, delta)
	if inside == _sauna_height_fog_bypassed:
		return
	if inside:
		_outside_height_fog = environment.fog_height_density
		environment.fog_height_density = 0.0
	else:
		environment.fog_height_density = _outside_height_fog
	_sauna_height_fog_bypassed = inside


# Physical footprints of the three joined shells. Unlike distance to an inset
# room bound, they include the east connecting hall, and give solid façades
# no lens-sized halo of interior fog when the player walks alongside them.
static func _outside_weather_mix(eye: Vector3) -> float:
	var in_nave := absf(eye.x) <= 6.0 and absf(eye.z) <= 12.0 and eye.y >= -.18 and eye.y <= 6.0
	var in_organ := eye.x >= -10.0 and eye.x <= -6.0 and absf(eye.z) <= 3.0 and eye.y >= -.18 and eye.y <= 5.85
	var in_wing := eye.x >= 6.0 and eye.x <= 15.0 and eye.z >= -9.0 and eye.z <= 3.0 and eye.y >= -.18 and eye.y <= 3.45
	var side := 0.0 if in_nave or in_organ or in_wing else 1.0
	if eye.y < -.18 or eye.y > 3.35:
		return side
	# MainDoor (0,0,12) and EastExitDoor (7.5,0,3) both open toward +Z.
	# Side falloff is across the jambs only. The same gradual air gradient
	# is sampled in either direction and the heights never include the roof.
	var x := absf(eye.x)
	var z := eye.z - 12.
	if x < 2.45 and z > -1.1 and z < 1.9:
		return lerpf(side,smoothstep(-1.1,1.9,z),1.-smoothstep(1.63,2.45,x))
	x = absf(eye.x-7.5)
	z = eye.z - 3.
	if x < 1.07 and z > -.68 and z < 1.55:
		return lerpf(side,smoothstep(-.68,1.55,z),1.-smoothstep(.59,1.07,x))
	return side


## Read-only camera metering context; reuse the very same doorway/sauna mix
## as authored lighting rather than maintaining a second set of room bounds.
func get_camera_outdoor_mix() -> float:
	return _camera_outdoor_mix


func _update_room_ambient(camera: Camera3D, bath: bool, delta: float) -> void:
	if not is_instance_valid(camera):
		return
	# Grade exterior skylight, not camera exposure. Use a doorway transition
	# instead of washing out the yard with the good authored indoor fill.
	var eye := camera.global_position
	var outside := 0.0 if bath else _outside_weather_mix(eye)
	_camera_outdoor_mix = outside
	if GameState.day == 0:
		# The sequence intentionally lights the nave on entry, then unlocks an
		# exterior round trip. Leave all its candles and cue timings untouched.
		if GameState.has_entered_church:
			var response := 1.0-exp(-delta*3.0)
			var intro_fill := lerpf(.32, .073, outside)
			var intro_air := Color(.17,.13,.10).lerp(Color(.38,.395,.424), outside)
			var intro_air_gain := lerpf(1.0, .22, outside)
			if absf(environment.ambient_light_energy-intro_fill)>.0001:
				environment.ambient_light_energy = lerpf(environment.ambient_light_energy, intro_fill, response)
			if not environment.fog_light_color.is_equal_approx(intro_air):
				environment.fog_light_color = environment.fog_light_color.lerp(intro_air, response)
			if absf(environment.fog_light_energy-intro_air_gain)>.0001:
				environment.fog_light_energy = lerpf(environment.fog_light_energy, intro_air_gain, response)
		return
	var phase := int(GameState.phase)
	var finale := GameState.day == 3 and phase == GameState.Phase.NIGHT
	var target := 1.0
	if not finale and _street_air.y > 0.0:
		var glass := lerpf(_glass_levels.y,_glass_levels.x,outside)
		if not is_equal_approx(glass,_last_glass):
			GLASS.set_shader_parameter(&"radiance",glass)
			_last_glass = glass
		var air := _room_air.lerp(_street_air,outside)
		var tint := _room_tint.lerp(_street_tint,outside)
		var vol_tint := _room_vol_tint.lerp(_street_vol_tint,outside)
		if not environment.fog_light_color.is_equal_approx(tint): environment.fog_light_color = tint
		if not environment.volumetric_fog_albedo.is_equal_approx(vol_tint): environment.volumetric_fog_albedo = vol_tint
		if not is_equal_approx(environment.fog_light_energy,air.x): environment.fog_light_energy = air.x
		if not is_equal_approx(environment.fog_density,air.y): environment.fog_density = air.y
		if not is_equal_approx(environment.volumetric_fog_density,air.z): environment.volumetric_fog_density = air.z
	if is_instance_valid(camera) and phase != GameState.Phase.DAY and not finale:
		var sheltered := outside < .5
		if bath:
			target = 0.84 if phase == GameState.Phase.NIGHT else 0.94
		elif sheltered:
			target = 0.68 if phase == GameState.Phase.NIGHT else 0.86
	_room_ambient = move_toward(_room_ambient, target, delta * 1.8)
	var outside_scale: float = OUTDOOR_SKYLIGHT[phase]
	var fill := _phase_ambient * _room_ambient * lerpf(1.0, outside_scale, outside)
	if not is_equal_approx(environment.ambient_light_energy, fill):
		environment.ambient_light_energy = fill


func snap_to_phase() -> void:
	_last = Vector4i(-1,-1,-1,-1)
	_apply_phase()


func _apply_phase() -> void:
	# После входа вступлением управляет Day0Sequence.
	if not environment or (GameState.day == 0 and GameState.has_entered_church):
		return
	var phase := int(GameState.phase)
	var progress := GameState.daylight_progress() if phase == GameState.Phase.DAY and GameState.day > 0 else 1.
	var key := Vector4i(GameState.day, phase, GameState.temptation, roundi(progress * 10000.))
	var overcast: bool = GameState.day == 2 and phase == GameState.Phase.DAY and GameState.day2_stage < GameState.Day2Stage.DUTIES
	if key == _last and overcast == _last_overcast:
		return
	var instant := _last.x < 0 or GameState.day == 0
	_last = key
	_last_overcast = overcast
	if _fade:
		_fade.kill()
	_fade = null if instant else create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var p := _profile(3 if GameState.is_gate_open() else phase, progress)
	if overcast:
		# Same calibrated sky and doorway pools, with a softened cold key
		# for the grey morning. Completing breakfast releases this small look.
		p.cloud = .87
		p.top = Color(.27,.34,.43)
		p.horizon = Color(.64,.67,.71)
		p.sun_color = Color(.78,.84,.92)
		p.sun *= .57
		p.sun_disc = 3.15
		p.sun_blur = 2.12
		p.glass = Color(.68,.76,.86)
	var finale := GameState.day == 3 and phase == GameState.Phase.NIGHT
	# Only calibrated, normal world phases. The held gate look, Day 0,
	# authored finale and the separate Dream scenes keep their own grade.
	var keep_neutral := GameState.day == 0 or finale or GameState.is_gate_open()
	var ordinary_night := not keep_neutral and phase == GameState.Phase.NIGHT
	var grade := 0.0
	if not keep_neutral:
		if phase == GameState.Phase.DAY:
			grade = day_lut_weight * (1.0 - progress)
		elif phase == GameState.Phase.NIGHT:
			grade = -night_lut_weight
	_world_lut.retarget(self, environment, grade, transition_seconds, instant or keep_neutral)
	var day_air := 1.0 - progress if not keep_neutral and phase == GameState.Phase.DAY else 0.0
	_refresh_aaa_environment()
	_apply_sky(p, finale, day_air, ordinary_night)
	if is_instance_valid(_east_valley_mist):
		var valley_density := 0.0 if keep_neutral else (0.020 if ordinary_night else lerpf(0.030, 0.082, day_air))
		_blend(_east_valley_mist, ^"density", valley_density)
	var floor_density := 0.0 if keep_neutral else (0.042 if ordinary_night else lerpf(0.035, 0.050, day_air))
	for material in _forest_floor_mist:
		_blend(material, ^"density", floor_density)
	for mist: FogMaterial in _night_banks:
		var density: Vector2 = _night_banks[mist]
		_blend(mist, ^"density", density.y if ordinary_night else density.x)
	if is_instance_valid(_cemetery_mist):
		# Keep the commissioned 8-second fade when departing night as well.
		# A zero-density volume can go dormant, but not before its last nonzero frame.
		if ordinary_night:
			_cemetery_mist.show()
		elif _fade and _cemetery_mist.visible:
			_fade.tween_callback(_sleep_cemetery_fog).set_delay(transition_seconds)
		else:
			_cemetery_mist.hide()
	# House lights gain presence at twilight by shaping actual pools on the
	# snow, not by lifting the yard's exposure. Keep scripted looks intact.
	var power := 0.0
	if not finale and not GameState.is_gate_open():
		# The artificial courtyard strings switch on at dusk rather than
		# lighting the daylight snow; the phase tween keeps the switch gentle.
		power = 0.0 if phase == GameState.Phase.DAY else (.88 if phase == GameState.Phase.EVENING else 1.0)
	_blend(_strings.glass, ^"emission_energy_multiplier", power * 2.15)
	for pool in _strings.pools:
		_window(pool, power * (.62 if ordinary_night else .53))
	_apply_rectory_keys(phase, progress, finale)
	_apply_local_route_lighting(progress, finale, ordinary_night)
	var tint: Color = p.glass
	if phase == GameState.Phase.DAY:
		tint = tint.lerp(Color(0.95, 0.35, 0.35), clampf(GameState.temptation * 0.18, 0.0, 0.6) * (1. - progress))
	_blend(GLASS, ^"shader_parameter/tint", tint)
	if keep_neutral or Engine.is_editor_hint():
		_blend(GLASS, ^"shader_parameter/radiance", p.radiance)
		_last_glass = -1.
	else:
		var nave_radiance := 1.35 if phase == GameState.Phase.NIGHT else lerpf(2.85,1.95,day_air)
		_blend(self,^"_glass_levels",Vector2(p.radiance,nave_radiance))
	var blood := 1.0 if phase == GameState.Phase.NIGHT and GameState.day > 0 else clampf(GameState.temptation * 0.25, 0, 1)
	for light in get_tree().get_nodes_in_group("blood_window_lights"):
		_window(light, 0.0 if finale else .78 * blood)
	for light in _day_energy:
		var weight := 1.0
		if GameState.day > 0 and light.name == &"ApseDayLight" and light is OmniLight3D:
			# Weak real window bounce, not a second broad apse wash. The two
			# shadowed aperture keys remain the main directional daylight.
			weight = 0.52
			(light as OmniLight3D).omni_range = 3.9
		_window(light, _day_energy[light] * (1. - progress) * weight * (.72 if overcast else 1.))
	# The real opening still transmits faint cool sky at sunset; it never
	# competes with the authored red glass phase or Day 0 candle choreography.
	for light in _aperture_energy:
		_window(light, _aperture_energy[light] * _aperture_factor(GameState.day, phase, progress) * (.60 if overcast else 1.))


func _sleep_cemetery_fog() -> void:
	if is_instance_valid(_cemetery_mist) and (_cemetery_mist.material as FogMaterial).density < .00001:
		_cemetery_mist.hide()


# Light profiles shared by runtime and StageKit editor preview. Positions and
# targets remain in the physical rectory's local coordinates.
const RECTORY_WINDOW_KEYS := [
	["Кухня/Обстановка/Window/SkyBounce", Vector3(14.68,1.86,.0), Vector3(12.55,1.03,-.62), .94, .24, .04],
	["Спальня/Рассеяние от окна", Vector3(12.,1.89,-8.68), Vector3(12.36,1.04,-6.50), 1.02, .26, .045],
]


func _bind_rectory_keys() -> void:
	# These positions are just inside the actual glass planes, not centre-room.
	# The shaft reads the installed key transform, so optical axis and bloom stay put.
	var wing := get_node_or_null("../../Жилое крыло") as Node3D
	if wing == null:
		return
	for entry: Array in RECTORY_WINDOW_KEYS:
		var key := wing.get_node_or_null(entry[0]) as SpotLight3D
		if key == null:
			continue
		key.global_position = wing.to_global(entry[1])
		key.look_at(wing.to_global(entry[2]))
		key.light_volumetric_fog_energy = 0.0
		_rectory_keys[key] = entry.slice(3)
		# Store the unobstructed sky separately from the curtain transmission.
		# Phase tweens and the curtain animation may then run together safely.
		key.set_meta(&"window_phase_energy", float(entry[3]))
	# Day 0 can be restored after the authored intro already took ownership.
	# Initialize only these non-cinematic residential windows in that case.
	if GameState.day == 0 and GameState.has_entered_church:
		_apply_rectory_keys(GameState.phase, 1., false)
	# Align the separate fixture to the visible glass front, so code using
	# the existing lamp (ladder/cross) keeps control of the same node/energy.
	var cabin := get_node_or_null("../../Двор/Сруб") as Node3D
	if cabin:
		var emitter := cabin.get_node_or_null("Фонарь") as OmniLight3D
		var fixture := cabin.get_node_or_null("Крыльцо/Корпус фонаря") as Node3D
		if emitter and fixture:
			emitter.global_position = fixture.to_global(Vector3(0.,.10,.14))
			emitter.omni_range = 6.7
			emitter.omni_attenuation = 1.48
			emitter.light_size = .12


func _rectory_phase_amount(profile: Array, phase: int, progress: float) -> float:
	return lerpf(1.,profile[1],progress) if phase == GameState.Phase.DAY else (profile[1] if phase == GameState.Phase.EVENING else profile[2])


func _apply_rectory_keys(phase: int, progress: float, finale: bool) -> void:
	# These are ordinary exterior sky contributions, not the Day 0/finale
	# choreography. Even staged/overcast sky cannot become a daylight beam.
	for key: SpotLight3D in _rectory_keys:
		var profile: Array = _rectory_keys[key]
		var amount := _rectory_phase_amount(profile,phase,progress)
		var target := 0.0 if finale else float(profile[0]) * amount * (.78 if _last_overcast else 1.0)
		if _fade:
			_fade.tween_method(_set_rectory_energy.bind(key),float(key.get_meta(&"window_phase_energy",key.light_energy)),target,transition_seconds)
		else:
			_set_rectory_energy(target,key)


func _set_rectory_energy(value: float, light: SpotLight3D) -> void:
	if not is_instance_valid(light):
		return
	light.set_meta(&"window_phase_energy",value)
	light.light_energy = value*float(light.get_meta(&"window_curtain_transmission",1.0))
	light.visible = light.light_energy > .0001


func _aperture_factor(day: int, phase: int, progress: float) -> float:
	if day <= 0 or phase == GameState.Phase.NIGHT:
		return 0.
	if phase == GameState.Phase.EVENING:
		return .38
	return lerpf(1., .38, progress)


func _apply_local_route_lighting(progress: float, finale: bool, ordinary_night: bool) -> void:
	var bath_bounce := get_node_or_null("../../Двор/Сруб/Отражение неба на ступенях") as Light3D
	var grave_glow := get_node_or_null("../../Двор/Отблеск могильной свечи") as Light3D
	# These are small local sources. Never alter the authored cabin beacon,
	# window apparition or the finale's separate approach lighting.
	var route_lights := not finale and GameState.day != 0
	if bath_bounce is SpotLight3D:
		# Pale sky reflected off the snow, grazing the porch logs. The
		# previous 34-degree key ended mid-stair and read as a hard dark wedge.
		var bounce := bath_bounce as SpotLight3D
		bounce.spot_angle = 59.0
		bounce.spot_angle_attenuation = 1.80
		bounce.spot_range = 4.9
		bounce.light_color = Color(.78,.82,.86)
		_window(bounce, lerpf(.13,.25,progress) if route_lights else 0.0)
	if grave_glow:
		_window(grave_glow, lerpf(.055,.21 if ordinary_night else .18,progress) if route_lights else 0.0)


func _window(light: Light3D, energy: float) -> void:
	PhaseLight.retarget(light, energy, _fade, transition_seconds)


func _blend(target: Object, property: NodePath, value: Variant) -> void:
	if _fade:
		_fade.tween_property(target, property, value, transition_seconds)
	else:
		target.set_indexed(property, value)


func _profile(phase: int, progress: float) -> Dictionary:
	if phase != GameState.Phase.DAY:
		return PROFILES[phase]
	var result: Dictionary = PROFILES[phase].duplicate()
	for field in result:
		result[field] = lerp(result[field], PROFILES[GameState.Phase.EVENING][field], progress)
	return result


func _apply_sky(p: Dictionary, finale: bool, day_air: float, moon := false) -> void:
	_blend(environment, ^"ambient_light_color", p.ambient_tint)
	var fill: float = 0.08 if finale else p.ambient
	if Engine.is_editor_hint() or GameState.day == 0:
		_blend(environment, ^"ambient_light_energy", fill)
	else:
		_blend(self, ^"_phase_ambient", fill)
	# Built-in distance fog affects all distant surfaces, not just the mountain material.
	var fog: Color = p.fog
	# Trim distant scatter only; keep local lights, indoor fill and fog coverage.
	var tune_distance := not finale and GameState.day > 0
	if tune_distance:
		fog = fog.darkened(0.06)
	var sky_mix := lerpf(_authored_fog_sky_mix, minf(_authored_fog_sky_mix, DAY_FOG_MAX_SKY_MIX), day_air)
	_blend(environment, ^"fog_aerial_perspective", sky_mix)
	var white_mix := .74 if finale or GameState.day == 0 else lerpf(.83, .67, day_air)
	var tint := fog.lerp(fog * DAY_FOG_FILTER, day_air)
	var vol_tint := (p.fog as Color).lerp(Color.WHITE, white_mix)
	var scatter: float = .21 if finale else p.scatter
	var density: float = .045 if finale else p.density
	var volume: float = .0075 if finale else p.vol_density
	if Engine.is_editor_hint() or GameState.day == 0 or finale:
		_blend(environment,^"fog_light_color",tint)
		_blend(environment,^"fog_light_energy",scatter)
		_blend(environment,^"fog_density",density)
		_blend(environment,^"volumetric_fog_density",volume)
		_blend(environment,^"volumetric_fog_albedo",vol_tint)
	else:
		var night := GameState.phase == GameState.Phase.NIGHT
		# Measured pre-pass interior values, at the same camera exposure.
		var old_air := Vector3(1.,.037,.007) if night else Vector3(1.,.034,.006).lerp(Vector3(1.,.028,.0048),day_air)
		var old_tint := Color(.1363,.1767,.2397) if night else Color(.2021,.2115,.282).lerp(Color(.2516,.3152,.4277),day_air)
		var old_vol := Color(.4699,.4966,.5381) if night else Color(.5133,.5195,.566).lerp(Color(.5608,.6112,.676),day_air)
		_blend(self,^"_street_air",Vector3(scatter,density,volume))
		_blend(self,^"_room_air",old_air)
		_blend(self,^"_street_tint",tint)
		_blend(self,^"_room_tint",old_tint)
		_blend(self,^"_street_vol_tint",vol_tint)
		_blend(self,^"_room_vol_tint",old_vol)
	_blend(environment, ^"volumetric_fog_ambient_inject", lerpf(.32, .19, day_air))
	var mountain_ring := get_node_or_null("../Дальний план/MountainRing360") as MeshInstance3D
	if mountain_ring and mountain_ring.material_override is StandardMaterial3D:
		var mountain_tint: Color = Color(.64,.75,.90) if finale else p.mountain_tint
		_blend(mountain_ring.material_override, ^"albedo_color", mountain_tint.darkened(0.055) if tune_distance else mountain_tint)
	if environment.sky and environment.sky.sky_material is ShaderMaterial:
		var sky := environment.sky.sky_material
		_blend(sky, ^"shader_parameter/zenith", p.top)
		var horizon: Color = p.horizon
		_blend(sky, ^"shader_parameter/horizon", horizon.lerp(horizon * DAY_HORIZON_FILTER, day_air * 0.65))
		_blend(sky, ^"shader_parameter/nadir", p.bottom)
		_blend(sky, ^"shader_parameter/cloud_weight", p.cloud)
		_blend(sky, ^"shader_parameter/horizon_blush", p.blush)
	var key_rotation := Vector3(-.17 - p.sun*.26, .94 + p.sun*.19, 0.0)
	if moon:
		key_rotation = Basis.looking_at(-MOON_FROM, Vector3.UP).get_euler()
	if not Engine.is_editor_hint():
		_aaa_sky_key = (Basis.from_euler(key_rotation) * Vector3.BACK).normalized()
		_aaa_sky_color = p.sun_color
		_aaa_sky_radiance = clampf(1.15 + float(p.sun) * 1.65, 0.0, 3.0)
		if _aaa_profile_active and environment.sky and environment.sky.sky_material is ShaderMaterial:
			var ibl_sky := environment.sky.sky_material as ShaderMaterial
			_blend(ibl_sky, ^"shader_parameter/ibl_key_direction", _aaa_sky_key)
			_blend(ibl_sky, ^"shader_parameter/ibl_key_color", _aaa_sky_color)
			_blend(ibl_sky, ^"shader_parameter/ibl_key_radiance", _aaa_sky_radiance)
	_blend(yard_light, ^"rotation", key_rotation)
	_blend(yard_light, ^"light_color", p.sun_color)
	_blend(yard_light, ^"light_energy", 0.07 if finale else p.sun)
	# Soften long facade shadows on snow without touching the bath beacon,
	# silhouette or scene exposure. Keep the wide-angle filter off in daylight.
	_blend(yard_light, ^"light_angular_distance", p.sun_disc)
	_blend(yard_light, ^"shadow_blur", p.sun_blur)


# GraphicsPresentation calls this group API. Original/Low opt out; Balanced/
# High may use the modernized world lighting. No story or dream source changes.
func set_aaa_lighting_enabled(enabled: bool) -> void:
	_aaa_lighting_enabled = enabled
	_refresh_aaa_environment()


func _refresh_aaa_environment() -> void:
	if Engine.is_editor_hint() or not environment or _aaa_environment_baseline.is_empty():
		return
	var finale := GameState.day == 3 and GameState.phase == GameState.Phase.NIGHT
	var active := _aaa_lighting_enabled and GameState.day > 0 and not finale and not GameState.is_gate_open() and RenderingServer.get_current_rendering_method() == "forward_plus"
	if active == _aaa_profile_active:
		return
	_aaa_profile_active = active
	for property in AAA_CONTACT_SETTINGS:
		environment.set(property, AAA_CONTACT_SETTINGS[property] if active else _aaa_environment_baseline[property])
	if environment.sky and environment.sky.sky_material is ShaderMaterial:
		var sky := environment.sky.sky_material as ShaderMaterial
		# Separate enable uniform stays off even if a previous phase tween is
		# still writing the key's direction/strength during a quality switch.
		sky.set_shader_parameter(&"ibl_mix", 1.0 if active else 0.0)
		if active:
			sky.set_shader_parameter(&"ibl_key_direction", _aaa_sky_key)
			sky.set_shader_parameter(&"ibl_key_color", _aaa_sky_color)
			sky.set_shader_parameter(&"ibl_key_radiance", _aaa_sky_radiance)
	if not active:
		_drop_aaa_local_probe()
		_aaa_room_candidate = -1
		_aaa_room_dwell = 0.0


func _drop_aaa_local_probe() -> void:
	if is_instance_valid(_aaa_probe):
		_aaa_probe.hide()
		_aaa_probe.queue_free()
	_aaa_probe = null
	_aaa_probe_room = -1
	_aaa_probe_phase = Vector3i(-1, -1, -1)
	_aaa_probe_capture_wait = 0.0


func _update_aaa_local_reflection(camera: Camera3D, delta: float) -> void:
	if not _aaa_profile_active:
		return
	var room := -1
	if is_instance_valid(camera):
		for i in AAA_REFLECTION_ROOMS.size():
			if AAA_REFLECTION_ROOMS[i].has_point(camera.global_position):
				room = i
				break
	if room != _aaa_room_candidate:
		_aaa_room_candidate = room
		_aaa_room_dwell = 0.0
	# Refresh after a phase change or the midpoint of the daylight progression,
	# rather than re-rendering six probe faces for every small light tween.
	var day_half := 0
	if GameState.phase == GameState.Phase.DAY and GameState.daylight_progress() >= 0.5:
		day_half = 1
	var phase_key := Vector3i(GameState.day, int(GameState.phase), day_half)
	if is_instance_valid(_aaa_probe) and (_aaa_probe_room != room or _aaa_probe_phase != phase_key):
		# Retire the existing reflection without a sudden pop at room boundaries.
		# A new probe is never rendered while the previous one is active.
		_aaa_probe.intensity = move_toward(_aaa_probe.intensity, 0.0, delta * 0.85)
		if _aaa_probe.intensity <= 0.0:
			_drop_aaa_local_probe()
			_aaa_room_dwell = 0.0
		return
	if room < 0:
		return
	if not is_instance_valid(_aaa_probe):
		_aaa_room_dwell += delta
		if _aaa_room_dwell < 0.65 or (_fade and _fade.is_running()):
			return
		var bounds: AABB = AAA_REFLECTION_ROOMS[room]
		var probe := ReflectionProbe.new()
		probe.name = "AAAInteriorReflection"
		probe.add_to_group(&"aaa_local_reflection_probe")
		probe.position = bounds.get_center()
		probe.size = bounds.size
		probe.max_distance = maxf(7.0, bounds.size.length() * 0.5)
		probe.box_projection = true
		probe.interior = true
		probe.blend_distance = 1.1
		probe.cull_mask = 1
		probe.reflection_mask = 1
		probe.enable_shadows = false
		probe.update_mode = ReflectionProbe.UPDATE_ONCE
		probe.mesh_lod_threshold = 2.0
		probe.intensity = 0.0
		# Match the current world fill; do not inject a second ambient source.
		probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
		probe.ambient_color = environment.ambient_light_color
		probe.ambient_color_energy = environment.ambient_light_energy
		_aaa_probe = probe
		_aaa_probe_room = room
		_aaa_probe_phase = phase_key
		_aaa_probe_capture_wait = 0.30
		add_child(probe)
		return
	if _aaa_probe.ambient_color != environment.ambient_light_color:
		_aaa_probe.ambient_color = environment.ambient_light_color
	if not is_equal_approx(_aaa_probe.ambient_color_energy, environment.ambient_light_energy):
		_aaa_probe.ambient_color_energy = environment.ambient_light_energy
	# UPDATE_ONCE captures over six frames. Give it time and fade in the
	# reflection contribution; the original phase lighting is uninterrupted.
	_aaa_probe_capture_wait = maxf(0.0, _aaa_probe_capture_wait - delta)
	if _aaa_probe_capture_wait == 0.0 and _aaa_probe.intensity < AAA_PROBE_INTENSITY:
		_aaa_probe.intensity = move_toward(_aaa_probe.intensity, AAA_PROBE_INTENSITY, delta * 0.55)


# Временные правки снимаются StageDirector перед сохранением сцены.
var _original_env: Environment
var _original_lights: Dictionary = {}
var _original_sun_shadow := Vector2.ZERO
var _original_sun_color := Color.WHITE
var _has_sun_preview := false


func _preview_light(light: Light3D, energy: float) -> void:
	if not light:
		return
	if not _original_lights.has(light):
		_original_lights[light] = [light.light_energy, light.visible]
	light.visible = true
	light.light_energy = energy


func _restore_preview() -> void:
	if _original_env:
		environment = _original_env
		_original_env = null
	for light in _original_lights:
		if is_instance_valid(light):
			light.light_energy = _original_lights[light][0]
			light.visible = _original_lights[light][1]
	if _has_sun_preview and is_instance_valid(yard_light):
		yard_light.light_angular_distance = _original_sun_shadow.x
		yard_light.shadow_blur = _original_sun_shadow.y
		yard_light.rotation = _original_rotation
		yard_light.light_color = _original_sun_color
	_has_sun_preview = false
	_original_lights.clear()


func on_stage_preview(snap: Dictionary, active: bool) -> void:
	if not Engine.is_editor_hint():
		return
	_restore_preview()
	var phase := int(snap.get("phase", -1))
	if not active or phase < 0 or not environment or not yard_light:
		return
	var day := int(snap.day)
	var finale := day == 3 and phase == 2
	_original_env = environment
	environment = environment.duplicate(true)
	_original_sun_shadow = Vector2(yard_light.light_angular_distance, yard_light.shadow_blur)
	_original_rotation = yard_light.rotation
	_original_sun_color = yard_light.light_color
	_has_sun_preview = true
	_preview_light(yard_light, yard_light.light_energy)
	var tasks: Dictionary = snap.get("tasks", {})
	var progress := 0.
	if phase == GameState.Phase.DAY and day > 0:
		var keys := StageKit.day_task_keys(day)
		for id in keys:
			if tasks.get(id, false):
				progress += 1. / keys.size()
	var day_air := 1.0 - progress if day > 0 and phase == GameState.Phase.DAY else 0.0
	_apply_sky(_profile(phase, progress), finale, day_air, day > 0 and phase == GameState.Phase.NIGHT and not finale)
	var lighting := get_node_or_null("%Здание/Lighting")
	if not lighting:
		return
	for key in DayFlow.LIGHT_NAMES:
		var lamp := lighting.get_node_or_null(key) as Light3D
		if lamp:
			if day == 0 and key in DayFlow.EXTERIOR_LIGHT_NAMES:
				continue
			var factor := DayFlow.practical_phase_factor(key, phase, progress) if day > 0 else float(DayFlow.PHASE_LIGHT_FACTOR[phase])
			if day == 0:
				factor = lerpf(factor, DayFlow.PHASE_LIGHT_FACTOR[1], progress)
			_preview_light(lamp, 0.0 if finale and key not in DayFlow.EXTERIOR_LIGHT_NAMES else lamp.light_energy * factor)
	for lamp in lighting.find_children("*", "Light3D", true, false):
		if lamp.is_in_group("day_window_lights"):
			_preview_light(lamp, lamp.light_energy * (1. - progress) if phase == 0 else 0.0)
		elif lamp.is_in_group("aperture_window_lights"):
			_preview_light(lamp, lamp.light_energy * _aperture_factor(day, phase, progress))
		elif lamp.is_in_group("blood_window_lights"):
			_preview_light(lamp, 1.45 if phase == 2 and day > 0 and not finale else 0.0)
	var wing := get_node_or_null("../../Жилое крыло")
	if wing:
		for entry: Array in RECTORY_WINDOW_KEYS:
			var window_key := wing.get_node_or_null(entry[0]) as SpotLight3D
			if window_key:
				var window_amount := _rectory_phase_amount(entry.slice(3),phase,1. if day==0 else progress)
				# StageKit cannot encode Day2 morning weather or curtain choices;
				# preview the clear/uncurtained phase, as authored by this profile.
				_preview_light(window_key,0. if finale else float(entry[3])*window_amount)
	_preview_light(get_node_or_null("%Общий свет и звук/BedroomLamp"), DayFlow.BEDROOM_LAMP_ENERGY if phase == 2 else 0.0)
	_preview_light(get_node_or_null("%Общий свет и звук/DoorColdLight"), [.65 * progress, 0.65, 0.18][phase])
	_preview_light(get_node_or_null("%Свет свечей"), 1.12 if phase == 1 else 0.0)
