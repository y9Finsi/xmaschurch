extends Node3D

const Cues := preload("res://scripts/game_cues.gd")

const DOOR_CREAK := preload("res://assets/audio/foley_b/door_window_creak.ogg")
const WOOD_CREAK := preload("res://assets/audio/foley_b/snow_weight.ogg")
const MITTEN := preload("res://scenes/props/mitten.tscn")
const CROSS_CUE := preload("res://assets/audio/foley_b/cross_metal.ogg")
const FAR_WOLF := preload("res://assets/audio/foley_b/forest_wolf.ogg")
const WINDOW_KNOCK := preload("res://assets/audio/foley_b/knock_bath_01.ogg")
const LAUGH := preload("res://assets/audio/sfx/it_laughs_at_you.wav")
const CURTAIN_SOUND := preload("res://assets/audio/foley_b/cloth_layers.ogg")
const WINDOW_BUST := preload("res://scenes/yard/window_bust/bedroom_demoness.tscn")
const NightDemoness := preload("res://scenes/yard/window_bust/bedroom_demoness.gd")
const DemonIdentity := preload("res://scenes/characters/demon_identity.gd")
const EMPTY_GLASS_BEAT := .29
const WINDOW_PANE := Vector3(12.0, 1.75, -8.91)
const YARD_WOMAN := Vector3(27.0, .79, -18.9)
const TRACKS_AT_FENCE := Vector3(23.15, -.2, -18.92)
const CURTAIN_POS := Vector3(12.0, 1.71, -8.79)
const ThoughtUI := preload("res://scenes/ui/tape_ui.gd")

class MittenInspect extends StaticBody3D:
	var inspect: Callable

	func get_prompt() -> String:
		return "[E] Осмотреть варежку"

	func interact(actor: Node) -> void:
		if inspect.is_valid():
			inspect.call(actor)

class CurtainInteract extends StaticBody3D:
	var director: Node
	func get_prompt() -> String:
		return director.curtain_prompt()
	func interact() -> void:
		director.interact_with_curtains()

@onready var player := $"%Игрок" as CharacterBody3D
@onready var window: Marker3D = $"../Точки/У окна"
@onready var _glass: MeshInstance3D = $"../Храм/Здание/Structure/EastWing/NorthGlass"
@onready var bath := $"../Двор/Сруб" as Node3D
@onready var figure: Sprite3D = $PorchFigure
@onready var portal: Node3D = bath.get_node("Крыльцо/Вход в баню")
@onready var mitten: Node3D = MITTEN.instantiate()

var _knock_delay := 0.0
enum WindowBeat { WAITING, WATCHING, EMPTY_GLASS, FACE, DONE }
var _window_beat := WindowBeat.WAITING
var _window_glimpse := 0.0
var _near_window_time := 0.0
var _empty_window_time := 0.0
var _close_seen_for := 0.0
var _close_beat_age := 0.0
var _heard_knock := false
var _scare_played := false
var _night_demoness: NightDemoness
var _porch_boots := Vector3.ZERO
var _clear_glazing: Material
var _night_glazing: StandardMaterial3D
var _close_face: NightDemoness
var _window_condensate: Node3D
var _curtain_action: CurtainInteract
var _curtains: Node3D
var _panels: Array[MeshInstance3D] = []
var _beam: Light3D
var _closing := false
var _curtain_tween: Tween
var _entrance: Node3D
var _last_day1_night := false
var _day_tracks: Node3D
var _yard_figure_view := 0.0
var _yard_exiting := false
var _track_day := -1
var _trail_built := false
var _approach_played := false
var _mitten_seen := false
var _mitten_inspect: MittenInspect
var _roof_seen := false
var _ladder_reveal := false
var _porch_position := Vector3.ZERO
var _last_cross_fixed := false
var _wolf_played := false

var _closed_door: Transform3D
var _closed_handle: Transform3D
var _door_tween: Tween


func _ready() -> void:
	add_to_group("day1_night_beats")
	# The daytime fence/ladder card is an occluded view of the same art, not
	# the generic combat spirit that the old scene originally referenced.
	figure.texture = DemonIdentity.FULL_ART
	figure.set_meta(&"character_id", DemonIdentity.ID)
	var crop := figure.texture.get_image().get_used_rect()
	figure.region_enabled = true
	figure.region_rect = Rect2(crop)
	figure.pixel_size = 1.75 / maxf(1.0, crop.size.y)
	var porch_profile := DemonIdentity.plate_profile(false)
	porch_profile.inertia = 0.0
	preload("res://addons/sprite_rig/live/cutout.gd").attach(figure,0.0,porch_profile)
	figure.global_position = bath.get_node("Силуэт у порога").global_position - Vector3.UP * 0.38
	_porch_position = figure.global_position
	var landing := bath.get_node("Крыльцо/WalkableTreads/Landing") as CollisionShape3D
	_porch_boots = landing.to_global(Vector3(0.,(landing.shape as BoxShape3D).size.y*.5 + .003,.088))
	var porch_key := $PassingLight as OmniLight3D
	porch_key.global_position = _porch_boots + Vector3(.73,1.56,.54)
	porch_key.light_color = Color(.94,.88,.84)
	porch_key.light_energy = .66
	porch_key.light_volumetric_fog_energy = 0.
	porch_key.light_specular = .07
	porch_key.light_cull_mask = NightDemoness.NIGHT_ACTOR_LAYER
	porch_key.omni_range = 2.45
	_prepare_night_glazing()
	$DoorDark.global_position = portal.global_position + Vector3(0.225, 0.32, -0.194)
	_closed_door = portal.get_node("Door").transform
	_closed_handle = portal.get_node("Handle").transform
	add_child(mitten)
	mitten.global_position = $"../Исповедь/Точки движения/Bench".global_position
	_mitten_inspect = MittenInspect.new()
	_mitten_inspect.name = "MittenInspect"
	_mitten_inspect.inspect = _inspect_mitten
	_mitten_inspect.collision_mask = 0
	mitten.add_child(_mitten_inspect)
	var hit := CollisionShape3D.new()
	var size := BoxShape3D.new()
	size.size = Vector3(.24, .17, .27)
	hit.shape = size
	hit.position.y = .045
	_mitten_inspect.add_child(hit)
	_entrance = get_node_or_null("%Здание/Structure/Doors/MainDoor") as Node3D
	if _entrance:
		_entrance.open_changed.connect(_entrance_changed)
	_beam = get_node_or_null("../Жилое крыло/Спальня/Рассеяние от окна") as Light3D
	_make_curtains()
	_day_tracks = Node3D.new()
	_day_tracks.name = "SnowTracksByFence"
	add_child(_day_tracks)
	GameState.state_changed.connect(_sync)
	_sync()


func _sync() -> void:
	var day := GameState.day
	var phase := GameState.phase
	mitten.visible = day == 2 and phase == GameState.Phase.DAY
	_mitten_inspect.collision_layer = 2 if mitten.visible else 0
	$BareTracks.visible = day == 2 and phase == GameState.Phase.NIGHT and GameState.washed_night_two
	if _day1_night():
		if not _last_day1_night:
			_glass.material_override = _night_glazing
			_knock_delay = 0.0
			_sync_night_objective()
			if GameState.day1_routine.get("night_curtains_closed", false):
				_set_curtain_progress(1.0)
		_arm_closed_door()
	elif _last_day1_night:
		_cleanup_night()
	_last_day1_night = _day1_night()
	_refresh_curtains()
	if not GameState.needs_wash():
		_approach_played = false
	if day != 3 or phase != GameState.Phase.DAY:
		_roof_seen = false
		end_ladder_reveal()
	var fixed_now := day == 3 and GameState.completed_repairs.has("fix_cross")
	if fixed_now != _last_cross_fixed:
		_last_cross_fixed = fixed_now
		end_ladder_reveal()
		_set_door_open(fixed_now and phase == GameState.Phase.DAY)
		if fixed_now and phase == GameState.Phase.DAY:
			_sound(portal.global_position, preload("res://assets/audio/foley_b/door_bath_out.ogg"), 0.94, -13.0, 32.0)
	if phase != GameState.Phase.DAY and $DoorDark.visible:
		_set_door_open(false)
	if not _day1_night() and not (day == 1 and phase == GameState.Phase.DAY):
		figure.visible = _ladder_reveal
		$PassingLight.hide()


func _physics_process(delta: float) -> void:
	var feet := player.global_position
	_maybe_forest_wolf(feet)
	if _day1_night():
		_observe_window(feet, delta)
	_update_day_stranger(feet, delta)
	if GameState.needs_wash() and not _approach_played and feet.y >= -0.4:
		if feet.z < -12.7 and feet.z > -21.0 and feet.x > -0.4 and feet.x < 14.3:
			_approach_played = true
	if $BareTracks.visible and not _trail_built:
		_build_tracks()


func _maybe_forest_wolf(feet: Vector3) -> void:
	if _wolf_played or GameState.day != 1 or GameState.phase != GameState.Phase.DAY:
		return
	# The far side of the forecourt, out of the nave, cemetery and story triggers.
	if not player.is_fading and feet.y > -.4 and feet.y < -.08 and feet.z > 17.5 and feet.z < 29.0 and feet.x < -2.0 and feet.x > -12.0:
		_wolf_played = true
		_sound(Vector3(-15.5, 2.0, 38.0), FAR_WOLF, 1.0, -27.0, 33.0, 10.0)


func _day1_night() -> bool:
	return GameState.day == 1 and GameState.phase == GameState.Phase.NIGHT


func get_day1_sleep_blocker() -> String:
	if not _day1_night():
		return ""
	if not GameState.day1_routine.get("night_door_checked", false):
		return "Сначала проверить входную дверь"
	if not GameState.day1_routine.get("night_window_seen", false):
		return "Сначала проверить окно"
	if not GameState.day1_routine.get("night_curtains_closed", false) or _closing:
		return "Сначала задёрнуть шторы"
	return ""


func _sync_night_objective() -> void:
	if not _day1_night():
		return
	var goal := "Закрыть входную дверь"
	if GameState.day1_routine.get("night_door_checked", false):
		goal = "Проверить окно"
		if GameState.day1_routine.get("night_window_seen", false):
			goal = "Лечь спать" if GameState.day1_routine.get("night_curtains_closed", false) else "Задёрнуть шторы и лечь спать"
	elif _entrance and not _entrance.is_open:
		goal = "Проверить входную дверь"
	player.set_routine_objective(goal)


func _arm_closed_door() -> void:
	# The ordinary door remains interactable. Only if a direct night entry or
	# a reload starts with it already shut, E checks it without opening it.
	if not _entrance or _entrance.is_open or GameState.day1_routine.get("night_door_checked", false):
		return
	if not _entrance.story_open_requested.is_valid():
		_entrance.story_open_requested = day1_door_checked
		_entrance.story_interact_prompt = "[E] Проверить дверь"


func _entrance_changed(open: bool) -> void:
	if _day1_night() and not open and player.global_position.distance_to(_entrance.global_position) <= 4.0:
		day1_door_checked()


func day1_door_checked() -> void:
	if not _day1_night() or GameState.day1_routine.get("night_door_checked", false):
		return
	if _entrance and _entrance.story_open_requested == day1_door_checked:
		_entrance.story_open_requested = Callable()
		_entrance.story_interact_prompt = ""
	GameState.day1_routine["night_door_checked"] = true
	_knock_delay = 0.0
	_sync_night_objective()


func _bedroom(feet: Vector3) -> bool:
	return feet.y > -.22 and feet.y < .60 and feet.x > 9.3 and feet.x < 14.9 and feet.z > -8.85 and feet.z < -3.1


func _observe_window(feet: Vector3, delta: float) -> void:
	if not GameState.day1_routine.get("night_door_checked", false) or GameState.day1_routine.get("night_window_seen", false):
		return
	var in_room: bool = _bedroom(feet) and not player.is_fading and player.can_move and not player.is_world_hud_masked()
	if not in_room:
		if _window_beat == WindowBeat.FACE:
			_finish_window_check()
		else:
			_reset_window_visit()
		return
	var range_xz := Vector2(feet.x - window.global_position.x, feet.z - window.global_position.z).length()
	var at_window := range_xz <= 1.40
	var camera := get_viewport().get_camera_3d()
	var glass_in_view := _window_visible(camera, _glass.to_global(Vector3(0, 0, -.05)), .56)
	if _window_beat == WindowBeat.WAITING:
		_sound(WINDOW_PANE, WINDOW_KNOCK, 1.09, -7.0, 14.0, 3.3)
		_heard_knock = true
		_qa_mark("bedroom-first-knock")
		_window_beat = WindowBeat.WATCHING
		_show_porch_demoness()
		_knock_delay = 6.4
		_sync_night_objective()
		_refresh_curtains()
		return
	if _window_beat == WindowBeat.WATCHING:
		_knock_delay -= delta
		if _knock_delay <= 0.0:
			_knock_delay = 6.4
			_sound(WINDOW_PANE, WINDOW_KNOCK, 1.09, -7.0, 14.0, 3.3)
		var far_face := _night_demoness.eye_point()
		if _window_visible(camera, far_face, .56) or _window_visible(camera, _porch_boots + Vector3.UP * 1.25, .56):
			_window_glimpse += delta
		else:
			_window_glimpse = 0.0
		if _window_glimpse >= .52:
			if not GameState.day1_routine.get("woman_bedroom_distant_seen", false):
				_qa_mark("bedroom-porch-seen")
			GameState.day1_routine["woman_bedroom_distant_seen"] = true
		if at_window and glass_in_view and GameState.day1_routine.get("woman_bedroom_distant_seen", false):
			_qa_mark("bedroom-empty-glass")
			_window_beat = WindowBeat.EMPTY_GLASS
			_empty_window_time = 0.0
			_night_demoness.prepare_reveal()
			$PassingLight.hide()
		elif at_window:
			_near_window_time += delta
			if _near_window_time >= 7.2:
				# A player checking the frame from the side still progresses.
				# Never play the close face or its laugh as a timeout reward.
				_finish_window_check()
			elif _near_window_time >= 2.8 and _near_window_time - delta < 2.8:
				_refresh_curtains()
		else:
			_near_window_time = 0.0
		return
	if _window_beat == WindowBeat.EMPTY_GLASS:
		if at_window and glass_in_view:
			_empty_window_time += delta
			if _empty_window_time >= EMPTY_GLASS_BEAT:
				_begin_window_face()
		else:
			_empty_window_time = 0.0
			if at_window:
				_near_window_time += delta
				if _near_window_time >= 7.2:
					_finish_window_check()
				elif _near_window_time >= 2.8 and _near_window_time - delta < 2.8:
					_refresh_curtains()
		return
	if _window_beat == WindowBeat.FACE:
		_close_beat_age += delta
		_close_face.play_at(_close_beat_age)
		# The synchronized scare is fired once on reveal. Only actual eye
		# contact, not hearing the sting, records a sighting for the Red Room.
		var eyes_in_view := _window_visible(camera, _close_face.eye_point(), .60)
		if at_window and eyes_in_view:
			_close_seen_for += delta
			if _close_seen_for >= .16:
				GameState.day1_routine["woman_bedroom_seen"] = true
		else:
			_close_seen_for = 0.0
		if _close_beat_age >= NightDemoness.CLOSE_LENGTH:
			_finish_window_check()


func _window_visible(camera: Camera3D, point: Vector3, minimum_dot: float) -> bool:
	if _curtains.visible or not camera or not camera.is_position_in_frustum(point):
		return false
	var direction := camera.global_position.direction_to(point)
	if -camera.global_basis.z.dot(direction) < minimum_dot:
		return false
	# The segment must cross this exact glazing in the gap between the
	# jambs and the gathered linen, never merely be aimed at the right XYZ.
	var origin := _glass.to_local(camera.global_position)
	var end := _glass.to_local(point)
	if origin.z <= .0125 or end.z >= -.0125:
		return false
	var through := origin.lerp(end, origin.z / (origin.z - end.z))
	if absf(through.x) > .91 or absf(through.y) > .77:
		return false
	var query := PhysicsRayQueryParameters3D.create(camera.global_position, point, 1, [player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()


func _reset_window_visit() -> void:
	if _window_beat == WindowBeat.WAITING or _window_beat == WindowBeat.DONE:
		return
	_window_beat = WindowBeat.WAITING
	_window_glimpse = 0.0
	_near_window_time = 0.0
	_heard_knock = false
	if is_instance_valid(_night_demoness):
		_night_demoness.conceal()
	$PassingLight.hide()
	_refresh_curtains()


func _show_porch_demoness() -> void:
	if not is_instance_valid(_night_demoness):
		_night_demoness = WINDOW_BUST.instantiate() as NightDemoness
		add_child(_night_demoness)
		_night_demoness.global_transform = _glass.global_transform
	_night_demoness.show_porch(_porch_boots)
	figure.hide()
	$PassingLight.show()


func _begin_window_face() -> void:
	_window_beat = WindowBeat.FACE
	_close_beat_age = 0.0
	_close_seen_for = 0.0
	_qa_mark("bedroom-close-face")
	_close_face = _night_demoness
	_close_face.reveal()
	# The glance has already crossed the same physical aperture; no timed
	# volume ramp, camera lock or delayed reward if the player looked away.
	_scare_played = true
	_sound(WINDOW_PANE, Cues.STING, 1.07, -10.0, 7.0, 2.2)
	_sound(WINDOW_PANE, LAUGH, 1.05, -14.5, 9.0, 2.7)
	_refresh_curtains()


func _finish_window_check() -> void:
	_qa_mark("bedroom-window-resolved")
	_window_beat = WindowBeat.DONE
	figure.hide()
	$PassingLight.hide()
	if is_instance_valid(_close_face) and _close_face._deposit > .003:
		_window_condensate = _close_face
		_close_face.leave_breath()
	elif is_instance_valid(_night_demoness):
		_night_demoness.conceal()
		_night_demoness.queue_free()
	_close_face = null
	_night_demoness = null
	GameState.day1_routine["night_window_seen"] = true
	_refresh_curtains()
	_sync_night_objective()


func _prepare_night_glazing() -> void:
	# Darken only the bedroom's actual north pane. No sky, weather, bath
	# lantern, postprocess, or exposure changes are needed for this view.
	_clear_glazing = _glass.material_override
	_night_glazing = (_glass.mesh.surface_get_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
	_night_glazing.resource_name = "North bedroom glass at night"
	_night_glazing.albedo_color = Color(.065,.083,.124,.57)
	_night_glazing.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_night_glazing.render_priority = 1


func _make_curtains() -> void:
	_curtains = Node3D.new()
	_curtains.name = "BedroomDrawnCurtains"
	add_child(_curtains)
	_curtains.global_position = Vector3(12.0, 1.785, -8.685)
	var fabric := StandardMaterial3D.new()
	fabric.albedo_texture = preload("res://assets/textures/psx_chapel_finish/linen.png")
	fabric.albedo_color = Color(.49, .38, .335)
	fabric.normal_enabled = true
	fabric.normal_texture = preload("res://assets/textures/psx_chapel_finish/linen_n.png")
	fabric.normal_scale = .23
	fabric.roughness = .92
	fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	fabric.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	for i in 2:
		var ribbon := SurfaceTool.new()
		ribbon.begin(Mesh.PRIMITIVE_TRIANGLES)
		for band in 30:
			for index in [Vector2i(band,0),Vector2i(band,1),Vector2i(band+1,0),Vector2i(band+1,0),Vector2i(band,1),Vector2i(band+1,1)]:
				var u: float = index.x / 30.0
				var v: float = float(index.y)
				ribbon.set_uv(Vector2(u, v))
				ribbon.add_vertex(Vector3(u - .5, (.5 - v) * 1.88 + v * .026 * sin(u * TAU * 6.0), .056 * sin(u * TAU * 6.0)))
		ribbon.generate_normals()
		ribbon.generate_tangents()
		var leaf := MeshInstance3D.new()
		leaf.mesh = ribbon.commit()
		leaf.material_override = fabric
		_curtains.add_child(leaf)
		_panels.append(leaf)
	_set_curtain_progress(0.0)
	_curtain_action = CurtainInteract.new()
	_curtain_action.name = "DrawBedroomCurtains"
	_curtain_action.director = self
	# A fixed layer-2 target behind the closest reachable head position.
	# Prompt availability is authoritative; never defer a collision layer
	# flip and leave a restore or first E racing the physics broadphase.
	_curtain_action.collision_layer = 2
	_curtain_action.collision_mask = 0
	add_child(_curtain_action)
	_curtain_action.global_position = CURTAIN_POS
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.02, 1.48, .105)
	shape.shape = box
	_curtain_action.add_child(shape)


func curtain_prompt() -> String:
	if not _day1_night() or _closing:
		return ""
	if GameState.day1_routine.get("night_window_seen", false) and not GameState.day1_routine.get("night_curtains_closed", false):
		return "[E] Задёрнуть шторы"
	if _heard_knock and _near_window_time >= 2.8 and _window_beat in [WindowBeat.WATCHING, WindowBeat.EMPTY_GLASS]:
		return "[E] Проверить окно"
	return ""


func interact_with_curtains() -> void:
	var prompt := curtain_prompt()
	if prompt == "[E] Проверить окно":
		_finish_window_check()
		player.lock_interact_until_released()
		return
	if prompt == "[E] Задёрнуть шторы":
		close_day1_curtains()


func close_day1_curtains() -> void:
	if curtain_prompt() != "[E] Задёрнуть шторы":
		return
	_qa_mark("bedroom-curtains")
	_closing = true
	_refresh_curtains()
	_sound(CURTAIN_POS, CURTAIN_SOUND, 1.05, -9.0, 8.0, 2.3)
	_curtain_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_curtain_tween.tween_method(_set_curtain_progress, 0.0, 1.0, .92)
	_curtain_tween.tween_callback(_finish_closing_curtains)


func _finish_closing_curtains() -> void:
	_curtain_tween = null
	_closing = false
	if _day1_night():
		GameState.day1_routine["night_curtains_closed"] = true
		_sync_night_objective()
	_refresh_curtains()


func _set_curtain_progress(t: float) -> void:
	for i in _panels.size():
		var side := -1.0 if i == 0 else 1.0
		_panels[i].position.x = side * lerpf(1.07, .565, t)
		_panels[i].scale.x = lerpf(.28, 1.15, t)
	if _beam:
		# Do not restore the authored daytime peak during a night cutscene.
		# The phase controller owns the unobstructed sky; curtains only filter it.
		var previous := float(_beam.get_meta(&"window_curtain_transmission",1.0))
		var sky := float(_beam.get_meta(&"window_phase_energy",_beam.light_energy/maxf(previous,.001)))
		var transmission := lerpf(1.0,.10,t)
		_beam.set_meta(&"window_curtain_transmission",transmission)
		_beam.light_energy = sky*transmission
		_beam.visible = _beam.light_energy > .0001


func _refresh_curtains() -> void:
	_curtains.visible = _day1_night() and (_closing or GameState.day1_routine.get("night_curtains_closed", false))


func _cleanup_night() -> void:
	if is_instance_valid(_window_condensate):
		_window_condensate.queue_free()
	_window_condensate = null
	if _curtain_tween:
		_curtain_tween.kill()
		_curtain_tween = null
	_closing = false
	_set_curtain_progress(0.0)
	if is_instance_valid(_night_demoness):
		_night_demoness.queue_free()
	_night_demoness = null
	_close_face = null
	_scare_played = false
	_glass.material_override = _clear_glazing
	_window_beat = WindowBeat.WAITING
	_window_glimpse = 0.0
	_near_window_time = 0.0
	_heard_knock = false
	if _entrance and _entrance.story_open_requested == day1_door_checked:
		_entrance.story_open_requested = Callable()
		_entrance.story_interact_prompt = ""
	$PassingLight.hide()
	figure.hide()


func _update_day_stranger(feet: Vector3, delta: float) -> void:
	var day := GameState.day
	var relevant := day in [1, 2, 3] and GameState.phase == GameState.Phase.DAY
	_day_tracks.visible = relevant
	if not relevant:
		return
	if _track_day != day:
		_track_day = day
		for mark in _day_tracks.get_children():
			mark.queue_free()
		_build_story_tracks(day)
	if day != 1 or not GameState.day1_routine.get("schedule_read", false):
		return
	var range_to_prints := feet.distance_to(TRACKS_AT_FENCE)
	if range_to_prints < 5.5 and not GameState.day1_routine.get("yard_tracks_seen", false) and player.can_move and not player.has_active_hint():
		GameState.day1_routine["yard_tracks_seen"] = true
		player.show_temp_hint("Кто-то приходил ночью?", 2.35, false, ThoughtUI.HERO_THOUGHT)
	if _yard_exiting:
		return
	figure.global_position = YARD_WOMAN
	figure.visible = range_to_prints < 15.0 and not GameState.day1_routine.get("yard_woman_departed", false)
	if not figure.visible:
		_yard_figure_view = 0.0
		return
	var camera := get_viewport().get_camera_3d()
	var target := YARD_WOMAN + Vector3.UP * .37
	var sight := preload("res://scenes/events/day_01/day1_stranger.gd")
	var fence := get_node_or_null("../Двор/Ограда/Colliders") as StaticBody3D
	if player.can_move and not player.is_fading and sight.gazing(camera, target, .88) \
			and sight.visible_from(get_world_3d(), camera.global_position, target, player.get_rid(), fence):
		_yard_figure_view += delta
		if _yard_figure_view >= .30:
			GameState.day1_routine["woman_yard_seen"] = true
	else:
		_yard_figure_view = 0.0
	# Once approached, she slips off the lane rather than disappearing in
	# response to the player passing the yard without looking.
	if range_to_prints < 2.65 and GameState.day1_routine.get("woman_yard_seen", false):
		GameState.day1_routine["yard_woman_departed"] = true
		_yard_exiting = true
		var exit := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		exit.tween_property(figure, "global_position", YARD_WOMAN + Vector3(1.8,0,-1.8), .7)
		exit.tween_callback(func() -> void:
			_yard_exiting = false
			if GameState.day == 1 and GameState.phase == GameState.Phase.DAY:
				figure.hide())


func _build_story_tracks(day: int) -> void:
	var snow := preload("res://assets/materials/grounds/pressed_trace.tres")
	var mesh := CylinderMesh.new()
	mesh.top_radius = .5
	mesh.bottom_radius = .5
	mesh.radial_segments = 7
	mesh.rings = 1
	mesh.material = snow
	var paths: Array[Vector2]
	match day:
		1: paths = [Vector2(29.2,-19.55), Vector2(24.3,-18.88)]
		2: paths = [Vector2(23.6,-8.20), Vector2(19.05,-7.05), Vector2(15.43,-6.3)]
		_: paths = [Vector2(3.3,20.1), Vector2(2.2,16.5), Vector2(.15,12.43)]
	for i in paths.size() - 1:
		var origin := paths[i]
		var direction := origin.direction_to(paths[i+1])
		for j in int(origin.distance_to(paths[i+1]) / .59):
			var point := origin + direction * (.15 + j * .59) + direction.orthogonal() * (.12 if j % 2 else -.12)
			_add_print(mesh, point, direction, j % 2 == 0, _day_tracks)


func begin_ladder_reveal() -> void:
	if _roof_seen:
		return
	_roof_seen = true
	_ladder_reveal = true
	Cues.scare(self,.81)
	figure.global_position = _porch_position
	figure.visible = true
	_sound(portal.global_position, preload("res://assets/audio/foley_b/roof_bath_creak.ogg"), 0.95, -17.0, 35.0)


func update_ladder_reveal(elapsed: float) -> void:
	if not _ladder_reveal:
		return
	var snow_y := _porch_position.y - 0.52
	var turn := Vector3(9.60, snow_y + .23, -18.0)
	var foot := get_node("../Двор/Леса/ScaffoldFoot") as Marker3D
	var end := Vector3(foot.global_position.x + .62, snow_y + .23, foot.global_position.z - .72)
	if elapsed < 2.05:
		figure.global_position = _porch_position.lerp(turn, smoothstep(.25, 2.05, elapsed))
	else:
		figure.global_position = turn.lerp(end, smoothstep(2.05, 6.6, elapsed))


func play_ladder_pressure() -> void:
	if _ladder_reveal and figure.visible:
		_sound(figure.global_position, WOOD_CREAK, .93, -13.0, 28.0)


func play_cross_cue() -> void:
	_sound(portal.global_position, CROSS_CUE, .95, -12.0, 42.0, 18.0)


func _inspect_mitten(actor: Node) -> void:
	if not mitten.visible or not is_instance_valid(actor) or not actor.has_method("show_temp_hint"):
		return
	actor.show_temp_hint("Варежка того мальчишки… Так и не забрал." if not _mitten_seen else "Варежка всё ещё холодная.", 3.5)
	_mitten_seen = true


func end_ladder_reveal() -> void:
	if not _ladder_reveal:
		return
	_ladder_reveal = false
	figure.visible = false
	figure.global_position = _porch_position


func _set_door_open(open: bool) -> void:
	var door := portal.get_node("Door") as Node3D
	var handle := portal.get_node("Handle") as Node3D
	if _door_tween:
		_door_tween.kill()
	if not open:
		door.transform = _closed_door
		handle.transform = _closed_handle
		$DoorDark.hide()
		return
	$DoorDark.show()
	var pivot := _closed_door.origin - Vector3(0.48, 0, 0)
	_door_tween = create_tween()
	_door_tween.tween_method(func(angle: float):
		var swing := Basis(Vector3.UP, angle)
		door.transform = Transform3D(swing * _closed_door.basis, pivot + swing * (_closed_door.origin - pivot))
		handle.transform = Transform3D(swing * _closed_handle.basis, pivot + swing * (_closed_handle.origin - pivot))
	, 0.0, -1.3, 0.95)


func _sound(point: Vector3, stream: AudioStream, pitch: float, db: float, distance: float, unit := 7.0) -> void:
	var audio := AudioStreamPlayer3D.new()
	audio.stream = stream
	audio.pitch_scale = pitch
	audio.volume_db = db
	audio.unit_size = unit
	audio.max_distance = distance
	add_child(audio)
	audio.global_position = point
	audio.finished.connect(audio.queue_free)
	audio.play()


func _build_tracks() -> void:
	_trail_built = true
	var snow := preload("res://assets/materials/grounds/pressed_trace.tres")
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.5
	mesh.bottom_radius = 0.5
	mesh.radial_segments = 7
	mesh.rings = 1
	mesh.material = snow
	for path in [
		[Vector2(12.02, -19.22), Vector2(12.7, -16.3), Vector2(16.15, -12.1)],
		[Vector2(16.4, -3.1), Vector2(16.45, 3.85), Vector2(7.9, 4.32)],
		[Vector2(-2.2, 14.4), Vector2(-0.72, 13.0)],
	]:
		var step := 0
		for i in path.size() - 1:
			var start: Vector2 = path[i]
			var end: Vector2 = path[i + 1]
			var direction := start.direction_to(end)
			var normal := direction.orthogonal()
			for j in int(start.distance_to(end) / 0.64):
				var pos := start + direction * j * 0.64 + normal * (0.11 if step % 2 else -0.11)
				_add_print(mesh, pos, direction, step % 2 == 0)
				step += 1


func _add_print(mesh: Mesh, pos: Vector2, direction: Vector2, left: bool, parent: Node3D = null) -> void:
	var point := Vector3(pos.x, -0.2, pos.y)
	var query := PhysicsRayQueryParameters3D.create(point + Vector3.UP * 0.65, point - Vector3.UP * 0.12, 1, [player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty() or hit.normal.y < 0.7:
		return
	var forward := Vector3(direction.x, 0, direction.y)
	var side := forward.cross(Vector3.UP) * (1.0 if left else -1.0)
	for part in [
		[Vector3(0.104, 0.005, 0.14), Vector3.ZERO],
		[Vector3(0.072, 0.005, 0.095), -forward * 0.099],
		[Vector3(0.039, 0.005, 0.043), forward * 0.091 + side * 0.037],
		[Vector3(0.069, 0.005, 0.028), forward * 0.078 - side * 0.021],
	]:
		var mark := MeshInstance3D.new()
		mark.mesh = mesh
		mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		(parent if parent else $BareTracks).add_child(mark)
		mark.global_transform = Transform3D(Basis(Vector3.UP, atan2(direction.x, direction.y)) * Basis.from_scale(part[0]), hit.position + part[1] + Vector3.UP * 0.008)


func _qa_mark(label: String) -> void:
	if OS.get_environment("XMAS_QA_CAPTURE") == "1":
		print("QA_MARK ", Engine.get_process_frames(), " ", label)
