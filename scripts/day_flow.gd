extends Node

const StepMix := preload("res://scripts/player_step_mix.gd")
const SnowWake := preload("res://scenes/dreams/snow_road/dream3_wake_profile.gd")

## DayFlow — оркестратор дня (Дни 1–3): спавн в спальне после сна, fade-in,
## автопереходы фаз (DAY → EVENING по задачам, EVENING → NIGHT по очереди
## исповедей), свет/ветер/лампа по фазе и одноразовый ночной бит у двери.
## Ничего не хардкодит про прихожан: слушает сигналы GameState и ConfessionQueue.

@export_group("Утро")
## Передвиньте Markers/MorningSpawn и поверните вокруг Y, чтобы изменить направление взгляда.
@export var morning_spawn: Marker3D
@export var fade_in_time: float = 1.2
@export var control_return_delay: float = 1.5
## Optical origin on the pillow, not a physics spawn.
@export var day1_pillow: Marker3D

@export_group("Переходы фаз")
@export var evening_delay: float = 1.5
@export var night_delay: float = 0.5
@export var return_zone: Area3D

@export_group("Ссылки в сцене")
@export var player_path: NodePath = ^"%Игрок"
@export var queue_path: NodePath = ^"%Аналой"
@export var wind_path: NodePath = ^"%Ветер"
@export var bedroom_lamp_path: NodePath = ^"%Общий свет и звук/BedroomLamp"
@export var knock_audio_path: NodePath = ^"%Общий свет и звук/KnockAudio"
@export var lighting_path: NodePath = ^"%Здание/Lighting"
@export var psx_path: NodePath = ^"%Эффекты экрана"

@export_group("Ночной бит")
## Центр зоны ночного стука. Радиус задаётся в метрах ниже.
@export var night_beat_point: Marker3D
@export var night_beat_radius: float = 10.8

const ChapterTitle := preload("res://scenes/ui/chapter_title.gd")
const DREAM_0 := "res://scenes/dreams/dream_0.tscn"
const DREAM_1 := "res://scenes/dreams/dream_1.tscn"
const BREATH := preload("res://assets/audio/story_a/intro_breath.ogg")
const TREE_MEMORY := preload("res://assets/audio/story_a/tree_falling.wav")
const CLOCK := preload("res://assets/audio/foley_b/clock_tick.ogg")
const KNOCK := preload("res://assets/audio/foley_b/knock_intro.ogg")
const TEMPLE_DOOR := preload("res://assets/audio/foley_b/door_temple_open.ogg")
const TAPE_UI := preload("res://scenes/ui/tape_ui.gd")
const CHURCH := "res://main.tscn"
const PhaseLight := preload("res://scripts/phase_light.gd")
const LIGHT_NAMES: Array[String] = [
	"SanctuaryLight_Warm", "NaveLight_Warm", "NarthexLight_Warm",
	"CrownFront", "CrownRear",
	"OrganChapelLight", "WingHallLight", "KitchenLight", "CellLight",
	"PortalW", "PortalE", "PortalSconceBounceWest", "PortalSconceBounceEast", "PortalE2", "EastPorch",
]
const EXTERIOR_LIGHT_NAMES := ["PortalW", "PortalE", "PortalSconceBounceWest", "PortalSconceBounceEast", "PortalE2", "EastPorch"]
# Actual fixtures in the residential wing; no new light nodes. The kitchen
# pendant is owned by a Day 3 scare when it falls and must never be relit then.
const LOCAL_PRACTICAL_LIGHTS := {
	"KitchenStove": ^"../../Жилое крыло/Кухня/Обстановка/Canopy/StoveLight",
	"KitchenCookingFill": ^"../../Жилое крыло/Кухня/Свет над готовкой",
	"KitchenPendant": ^"../../Жилое крыло/Кухня/Лампа/Свет",
	"CorridorPendant": ^"../../Жилое крыло/Коридор/Лампа/Свет",
	"DeskLamp": ^"../../Жилое крыло/Кабинет/Отблеск лампы",
	"WashFixture": ^"../../Жилое крыло/Умывальник/Свет у зеркала",
}
# Multipliers for DAY, EVENING, NIGHT. Day window keys are controlled separately
# by DayNightLighting. Keep soft navigation fill, but let actual windows,
# candles, wall/pendant lamps and the hood light define the local contrast.
const PRACTICAL_PHASE_WEIGHTS := {
	"SanctuaryLight_Warm": Vector3(.30, .52, .22),
	"NaveLight_Warm": Vector3(.22, .38, .20),
	"NarthexLight_Warm": Vector3(.34, .68, .32),
	"CrownFront": Vector3(.46, .74, .22),
	"CrownRear": Vector3(.38, .68, .22),
	"OrganChapelLight": Vector3(.54, .62, .28),
	"WingHallLight": Vector3(.16, .20, .14),
	"KitchenLight": Vector3.ZERO,
	"CellLight": Vector3.ZERO,
	"PortalW": Vector3(0, .76, .95),
	"PortalE": Vector3(0, .76, .95),
	"PortalSconceBounceWest": Vector3(0, .45, .55),
	"PortalSconceBounceEast": Vector3(0, .45, .55),
	"PortalE2": Vector3(0, .55, .70),
	"EastPorch": Vector3(0, .75, .92),
	"KitchenStove": Vector3(.45, .68, .28),
	"KitchenCookingFill": Vector3(.23, .32, .09),
	"KitchenPendant": Vector3(.68, .95, .70),
	"CorridorPendant": Vector3(.65, .95, .75),
	"DeskLamp": Vector3(.68, .95, .80),
	"WashFixture": Vector3(.46, .85, .70),
}

const PHASE_LIGHT_FACTOR: Dictionary = {
	0: 1.0,  # DAY
	1: 0.72, # EVENING
	2: 0.22, # NIGHT
}
const PHASE_WIND_DB: Dictionary = {
	0: -23.0,
	1: -21.0,
	2: -17.0,
}
const BEDROOM_LAMP_ENERGY := 1.65

const BELL_SFX := preload("res://assets/audio/foley_b/bell_single.ogg")
const DOOR_CREAK := preload("res://assets/audio/foley_b/door_bath_warning.ogg")
const BATH_KNOCK_ONE := preload("res://assets/audio/foley_b/knock_bath_01.ogg")
const BATH_KNOCK_TWO := preload("res://assets/audio/foley_b/knock_bath_02.ogg")
const NIGHT_WIND_DUCK_DB := 8.0

@onready var bath_door: Node3D = get_node_or_null("../../Двор/Сруб/Крыльцо/Вход в баню")

var _player: Node = null
var _queue: Node = null
var _wind: AudioStreamPlayer3D = null
var _lamp: Light3D = null
var _knock: AudioStreamPlayer3D = null
var _night_wind_fade: Tween
var _wind_phase_fade: Tween
var _lights: Array[Dictionary] = []
var _transition_token: int = 0
var _morning_running: bool = false
var _day1_queue_started := false
var _phase_key := -1
var _last_progress := -1.
var _light_fade: Tween


func _ready() -> void:
	_player = get_node_or_null(player_path)
	_queue = get_node_or_null(queue_path)
	_wind = get_node_or_null(wind_path) as AudioStreamPlayer3D
	_lamp = get_node_or_null(bedroom_lamp_path) as Light3D
	_knock = get_node_or_null(knock_audio_path) as AudioStreamPlayer3D
	_capture_lights()
	GameState.state_changed.connect(_on_state_changed)
	GameState.daylight_progress_changed.connect(_on_state_changed)
	if _queue:
		if _queue.has_signal("queue_finished"):
			_queue.queue_finished.connect(_on_queue_finished)
		if _queue.has_signal("queue_started"):
			_queue.queue_started.connect(_on_queue_started)
	GameState.tasks_all_done.connect(_on_tasks_all_done)
	if return_zone:
		return_zone.body_entered.connect(_on_returned)
		return_zone.body_exited.connect(_on_left_church)
	var psx := get_node_or_null(psx_path) as CanvasLayer
	if psx:
		psx.visible = true
	if GameState.day == 4 and GameState.snow_road_choice == GameState.SnowRoadChoice.FAMILY:
		_start_family_finale.call_deferred()
	if GameState.day >= 1:
		if GameState.skip_day_spawn:
			GameState.skip_day_spawn = false
			_sync_phase(true)
		else:
			call_deferred("_begin_morning")
	set_process(GameState.needs_wash() and GameState.night_beat_day != GameState.day)


func _start_family_finale() -> void:
	var story = load("res://scenes/events/day_04/family.gd").new()
	get_tree().current_scene.add_child(story)
	story.begin(self, _player)


func _capture_lights() -> void:
	_lights.clear()
	var root := get_node_or_null(lighting_path)
	if root == null:
		return
	for n in LIGHT_NAMES:
		var l := root.get_node_or_null(n) as Light3D
		if l:
			_lights.append({"node": l, "base": l.light_energy, "id": n})
	for id in LOCAL_PRACTICAL_LIGHTS:
		var fixture := get_node_or_null(LOCAL_PRACTICAL_LIGHTS[id]) as Light3D
		if fixture:
			_lights.append({"node": fixture, "base": fixture.light_energy, "id": id})


static func practical_phase_factor(id: String, phase: int, progress: float) -> float:
	var weights: Vector3 = PRACTICAL_PHASE_WEIGHTS.get(id, Vector3(1.0, .72, .22))
	if phase == GameState.Phase.DAY:
		# Facade night fixtures are physically off for the entire daylight phase.
		# The evening/night event itself starts their smooth fade, never a chore.
		if id in EXTERIOR_LIGHT_NAMES:
			return 0.0
		return lerpf(weights.x, weights.y, clampf(progress, 0.0, 1.0))
	return weights.y if phase == GameState.Phase.EVENING else weights.z


func _shape_practical_light(light: Light3D, id: String, phase: int, target: float) -> void:
	# Only normal day-flow invokes this. The intro uses its separate Day 0
	# geometry/energy choreography and keeps every authored source untouched.
	if light is OmniLight3D:
		var omni := light as OmniLight3D
		match id:
			"SanctuaryLight_Warm": omni.omni_range = 4.8
			"NaveLight_Warm": omni.omni_range = 5.1
			"NarthexLight_Warm": omni.omni_range = 4.65
			"OrganChapelLight": omni.omni_range = 5.3
			"WingHallLight": omni.omni_range = 4.4
			"PortalSconceBounceWest", "PortalSconceBounceEast": omni.omni_range = 2.15
			"KitchenCookingFill":
				omni.omni_range = 1.9
				# Window + real pendant are already the two room shadow keys.
				omni.shadow_enabled = false
				omni.light_volumetric_fog_energy = 0.0
	elif light is SpotLight3D:
		var spot := light as SpotLight3D
		match id:
			"PortalW", "PortalE":
				spot.spot_angle = 51.0 if id == "PortalW" else 53.0
				spot.spot_range = 4.35 if id == "PortalW" else 4.5
			"CrownFront":
				# Window apertures cast the daytime shadows. At night only the
				# actual front chandelier takes over one local shadow key.
				spot.shadow_enabled = phase == GameState.Phase.NIGHT and target > 0.0
				spot.shadow_bias = 0.045
				spot.shadow_normal_bias = 0.62
				spot.shadow_blur = 1.15
				spot.distance_fade_enabled = true
				spot.distance_fade_begin = 20.0
				spot.distance_fade_shadow = 14.0
				spot.distance_fade_length = 4.0


func _get_player() -> Node:
	if _player == null or not is_instance_valid(_player):
		_player = get_node_or_null(player_path)
		if _player == null:
			_player = get_tree().get_first_node_in_group("player")
	return _player


# ---------------------------------------------------------------- утро

func _begin_morning() -> void:
	if _morning_running or GameState.day < 1:
		return
	_morning_running = true
	GameState.start_day2_story()
	var player := _get_player()
	if GameState.phase != GameState.Phase.DAY:
		GameState.phase = GameState.Phase.DAY
		GameState.state_changed.emit()
	_sync_phase(true)
	if player == null:
		_morning_running = false
		return
	var through_cover := SceneHandoff.covering(CHURCH)
	var waking_from_dream1 := SceneHandoff.dream_dawn_arrival()
	if GameState.day == 4 and through_cover and SceneHandoff.snow_road_arrival():
		await _wake_from_snow_road(player)
		_morning_running = false
		return
	# A fresh Day 1 arrival from the dream, not a load/resume or debug spawn.
	# Source is independent of the optional wake shader.
	var show_day1_title := GameState.day == 1 and through_cover and SceneHandoff.coming_from(DREAM_0)
	var show_day2_title := GameState.day == 2 and through_cover and SceneHandoff.coming_from(DREAM_1)
	var authored_arrival := show_day1_title or show_day2_title
	if player.has_method("set_hud_suppressed"):
		player.set_hud_suppressed(authored_arrival)
	if player.has_method("set_interaction_hidden"):
		player.set_interaction_hidden(true)
	if "can_move" in player:
		player.can_move = false
	if player.has_method("set_look_enabled"):
		player.set_look_enabled(false)
	if morning_spawn:
		_teleport_player(player, morning_spawn.global_position, PI * .5 if show_day1_title else morning_spawn.global_rotation.y)
	var fade: ColorRect = player.get("fade_rect")
	if authored_arrival:
		if fade:
			fade.color = Color.BLACK
		if show_day1_title:
			_wake_foley(player, true)
			if fade:
				_fade_player_cover(fade, .85, .8)
			await _rise_from_pillow(player, waking_from_dream1)
		else:
			_wake_foley(player, false)
			if fade:
				_fade_player_cover(fade, 1.06, .85)
			await _rise_from_pillow(player, false)
	elif fade and not through_cover:
		fade.color.a = 1.0
		_fade_player_cover(fade, 0.0, fade_in_time)
	elif fade:
		fade.color.a = 0.0
	if not authored_arrival:
		await get_tree().create_timer(control_return_delay, false).timeout
	if not is_instance_valid(player):
		_morning_running = false
		return
	if authored_arrival and SceneHandoff.covering(CHURCH):
		await SceneHandoff.destination_revealed
		if not is_instance_valid(player):
			_morning_running = false
			return
	if authored_arrival:
		await _show_chapter_title("ДЕНЬ 1" if show_day1_title else "ДЕНЬ 2",
			"Новый пастырь" if show_day1_title else "Обещание")
		if not is_instance_valid(player):
			_morning_running = false
			return
	if "can_move" in player:
		player.can_move = true
	if player.has_method("set_look_enabled"):
		player.set_look_enabled(true)
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if authored_arrival and player.has_method("set_hud_suppressed"):
		player.set_hud_suppressed(false)
	if player.has_method("set_interaction_hidden"):
		player.set_interaction_hidden(false)
	_morning_running = false
	if show_day1_title:
		var routine := get_tree().get_first_node_in_group("day1_morning")
		if routine and routine.has_method("begin_after_dawn"):
			routine.begin_after_dawn()


func _wake_from_snow_road(player: Node) -> void:
	# SceneHandoff holds both old and new players. This scene owns only the
	# pillow camera and the HUD while that one handoff is in progress.
	SceneHandoff.snow_road_rise_begin(player)
	player.set_hud_suppressed(true)
	player.set_interaction_hidden(true)
	player.set_look_enabled(false)
	var fade: ColorRect = player.get("fade_rect")
	if fade:
		fade.color.a = 0.0
	if morning_spawn:
		_teleport_player(player, morning_spawn.global_position, morning_spawn.global_rotation.y)
	await _rise_from_pillow(player, false, true)
	if not is_instance_valid(player):
		return
	SceneHandoff.snow_road_rise_finished(player)
	if SceneHandoff.covering(CHURCH):
		await SceneHandoff.destination_revealed
	if not is_instance_valid(player):
		return
	player.lock_interact_until_released()
	player.set_interaction_hidden(false)
	player.set_hud_suppressed(false)
	player.set_look_enabled(true)
	if Input.mouse_mode != Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _fade_player_cover(fade: ColorRect, hold: float, duration: float) -> void:
	var fade_tween := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fade_tween.tween_interval(hold)
	fade_tween.tween_property(fade, "color:a", 0.0, duration)


func _wake_foley(player: Node3D, first: bool) -> void:
	var near := (day1_pillow.global_position if day1_pillow else player.global_position + Vector3.UP)
	if first:
		_story_voice("DawnBreath", BREATH, near, -9.0, 3.5)
		await get_tree().create_timer(.18, false).timeout
		var memory := _story_voice("TreeMemory", TREE_MEMORY, near + Vector3(.7, .4, -.42), -18.0, 4.0)
		var tail := create_tween()
		tail.tween_interval(.72)
		tail.tween_property(memory, "volume_db", -62.0, .56)
		tail.tween_callback(memory.stop)
		tail.tween_callback(memory.queue_free)
		var birds_path := "res://assets/audio/day1_v2/dawn_birds.ogg"
		if ResourceLoader.exists(birds_path):
			await get_tree().create_timer(1.13, false).timeout
			_story_voice("BirdsOutsideBedroom", load(birds_path) as AudioStream, Vector3(12.0, 1.8, -9.5), -15.0, 14.0)
		_story_voice("BedroomsWood", preload("res://assets/audio/foley_b/step_wood_03.ogg"), near - Vector3.UP * .72, -21.0 + StepMix.SCRIPTED_TRIM_DB, 7.0)
	else:
		var clock := _story_voice("MorningClock", CLOCK, near + Vector3(-.65, .36, 0), -14.0, 4.2)
		await get_tree().create_timer(.82, false).timeout
		var entrance := get_node_or_null("%Здание/Structure/Doors/MainDoor") as Node3D
		if entrance:
			_story_voice("DawnKnockAtEntrance", KNOCK, entrance.global_position + Vector3.UP * 1.42, -7.0, 28.0)
		await get_tree().create_timer(1.45, false).timeout
		if is_instance_valid(clock):
			clock.queue_free()


func _rise_from_pillow(player: Node, stylized: bool, from_snow := false) -> void:
	var tracker := player.get_node_or_null("Head/PlayerPhantomCamera") as Node3D
	var camera := player.get_node_or_null("Camera3D") as Camera3D
	if day1_pillow == null or tracker == null or camera == null:
		return
	var standing := tracker.transform
	var pillow := day1_pillow.global_transform
	if from_snow:
		# The first reflected light stays right of center, now from the
		# actual north window. Preserve the other days' pillow orientation.
		pillow.basis = Basis.from_euler(Vector3(.16, .64, -.045))
	var supine := tracker.get_parent_node_3d().global_transform.affine_inverse() * pillow
	# Set the Phantom tracker and its output before the covered render fence.
	# The physical actor is already at the clear marker beside the bed.
	tracker.transform = supine
	var host := camera.get_node_or_null("PhantomCameraHost") as PhantomCameraHost
	var old_mode := host.get_interpolation_mode() if host else 0
	if host:
		# Suspend the inherited inter-camera tween during the authored rise.
		# Resume this same host at the standing tracker, never a second camera.
		host.set_interpolation_mode(PhantomCameraHost.InterpolationMode.MANUAL)
	camera.global_transform = tracker.global_transform
	camera.reset_physics_interpolation()
	var standing_fov := camera.fov
	if from_snow:
		camera.fov = minf(standing_fov, 55.)
	if stylized:
		await SceneHandoff.start_dawn_flight
	else:
		await SceneHandoff.destination_drawn
	if not is_instance_valid(tracker):
		return
	var lens := standing_fov if from_snow else camera.fov
	var pillow_fov := minf(lens, 55.) if from_snow else lens
	var wake := create_tween()
	if from_snow:
		wake.set_parallel()
		wake.tween_callback(SceneHandoff.snow_road_linen).set_delay(.64)
	wake.tween_method(func(t: float) -> void:
		# Sit up, catch a breath, then shift weight onto the floor.
		var sit := smoothstep(.16 if from_snow else .065, .485, t)
		var stand := smoothstep(.53,.96,t)
		var breath := sin(PI*smoothstep(.30,.71,t))
		var pose := supine.interpolate_with(standing,.58*sit+.42*stand)
		pose.origin = supine.origin.lerp(standing.origin,.36*sit+.64*stand)
		pose.origin.y = lerpf(supine.origin.y,standing.origin.y,.59*sit+.41*stand)
		pose.origin.y += .034*breath-.044*sin(PI*stand)
		pose.basis *= Basis.from_euler(Vector3(-.09*breath,.078*breath,-.049*sin(PI*sit)+.026*sin(PI*stand)))
		tracker.transform = pose
		camera.global_transform = tracker.global_transform
		camera.fov = lerpf(pillow_fov, lens, .59 * sit + .41 * stand) - 4.5 * sin(PI * t) + 1.1 * sin(PI * stand),
		0., 1., SnowWake.RISE if from_snow else (DreamDawnEffect.WAKE_SECONDS if stylized else 2.45))
	await wake.finished
	if is_instance_valid(tracker):
		tracker.transform = standing
		camera.fov = lens
		if is_instance_valid(host):
			host.process(30.0)
			host.set_interpolation_mode(old_mode)
		camera.global_transform = tracker.global_transform
		camera.reset_physics_interpolation()


func _show_chapter_title(title_text: String, subtitle: String) -> void:
	var layer := CanvasLayer.new()
	layer.name = "MorningChapterUI"
	layer.layer = 20
	add_child(layer)
	var title := ChapterTitle.new()
	title.name = "TitleCard"
	layer.add_child(title)
	await title.play(title_text, subtitle)
	layer.queue_free()


func _teleport_player(player: Node, pos: Vector3, yaw: float) -> void:
	if player is CharacterBody3D:
		(player as CharacterBody3D).velocity = Vector3.ZERO
	var p3 := player as Node3D
	if p3 == null:
		return
	p3.global_position = pos
	p3.rotation.y = yaw
	var head := p3.get_node_or_null("Head") as Node3D
	if head:
		head.rotation.x = 0.0
	if player.has_method("reset_physics_interpolation"):
		player.reset_physics_interpolation()



# ---------------------------------------------------------------- фазы

func _on_tasks_all_done() -> void:
	if GameState.day >= 1 and GameState.phase == GameState.Phase.DAY and _can_end_day():
		_transition_to_evening()


func _on_returned(body: Node3D) -> void:
	if body != _get_player():
		return
	if GameState.day == 1:
		_sync_day1_evening_goal.call_deferred()
	elif GameState.day == 2:
		var mission := get_tree().get_first_node_in_group("day2_cemetery_story")
		if is_instance_valid(mission):
			mission.arrived_at_church(body)
	elif GameState.day == 3:
		if GameState.phase == GameState.Phase.DAY and GameState.all_tasks_done():
			_on_tasks_all_done()
		elif GameState.phase == GameState.Phase.EVENING and (not _queue or not _queue.has_pending_confessions()):
			_on_queue_finished()


func _on_left_church(body: Node3D) -> void:
	if body == _get_player() and GameState.day == 1:
		_sync_day1_evening_goal.call_deferred()


func _sync_day1_evening_goal() -> void:
	if GameState.day != 1 or GameState.phase == GameState.Phase.DAY:
		_day1_queue_started = false
		return
	var player := _get_player()
	if not is_instance_valid(player) or not player.has_method("set_routine_objective"):
		return
	var objective := ""
	if GameState.phase == GameState.Phase.EVENING and not _day1_queue_started 			and not GameState.day1_routine.get("confession_queue", false):
		objective = "Принять прихожан у алтаря" if _inside_church() else "Вернуться в храм и принять прихожан у алтаря"
	if GameState.phase == GameState.Phase.EVENING:
		player.set_routine_objective(objective)


func _can_end_day() -> bool:
	if GameState.day == 4 and GameState.snow_road_choice == GameState.SnowRoadChoice.FAMILY:
		return false
	if not GameState.all_tasks_done():
		return false
	if GameState.day == 2 and GameState.day2_story_active and GameState.day2_stage != GameState.Day2Stage.DUTIES:
		return false
	return GameState.day != 3 or _inside_church()


func _inside_church() -> bool:
	var player := _get_player() as Node3D
	return return_zone != null and player != null and return_zone.overlaps_body(player)


func _transition_to_evening() -> void:
	_transition_token += 1
	var token := _transition_token
	await get_tree().create_timer(evening_delay, false).timeout
	if token != _transition_token:
		return
	if GameState.day < 1 or GameState.phase != GameState.Phase.DAY or not _can_end_day():
		return
	GameState.set_phase(GameState.Phase.EVENING)
	if GameState.day == 2 and GameState.day2_story_active:
		GameState.set_day2_stage(GameState.Day2Stage.MOLEBEN)
	_play_tower_bell()
	if GameState.day == 1:
		_evening_arrivals()


func _evening_arrivals() -> void:
	if GameState.day1_routine.get("evening_announced", false):
		return
	GameState.day1_routine["evening_announced"] = true
	await get_tree().create_timer(.52, false).timeout
	if GameState.day != 1 or GameState.phase != GameState.Phase.EVENING or _day1_queue_started:
		return
	var entrance := get_node_or_null("%Здание/Structure/Doors/MainDoor") as Node3D
	if entrance:
		_story_voice("ParishionersArrive", TEMPLE_DOOR, entrance.global_position + Vector3.UP, -8.0, 38.0)
	var actor := _get_player()
	if is_instance_valid(actor):
		actor.show_temp_hint("Кажется, уже пришли.", 2.3, false, TAPE_UI.HERO_THOUGHT)


func _on_queue_started() -> void:
	_transition_token += 1
	if GameState.day == 1:
		_day1_queue_started = true
		_sync_day1_evening_goal.call_deferred()


func _on_queue_finished() -> void:
	if GameState.day < 1 or GameState.phase != GameState.Phase.EVENING:
		return
	if GameState.day == 1 and not GameState.finish_day1_confession_queue():
		return
	_transition_to_night()


func _transition_to_night() -> void:
	# Both sheets stay accessible after the roof; ending the work day is an explicit action.
	if GameState.day == 3 and not GameState.day3_routine.get("end_day",false):
		return
	if GameState.day2_cemetery_pending():
		return
	_transition_token += 1
	var token := _transition_token
	await get_tree().create_timer(night_delay, false).timeout
	if token != _transition_token:
		return
	if GameState.day < 1 or GameState.phase != GameState.Phase.EVENING or GameState.day2_cemetery_pending():
		return
	# Day 3 already required a return to the nave to start evening. The desk is in
	# the living wing, outside that trigger: do not strand somebody who used its book.
	if GameState.day == 3:
		var pastor := get_tree().get_first_node_in_group("day3_director")
		if pastor and pastor.has_method("commit_night_route"): pastor.commit_night_route()
	GameState.set_phase(GameState.Phase.NIGHT)
	GameState.notify_confessions_finished()


func _on_state_changed() -> void:
	set_process(GameState.needs_wash() and GameState.night_beat_day != GameState.day)
	if GameState.day >= 1:
		_sync_phase(false)


func _sync_phase(instant: bool) -> void:
	if GameState.day < 1:
		return
	var phase := int(GameState.phase)
	var key := GameState.day * 3 + phase
	var progress := GameState.daylight_progress() if phase == GameState.Phase.DAY else 0.
	if key == _phase_key and not instant:
		if not is_equal_approx(progress, _last_progress):
			_last_progress = progress
			_apply_phase_visuals(phase, false)
		return
	_last_progress = progress
	_phase_key = key
	_sync_day1_evening_goal.call_deferred()
	if phase == GameState.Phase.EVENING and (not _queue or not _queue.has_pending_confessions()):
		if GameState.day != 1 or GameState.day1_routine.get("confession_queue", false):
			_transition_to_night()
	_apply_phase_visuals(phase, instant)


func _apply_phase_visuals(phase: int, instant: bool) -> void:
	if _light_fade:
		_light_fade.kill()
	_light_fade = null if instant else create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var pool := get_node_or_null("%Свет свечей") as Light3D
	if pool:
		var working: bool = phase == GameState.Phase.EVENING or (_queue != null and _queue.work_light_pending)
		_fade_light(pool, 1.12 if working else 0.0)
	var rim := get_node_or_null("%Общий свет и звук/DoorColdLight") as Light3D
	if rim:
		_fade_light(rim, [.65 * _last_progress, 0.65, 0.18][phase])
	for entry in _lights:
		var l: Light3D = entry["node"]
		if not is_instance_valid(l):
			continue
		var id: String = entry["id"]
		# Never write or tween this lamp on Day 3. MealLampBeat owns its
		# animated drop and extinguishing; phase fades must not resurrect it.
		if id == "KitchenPendant" and GameState.day == 3:
			continue
		var target: float = float(entry["base"]) * practical_phase_factor(id, phase, _last_progress)
		if GameState.day == 3 and phase == GameState.Phase.NIGHT and GameState.day3_routine.get("route", "") == "gates":
			# Only the invitation uses the extinguished-church profile. The
			# ordinary night keeps the standard hall and church lighting.
			if id in ["SanctuaryLight_Warm", "NaveLight_Warm", "NarthexLight_Warm", "CrownFront", "CrownRear"]:
				target = 0.0
		_shape_practical_light(l, id, phase, target)
		_fade_light(l, target)
	if _lamp:
		var lamp_on := phase == GameState.Phase.NIGHT
		_fade_light(_lamp, BEDROOM_LAMP_ENERGY if lamp_on else 0.0)
	if _wind:
		if _night_wind_fade:
			_night_wind_fade.kill()
			_night_wind_fade = null
		var db: float = float(PHASE_WIND_DB.get(phase, -23.0))
		if phase == GameState.Phase.DAY:
			db = lerpf(db, PHASE_WIND_DB[GameState.Phase.EVENING], _last_progress)
		if _wind_phase_fade:
			_wind_phase_fade.kill()
		if instant:
			_wind.volume_db = db
		else:
			_wind_phase_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			_wind_phase_fade.tween_property(_wind, "volume_db", db, 6.0)


func _fade_light(light: Light3D, energy: float) -> void:
	PhaseLight.retarget(light, energy, _light_fade, 6.0)


# ---------------------------------------------------------------- ночной бит

func _process(_delta: float) -> void:
	if not GameState.needs_wash():
		return
	if GameState.night_beat_day == GameState.day:
		return
	var player := _get_player() as Node3D
	if player == null:
		return
	# Trigger on either real outdoor approach. The old marker was in the nave.
	if is_instance_valid(bath_door) and player.global_position.y > -.55 and player.global_position.y < 2.4:
		if player.global_position.distance_to(bath_door.global_position) <= night_beat_radius:
			if GameState.day == 2 and GameState.day2_story_active:
				var scene := get_tree().get_first_node_in_group("day2_evening")
				if scene and scene.has_method("can_trigger_bath_approach") and not scene.can_trigger_bath_approach():
					return
			_trigger_night_beat()


func _trigger_night_beat() -> void:
	var day := GameState.day
	GameState.night_beat_day = day
	set_process(false)
	# Night 2 has its own outdoor silent apparitions. The only knock is later at the glass.
	if day == 2 and GameState.day2_story_active:
		var scene := get_tree().get_first_node_in_group("day2_evening")
		if scene and scene.has_method("on_bath_approach"):
			scene.on_bath_approach()
		return
	# Не трогаем створки и общий проигрыватель стука из вступления.
	if not is_instance_valid(_knock):
		return
	if _wind:
		if _wind_phase_fade:
			_wind_phase_fade.kill()
		# Стук начинается после перехода в ночь и ненадолго выступает из ветра.
		var night_db: float = PHASE_WIND_DB[GameState.Phase.NIGHT]
		_night_wind_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_night_wind_fade.tween_property(_wind, "volume_db", night_db - NIGHT_WIND_DUCK_DB, .32)
		_night_wind_fade.tween_interval(1.34)
		_night_wind_fade.tween_property(_wind, "volume_db", night_db, 1.25)
	_night_voice("BathNightCreak", DOOR_CREAK, .97, -4.0)
	await get_tree().create_timer(.89, false).timeout
	if GameState.day != day or not GameState.needs_wash():
		return
	_night_voice("BathNightKnock1", BATH_KNOCK_ONE, .98, -3.0)
	await get_tree().create_timer(.35, false).timeout
	if GameState.day == day and GameState.needs_wash():
		_night_voice("BathNightKnock2", BATH_KNOCK_TWO, 1.01, -4.5)


func _night_voice(voice_name: String, stream: AudioStream, pitch: float, db: float) -> void:
	if not is_instance_valid(bath_door) or not is_instance_valid(_knock) or not stream:
		return
	var sound := AudioStreamPlayer3D.new()
	sound.name = voice_name
	sound.stream = stream
	sound.pitch_scale = pitch
	sound.volume_db = db
	sound.unit_size = 14.0
	sound.max_db = -3.0
	sound.max_distance = _knock.max_distance
	bath_door.add_child(sound)
	sound.position = Vector3.ZERO
	sound.finished.connect(sound.queue_free)
	sound.play()


func _play_tower_bell() -> void:
	var bell := AudioStreamPlayer3D.new()
	bell.name = "EveningTowerBell"
	bell.stream = BELL_SFX
	bell.volume_db = -7.0
	bell.unit_size = 25.0
	bell.max_distance = 72.0
	add_child(bell)
	bell.global_position = Vector3(0.0, 11.0, 11.6)
	bell.finished.connect(bell.queue_free)
	bell.play()



func _story_voice(voice_name: String, stream: AudioStream, where: Vector3, db: float, distance: float) -> AudioStreamPlayer3D:
	var voice := AudioStreamPlayer3D.new()
	voice.name = voice_name
	voice.stream = stream
	voice.volume_db = db
	voice.unit_size = minf(5.0, distance * .36)
	voice.max_distance = distance
	add_child(voice, true)
	voice.global_position = where
	voice.finished.connect(voice.queue_free)
	voice.play()
	return voice
