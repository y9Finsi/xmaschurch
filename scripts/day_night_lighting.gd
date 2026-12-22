@tool
extends WorldEnvironment

const PhaseLight := preload("res://scripts/phase_light.gd")
const DayFlow := preload("res://scripts/day_flow.gd")
const WorldLut := preload("res://scripts/church_world_lut.gd")
const GLASS: ShaderMaterial = preload("res://assets/materials/chapel_glass.tres")
# Cold bounced skylight, a lower warm horizon only at blue hour, and
# stage-authored amber lights left free to define near-field contrast.
const PROFILES := [
	{ "ambient": .27, "ambient_tint": Color(.51,.61,.76), "fog": Color(.39,.46,.55), "density": .028, "vol_density": .0048,
	  "top": Color(.14,.25,.42), "horizon": Color(.77,.70,.63), "bottom": Color(.16,.20,.255),
	  "cloud": .46, "blush": .0, "sun_color": Color(1.0,.84,.67), "mountain_tint": Color(.76,.80,.88),
	  "sun": 1.06, "sun_disc": .0, "sun_blur": 1.75, "glass": Color(.75,.85,1.0), "radiance": 1.95 },
	{ "ambient": .17, "ambient_tint": Color(.335,.38,.47), "fog": Color(.215,.225,.30), "density": .034, "vol_density": .0060,
	  "top": Color(.069,.081,.195), "horizon": Color(.48,.343,.39), "bottom": Color(.074,.084,.13),
	  "cloud": .66, "blush": .96, "sun_color": Color(1.0,.63,.43), "mountain_tint": Color(.52,.47,.58),
	  "sun": .44, "sun_disc": 1.20, "sun_blur": 1.0, "glass": Color(1.0,.78,.48), "radiance": 2.85 },
	{ "ambient": .085, "ambient_tint": Color(.31,.36,.47), "fog": Color(.145,.188,.255), "density": .037, "vol_density": .0070,
	  "top": Color(.038,.056,.102), "horizon": Color(.18,.265,.36), "bottom": Color(.029,.04,.065),
	  "cloud": .81, "blush": .0, "sun_color": Color(.655,.76,.94), "mountain_tint": Color(.28,.35,.46),
	  "sun": .21, "sun_disc": 1.20, "sun_blur": 1.0, "glass": Color(1.0,.06,.06), "radiance": 1.35 },
	{ "ambient": .32, "ambient_tint": Color(.49,.555,.675), "fog": Color(.128,.163,.224), "density": .049, "vol_density": .0075,
	  "top": Color(.057,.077,.118), "horizon": Color(.174,.205,.267), "bottom": Color(.058,.073,.10),
	  "cloud": .72, "blush": .0, "sun_color": Color(.70,.80,.96), "mountain_tint": Color(.24,.30,.40),
	  "sun": .25, "sun_disc": 1.20, "sun_blur": 1.0, "glass": Color(1.0,.78,.48), "radiance": 2.85 },
]

@export_range(1.0, 30.0) var transition_seconds := 8.0
## Multiplier of deliberately weak max Bodycam (.20) and Gloom (.08) grades.
@export_range(0.0, 1.0, 0.125) var day_lut_weight := 1.0
@export_range(0.0, 1.0, 0.125) var night_lut_weight := 1.0
var _world_lut := WorldLut.new()
@onready var yard_light: DirectionalLight3D = $"%Солнце"
var _last := Vector4i(-1, -1, -1, -1)
var _last_overcast := false
var _fade: Tween
var _day_energy := {}
const Air := preload("res://scripts/winter_air.gd")
const ParishLights := preload("res://scripts/parish_lights.gd")
var _strings: ParishLights
var _original_rotation := Vector3.ZERO
var _aperture_energy := {}
var _rectory_keys: Dictionary = {}


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_strings = ParishLights.new()
	add_child(_strings)
	Air.bank(_strings, Vector3(-13,.4,19), Vector3(14,2.9,24), .115)
	Air.bank(_strings, Vector3(16,.1,23), Vector3(25,3.4,12), .14)
	Air.bank(_strings, Vector3(-16,.65,-11), Vector3(15,3.7,26), .13)
	Air.bank(_strings, Vector3(8,.3,-26), Vector3(27,3.3,11), .14)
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
	var grade := 0.0
	if not keep_neutral:
		if phase == GameState.Phase.DAY:
			grade = day_lut_weight * (1.0 - progress)
		elif phase == GameState.Phase.NIGHT:
			grade = -night_lut_weight
	_world_lut.retarget(self, environment, grade, transition_seconds, instant or keep_neutral)
	_apply_sky(p, finale)
	# House lights gain presence at twilight by shaping actual pools on the
	# snow, not by lifting the yard's exposure. Keep scripted looks intact.
	var power := 0.0
	if not finale and not GameState.is_gate_open():
		power = lerpf(.06,.76,progress) if phase == GameState.Phase.DAY else (.88 if phase == GameState.Phase.EVENING else 1.0)
	_blend(_strings.glass, ^"emission_energy_multiplier", power * 3.1)
	for pool in _strings.pools:
		_window(pool, power * .79)
	_apply_rectory_keys(phase, progress, finale)
	_apply_local_route_lighting(progress, finale)
	var tint: Color = p.glass
	if phase == GameState.Phase.DAY:
		tint = tint.lerp(Color(0.95, 0.35, 0.35), clampf(GameState.temptation * 0.18, 0.0, 0.6) * (1. - progress))
	_blend(GLASS, ^"shader_parameter/tint", tint)
	_blend(GLASS, ^"shader_parameter/radiance", p.radiance)
	var blood := 1.0 if phase == GameState.Phase.NIGHT and GameState.day > 0 else clampf(GameState.temptation * 0.25, 0, 1)
	for light in get_tree().get_nodes_in_group("blood_window_lights"):
		_window(light, 0.0 if finale else .78 * blood)
	for light in _day_energy:
		_window(light, _day_energy[light] * (1. - progress))
	# The real opening still transmits faint cool sky at sunset; it never
	# competes with the authored red glass phase or Day 0 candle choreography.
	for light in _aperture_energy:
		_window(light, _aperture_energy[light] * _aperture_factor(GameState.day, phase, progress))


func _bind_rectory_keys() -> void:
	# These positions are just inside the actual glass planes, not centre-room.
	# The shaft reads the installed key transform, so optical axis and bloom stay put.
	var wing := get_node_or_null("../../Жилое крыло") as Node3D
	if wing == null:
		return
	for entry: Array in [
		["Кухня/Обстановка/Window/SkyBounce", Vector3(14.68,1.86,.0), Vector3(12.28,.94,-1.09), 2.12, .29, .16],
		["Спальня/Рассеяние от окна", Vector3(12.,1.89,-8.68), Vector3(12.78,1.00,-6.08), 2.65, .35, .25],
	]:
		var key := wing.get_node_or_null(entry[0]) as SpotLight3D
		if key == null:
			continue
		key.global_position = wing.to_global(entry[1])
		key.look_at(wing.to_global(entry[2]))
		key.light_volumetric_fog_energy = 0.0
		_rectory_keys[key] = entry.slice(3)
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


func _apply_rectory_keys(phase: int, progress: float, finale: bool) -> void:
	# Do not write Day 0's cinematic light or any Day 3 finale source.
	if GameState.day == 0 or finale:
		return
	for key: SpotLight3D in _rectory_keys:
		var profile: Array = _rectory_keys[key]
		var amount: float = lerpf(1.,profile[1],progress) if phase == GameState.Phase.DAY else (profile[1] if phase == GameState.Phase.EVENING else profile[2])
		_window(key, float(profile[0]) * amount * (.78 if _last_overcast else 1.0))


func _aperture_factor(day: int, phase: int, progress: float) -> float:
	if day <= 0 or phase == GameState.Phase.NIGHT:
		return 0.
	if phase == GameState.Phase.EVENING:
		return .38
	return lerpf(1., .38, progress)


func _apply_local_route_lighting(progress: float, finale: bool) -> void:
	var bath_bounce := get_node_or_null("../../Двор/Сруб/Отражение неба на ступенях") as Light3D
	var grave_glow := get_node_or_null("../../Двор/Отблеск могильной свечи") as Light3D
	# These are small local sources. Never alter the authored cabin beacon,
	# window apparition or the finale's separate approach lighting.
	var route_lights := not finale and GameState.day != 0
	if bath_bounce:
		_window(bath_bounce, lerpf(.08,.23,progress) if route_lights else 0.0)
	if grave_glow:
		_window(grave_glow, lerpf(.055,.18,progress) if route_lights else 0.0)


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


func _apply_sky(p: Dictionary, finale: bool) -> void:
	_blend(environment, ^"ambient_light_color", p.ambient_tint)
	_blend(environment, ^"ambient_light_energy", 0.08 if finale else p.ambient)
	_blend(environment, ^"fog_light_color", p.fog)
	_blend(environment, ^"fog_density", 0.09 if finale else p.density)
	_blend(environment, ^"volumetric_fog_density", 0.011 if finale else p.vol_density)
	_blend(environment, ^"volumetric_fog_albedo", (p.fog as Color).lerp(Color.WHITE, 0.55))
	var mountain_ring := get_node_or_null("../Дальний план/MountainRing360") as MeshInstance3D
	if mountain_ring and mountain_ring.material_override is StandardMaterial3D:
		_blend(mountain_ring.material_override, ^"albedo_color", Color(.16,.20,.28) if finale else p.mountain_tint)
	if environment.sky and environment.sky.sky_material is ShaderMaterial:
		var sky := environment.sky.sky_material
		_blend(sky, ^"shader_parameter/zenith", p.top)
		_blend(sky, ^"shader_parameter/horizon", p.horizon)
		_blend(sky, ^"shader_parameter/nadir", p.bottom)
		_blend(sky, ^"shader_parameter/cloud_weight", p.cloud)
		_blend(sky, ^"shader_parameter/horizon_blush", p.blush)
	_blend(yard_light, ^"rotation", Vector3(-.17 - p.sun*.26, .94 + p.sun*.19, 0.0))
	_blend(yard_light, ^"light_color", p.sun_color)
	_blend(yard_light, ^"light_energy", 0.07 if finale else p.sun)
	# Soften long facade shadows on snow without touching the bath beacon,
	# silhouette or scene exposure. Keep the wide-angle filter off in daylight.
	_blend(yard_light, ^"light_angular_distance", p.sun_disc)
	_blend(yard_light, ^"shadow_blur", p.sun_blur)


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
	_apply_sky(_profile(phase, progress), finale)
	var lighting := get_node_or_null("%Здание/Lighting")
	if not lighting:
		return
	for key in DayFlow.LIGHT_NAMES:
		var lamp := lighting.get_node_or_null(key) as Light3D
		if lamp:
			var factor := float(DayFlow.PHASE_LIGHT_FACTOR[phase])
			factor = lerpf(factor, DayFlow.PHASE_LIGHT_FACTOR[1], progress)
			_preview_light(lamp, 0.0 if finale else lamp.light_energy * factor)
	for lamp in lighting.find_children("*", "Light3D", true, false):
		if lamp.is_in_group("day_window_lights"):
			_preview_light(lamp, lamp.light_energy * (1. - progress) if phase == 0 else 0.0)
		elif lamp.is_in_group("aperture_window_lights"):
			_preview_light(lamp, lamp.light_energy * _aperture_factor(day, phase, progress))
		elif lamp.is_in_group("blood_window_lights"):
			_preview_light(lamp, 1.45 if phase == 2 and day > 0 and not finale else 0.0)
	_preview_light(get_node_or_null("%Общий свет и звук/BedroomLamp"), DayFlow.BEDROOM_LAMP_ENERGY if phase == 2 else 0.0)
	_preview_light(get_node_or_null("%Общий свет и звук/DoorColdLight"), [.65 * progress, 0.65, 0.18][phase])
	_preview_light(get_node_or_null("%Свет свечей"), 1.12 if phase == 1 else 0.0)
