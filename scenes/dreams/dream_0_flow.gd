extends "res://scenes/dreams/dream_base.gd"
## Local player/camera/scoring flow: this dream never mutates the main game until
## the handoff from its finale to the existing DreamBase return to morning.

signal stairwell_exited
signal stage_changed(stage_name: String)
signal finale_flash(beat: StringName)
enum Stage { INTRO, CASH, EXIT, WALK, MEET, GARAGE, WAKE, DIG, REVEAL, TRAIL, AXE, CHOP, FALL, MEMORY, ANGEL, VOID_WALK, SEATED, FINAL_DROP, END }
const Cues := preload("res://scripts/game_cues.gd")
const UI := preload("res://scenes/ui/tape_ui.gd")
const BALLOON := preload("res://scenes/ui/confession_balloon.tscn")
const PROP := preload("res://scenes/dreams/dream_0/interactable.gd")
const DREAM_DISTORT := preload("res://assets/shaders/dream_tape_fx.gdshader")
const DAWN := preload("res://scenes/dreams/dream_0/dawn_effect.gd")
## Can be set off per Dream 1 scene without changing the shared safe handoff.
@export var stylized_dawn := true

const FINALE_ROOM := preload("res://scenes/dreams/dream_0/finale_room.gd")
const ANGELESSA_DIALOGUE := "res://data/dialogues/dream_1_angelessa.dialogue"
const GARAGE_DIALOGUE := preload("res://data/dialogues/dream_1_garage.dialogue")
const WIFE_LINE := "Всё лежишь... Так весь Новый год пропустишь, лёжа на диване. Я деньги положила на тумбочку, возьми их и ёлку купи, да мандаринов захвати."
const CLEARING_LINE := "Вот в самый раз... и топорик рядом.. как странно"
const GOALS := {
	Stage.CASH: "Возьмите деньги со стола",
	Stage.WALK: "Найти магазин",
	Stage.DIG: "Поищите деньги в сугробе рядом",
	Stage.TRAIL: "Найти елку в лесу",
	Stage.AXE: "Возьмите топор у пня",
	Stage.CHOP: "Срубите ёлку",
}
const PAPER := preload("res://assets/audio/foley_b/paper_fold.ogg")
const HALL_DOOR := preload("res://assets/audio/foley_b/door_inner_open.ogg")
const SNOW_BRUSH := preload("res://assets/audio/foley_b/snow_weight.ogg")
const AXE_PICKUP := preload("res://assets/audio/foley_b/branch_lift.ogg")
const WIND := preload("res://assets/audio/foley_b/wind_forest.ogg")
const DREAM_GARAGE := preload("res://assets/audio/story_a/threshold_chord.ogg")

@export_enum("Intro", "Walk", "Wake", "Axe") var debug_start: int = 0

@onready var apartment: Node3D = $Apartment
@onready var yard: Node3D = $Yard
@onready var approach: Node3D = $Approach
@onready var story_camera: Camera3D = $StoryCamera
@onready var tree_interact: StaticBody3D = $TreeInteract

var stage: Stage = Stage.INTRO
var garage_branch := -1
var money_taken := false
var axe_taken := false
var _input_armed := false
var _run_id := 0
var _camera_tween: Tween
var _fade_tween: Tween
var _outdoor: Environment
var _indoors: Environment
var _after: Environment
var _mist: MeshInstance3D
const LOCAL_AIR := preload("res://scenes/environment/atmosphere_reset/local_scatter.gd")
var _garage_air: MeshInstance3D
var _mist_material: ShaderMaterial
var _residential_environment: Environment
var _fade: ColorRect
var _warp: ColorRect
var _warp_copy: BackBufferCopy
var _warp_material: ShaderMaterial
var _warp_amount := 0.0
var _tape_amount := 0.0
var _tape_phase := 0.0
var _tape_tween: Tween
var _walk_camera: Camera3D
var _head: Node3D
var _cash: StaticBody3D
var _exit: StaticBody3D
var _drift: StaticBody3D
var _axe: StaticBody3D
var _bottle: Node3D
var _axe_visual: Node3D
var _meet_area: Area3D
var _tunnel_passed := false
var _lamp: Light3D
var _wind: AudioStreamPlayer
var _wind_outdoors_db := -26.0
var _wind_stair: Node3D
var _wind_garage_end: Node3D
var _shovel: AudioStreamPlayer3D
var _walking_fov := 75.0
var _roll_phase := 0.0
var _outer_open := false
var _in_stairwell := false
var _clearing_grade := 0.0
var _outside_live := false
var _sets_initialized := false
var _room_live := false
var _after_garage_world := false
var _first_exit_done := false
var _bottle_revealed := false
var _early_forest_cues: Dictionary = {}

const MEET_CALL_FAR := 12.0
const MEET_CALL_NEAR := 8.0
const MEET_REARM := 13.5
const MEET_COOLDOWN := 8.0
const MEET_AUTO_REACH := 8.0
const MEET_RETRY_DELAY := .75
# The natural street between garages and service building spans x13.6..24 at z36.75.
const MEET_TRIGGER_CENTER := Vector3(18.8, 1.4, 36.75)
const MEET_TRIGGER_SIZE := Vector3(10.4, 3.8, 1.3)
const CAMERA_PAD := .10
# An existing localized foley cue; no invented dialogue/voice recording.
const MEET_SHUFFLE := preload("res://assets/audio/foley_b/step_snow_02.ogg")
var _meet_clock := 0.0
var _meet_last_call := -100.0
var _meet_called := false
var _meet_consumed := false
var _meet_retry := 0.0
var _meet_geometric_fallback_logged := false
var _meet_cut_start := false
var _meet_use_player_view := false
var _meet_frame: Transform3D
var _garage_steps: Array[Dictionary] = []
var _camera_blocker_notes: Dictionary = {}
var _garage_diagnostics_issued := false


var _sleep_nodes: Dictionary = {}
var _finale_room: Node3D
var _void_walk_camera: Camera3D
var _flash_tween: Tween
var _church_warm_cache: PackedScene
var _church_requested := false
var _wake_retry_ready := false
var _wake_commit: Callable


func _ready() -> void:
	super._ready()
	_head = _player.get_node("Head")
	_walk_camera = _player.get_node("Camera3D")
	_init_environments()
	_install_kitchen_window_air()
	_setup_forest_needles()
	_install_garage_practical()
	_build_ui()
	_install_interactions()
	_player.set_dream_conventions(true, true)
	_lock(true)
	_player.set_hud_suppressed(false)
	_switch_set(true, false, false)
	_set_stage(Stage.INTRO)
	_player.crosshair.hide()
	# The pre-roll shot and CRT are in the same local frame as the furniture.
	var tv := apartment.get_node("TV") as Node3D
	var screen := tv.to_global(Vector3(0., .78, .29))
	_set_story_camera(_looking_from(tv.to_global(Vector3(.02, .80, .86)), screen))
	_boot.call_deferred()


func _boot() -> void:
	# DebugMenu applies scene flags after changing to the scene. Keep the first
	# shot paused for that handoff, with no overlapping narration or animation.
	await _seconds(0.28)
	if stage != Stage.INTRO:
		return
	if tree_interact.auto_play_cutscene:
		tree_interact._check_start()
		return
	if debug_start > 0:
		_check_start()
		return
	await _introduction(_run_id)


func _check_start() -> void:
	if stage != Stage.INTRO or debug_start == 0:
		return
	_run_id += 1
	match debug_start:
		1:
			money_taken = true
			_switch_set(false, true, false)
			_set_stage(Stage.WALK)
			_enter_stairwell()
			_start_wind(-26.0)
			_unlock()
		2:
			_switch_set(false, true, false, true)
			_warp_player(_marker_transform(yard, "WakeSpawn"))
			_aim_player(_node_point(yard, "WakeLook", Vector3(20, 1.9, 21)))
			_set_stage(Stage.WAKE)
			_set_story_camera(_head.global_transform)
			_wake_beat(_run_id)
		3:
			_bottle_revealed = true # Explicit debug entry, not a gameplay bypass.
			_switch_set(false, false, true)
			_warp_player(Transform3D(Basis.IDENTITY, Vector3(-0.7, 0.035, -8.2)))
			_aim_player(_axe.global_position)
			_set_stage(Stage.AXE)
			_start_wind(-30.0)
			_unlock()


func prepare_fast_tree() -> void:
	_run_id += 1
	_cancel_camera()
	_lock(true)
	_set_black(0.0)
	_set_warp(0.0)
	_hide_hint()
	_switch_set(false, false, true)
	_warp_player(Transform3D(Basis.IDENTITY, Vector3(0.0, 0.07, -10.2)))
	_walk_camera.global_transform = _head.global_transform
	_walk_camera.make_current()
	_set_stage(Stage.FALL)
	$Approach/PineRim.hide()
	_mist.hide()
	$WorldEnvironment.environment = _outdoor


func _init_environments() -> void:
	var snowfall := $SnowParticles.process_material.duplicate() as ParticleProcessMaterial
	snowfall.emission_box_extents = Vector3(13.,.65,16.)
	$SnowParticles.process_material = snowfall
	_outdoor = $WorldEnvironment.environment
	LOCAL_AIR.apply_native_glow_fallback(_outdoor)
	_indoors = _outdoor.duplicate() as Environment
	# A sky used for the exterior should not be painted into the room.
	_indoors.background_mode = Environment.BG_COLOR
	_indoors.background_color = Color(.022,.032,.058)
	_indoors.fog_enabled = false
	_indoors.volumetric_fog_enabled = false
	# Keep the apartment and the authored whiteout/reveal intact. Scattering in
	# the winter air is less saturated than the blue moon which illuminates it.
	_outdoor.fog_light_color = Color(.22,.233,.251)
	_outdoor.fog_light_energy = .66
	_outdoor.volumetric_fog_albedo = Color(.87,.90,.94)
	const Air := preload("res://scripts/winter_air.gd")
	Air.bank($Forest, Vector3(-4,1.2,-18), Vector3(31,7,9), .39, true)
	Air.bank($Forest, Vector3(8,1.35,-15), Vector3(13,6,17), .28, true)
	Air.bank($Forest, Vector3(-7,.45,1), Vector3(13,4.3,23), .25, true)
	Air.bank($Forest, Vector3(-3,.17,-14.65), Vector3(14,1.7,3.4), .24, true)
	Air.bank($Forest, Vector3(5,.15,6), Vector3(9,2.5,11), .14)
	Air.bank(yard, Vector3(19,.3,55), Vector3(21,3.8,24), .086)
	Air.bank(yard, Vector3(21,.4,24), Vector3(19,2.4,9), .085)
	# No extra volumes, passes or per-frame textures. Share a small density
	# field only between the seven authored winter banks; preserve their masks.
	for space: Node3D in [$Forest, yard]:
		for child in space.get_children():
			if child is FogVolume and child.material is FogMaterial and not child.owner:
				var bank: FogMaterial = child.material
				bank.density_texture = preload("res://scenes/environment/parish_fog_grain.tres")
				bank.albedo = Color(.87,.90,.94)
				bank.emission = bank.emission.lerp(Color(bank.emission.get_luminance(),bank.emission.get_luminance(),bank.emission.get_luminance()),.64)
	_indoors.glow_enabled = true
	_indoors.glow_intensity = .29
	_indoors.tonemap_white = 1.0
	_indoors.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_indoors.ambient_light_color = Color(.42,.35,.32)
	_indoors.ambient_light_energy = .21
	_residential_environment = _outdoor.duplicate() as Environment
	_residential_environment.fog_density = .022
	_residential_environment.ambient_light_color = Color(.49,.55,.65)
	_residential_environment.ambient_light_energy = .19
	_residential_environment.fog_light_color = Color(.226,.242,.261)
	_residential_environment.fog_light_energy = .71
	_after = _outdoor.duplicate() as Environment
	# Distant silhouettes remain in the cold air. The view-opening shader,
	# not a background swap, thins the nearer fog along the ForestLook axis.
	_after.fog_density = .0215
	_after.ambient_light_color = Color(.425,.49,.60)
	_after.ambient_light_energy = .175
	_after.fog_light_color = Color(.185,.203,.22)
	_after.fog_light_energy = .60
	_mist_material = ShaderMaterial.new()
	_mist_material.shader = preload("res://scenes/dreams/dream_0/directional_mist.gdshader")
	_mist_material.render_priority = 112
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	_mist = MeshInstance3D.new()
	_mist.name = "YardMist"
	_mist.mesh = quad
	_mist.material_override = _mist_material
	_mist.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mist.extra_cull_margin = 16384.0
	_mist.hide()
	add_child(_mist)


func _install_kitchen_window_air() -> void:
	var kitchen := apartment.get_node_or_null("ServiceRooms/Kitchen") as Node3D
	if kitchen == null or not kitchen.has_node("Window") or not kitchen.has_node("KitchenDusk"):
		return
	var key := kitchen.get_node("KitchenDusk") as SpotLight3D
	# Dusk through the real pane is weak, and the optical volume follows
	# the same light axis; it cannot start on a different kitchen wall.
	var start := kitchen.to_local(key.global_position)
	var finish := kitchen.to_local(key.global_position-key.global_basis.z.normalized()*1.60)
	var ray := LOCAL_AIR.install(kitchen,&"KitchenApertureAir",start,finish,
		Vector2(.31,.36),Vector2(.54,.57),Color(.54,.62,.72),.024,.025,Vector2(3.0,5.6),Vector2(.30,.40))
	LOCAL_AIR.aperture_dust(ray,Vector2(.14,.14),Color(.55,.65,.76),6,1.60)


func _setup_forest_needles() -> void:
	const Needles := preload("res://scenes/dreams/dream_0/clearing_needle_finish.gd")
	Needles.apply($TreeInteract/TreeVisual/Spruce, [$Approach/ForestPassage, $Approach/PineRim, $Forest, $Yard/AfterLandscape])

func _install_interactions() -> void:
	_bind(apartment.get_node("Family/Child/Talk") as StaticBody3D, &"child")
	_cash = _bind(apartment.get_node("Cash") as StaticBody3D, &"cash")
	_exit = _bind(apartment.get_node("ExitDoor") as StaticBody3D, &"exit")
	_drift = _bind(yard.get_node("DigDrift") as StaticBody3D, &"dig")
	_bottle = yard.get_node("Bottle")
	_bottle.hide()
	_meet_area = yard.get_node("Residential/MeetArea")
	# The authored local passage Area3D owns automatic narrative entry.
	# Only the player is eligible; no E interaction is installed.
	_meet_area.collision_mask = 1
	_meet_area.monitoring = false
	# Replace the original broad 47m legacy stripe in this instance only.
	# A 1.3m deep, 3.8m high local box covers the whole new passage,
	# including running/jumping and entries with the camera turned away.
	_meet_area.global_position = MEET_TRIGGER_CENTER
	var trigger_box := BoxShape3D.new()
	trigger_box.size = MEET_TRIGGER_SIZE
	(_meet_area.get_node("Shape") as CollisionShape3D).shape = trigger_box
	_lamp = yard.get_node_or_null("Lamp/LampLight") as Light3D
	if not _lamp:
		_lamp = yard.get_node("Lamp").find_children("*", "Light3D", true, false).front() if not yard.get_node("Lamp").find_children("*", "Light3D", true, false).is_empty() else null
	_axe_visual = approach.get_node_or_null("AxePose") as Node3D
	var axe_body := approach.get_node_or_null("AxePickup") as StaticBody3D
	if not axe_body:
		axe_body = StaticBody3D.new()
		axe_body.name = "AxePickup"
		axe_body.collision_layer = 2
		axe_body.collision_mask = 0
		approach.add_child(axe_body)
		axe_body.global_position = _axe_visual.global_position if _axe_visual else Vector3(-1.6, 0.86, -11.0)
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(0.68, 0.49, 0.55)
		collision.shape = box
		axe_body.add_child(collision)
	_axe = _bind(axe_body, &"axe")


func _bind(body: StaticBody3D, key: StringName) -> StaticBody3D:
	body.set_script(PROP)
	body.setup(self, key)
	return body


func _build_ui() -> void:
	var fx_layer := CanvasLayer.new()
	fx_layer.name = "DreamWorldEffects"
	fx_layer.layer = -1
	add_child(fx_layer)
	_warp_copy = BackBufferCopy.new()
	_warp_copy.name = "OpticsScreenCopy"
	_warp_copy.copy_mode = BackBufferCopy.COPY_MODE_DISABLED
	fx_layer.add_child(_warp_copy)
	_warp = _full_rect(fx_layer)
	_warp_material = ShaderMaterial.new()
	_warp_material.shader = DREAM_DISTORT
	_warp.material = _warp_material
	_warp.hide()

	var fade_layer := CanvasLayer.new()
	fade_layer.name = "DreamFade"
	fade_layer.layer = 21
	add_child(fade_layer)
	_fade = _full_rect(fade_layer)
	_fade.color = Color(0, 0, 0, 0)
	_fade.hide()


func _full_rect(on_layer: CanvasLayer) -> ColorRect:
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	on_layer.add_child(rect)
	return rect


func _set_stage(next: Stage) -> void:
	stage = next
	if _mist_material:
		# Keep the low banks away from the axe during play and from the
		# authored fall/angel camera's own atmosphere choreography.
		_mist_material.set_shader_parameter(&"clearing_banks", next in [Stage.WALK, Stage.DIG, Stage.REVEAL, Stage.TRAIL, Stage.AXE, Stage.CHOP, Stage.FALL])
	_update_tape_profile()
	# The shop goal starts only after crossing the outside threshold.
	_player.set_dream_objective("" if next == Stage.WALK and not _first_exit_done else GOALS.get(next, ""))
	_refresh_meet_trigger()
	stage_changed.emit(Stage.keys()[next])


func _switch_set(in_room: bool, in_yard: bool, on_trail: bool, after_garage := false) -> void:
	# The author has two actual sets: apartment and the continuous outdoors.
	# GARAGE->WAKE changes only presentation. TRAIL never swaps geometry.
	var outside := in_yard or on_trail
	if not _sets_initialized or _room_live != in_room:
		_set_active(apartment, in_room)
		_room_live = in_room
	if not _sets_initialized or _outside_live != outside:
		_set_active(yard, outside)
		_set_active(approach, outside)
		_set_active($Floor, outside)
		_set_active($Forest, outside)
		_set_active(tree_interact, outside)
		$TreeGlow.visible = outside
		# Disable legacy *phase separators* after activation, not the whole
		# Residential subtree. Scene package must supply permanent edge support.
		for path: String in ["AfterBounds", "Residential/Boundaries/ShopBack",
				"AfterLandscape/ArchBlock",
				"AfterLandscape/HomeAfter"]:
			var retired := yard.get_node_or_null(path) as Node3D
			if retired:
				_set_active(retired, false)
		# Its woodline/dressing, unlike the two proxy buildings, is continuous.
		var wake_dressing := yard.get_node_or_null("AfterLandscape") as Node3D
		if wake_dressing:
			wake_dressing.visible = outside
			wake_dressing.process_mode = Node.PROCESS_MODE_INHERIT if outside else Node.PROCESS_MODE_DISABLED
		_outside_live = outside
	_sets_initialized = true
	# _set_active restores the authored mask; only WALK arms monitoring.
	_refresh_meet_trigger()
	if after_garage and not _after_garage_world:
		_after_garage_world = true
		_set_mist_opening(0.0)
		if yard.has_method("transition_after_garage"):
			yard.transition_after_garage()
		# Only the invitation actors leave the completed incident.
		var cast := yard.get_node_or_null("Residential/Companions") as Node3D
		if cast:
			_set_active(cast, false)
		var rim := yard.get_node_or_null("Residential/CompanionRim") as Node3D
		if rim:
			rim.hide()
	# Actual Environment fog and tree banks exist from the first outside frame.
	# The authored wake whiteout overlay remains a presentation effect only.
	_mist.visible = outside and _after_garage_world
	var moon := $MoonLight as DirectionalLight3D
	moon.visible = outside
	moon.light_energy = .16
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	$SnowParticles.visible = outside
	$SnowParticles.emitting = outside
	$SnowParticles.position = Vector3(14,8,32) if in_yard else Vector3(0,9,0)
	$SnowParticles.amount_ratio = .62 if _after_garage_world else .85
	$SnowParticles.speed_scale = .82 if _after_garage_world else 1.0
	_player.set_dream_conventions(true, in_room)
	$WorldEnvironment.environment = _indoors if in_room else (_after if _after_garage_world and outside else _residential_environment if outside else _outdoor)


func _set_active(node: Node3D, active: bool) -> void:
	node.visible = active
	node.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	# Capture every authored value *before* its first disabled write. An
	# inactive→active switch must never cache its own zero as the baseline.
	if node is CollisionObject3D:
		_mask_cached(node, &"collision_layer", active, 0)
		_mask_cached(node, &"collision_mask", active, 0)
		if node is Area3D:
			_mask_cached(node, &"monitoring", active, false)
			_mask_cached(node, &"monitorable", active, false)
	for child in node.find_children("*", "CollisionObject3D", true, false):
		_mask_cached(child, &"collision_layer", active, 0)
		_mask_cached(child, &"collision_mask", active, 0)
		if child is Area3D:
			_mask_cached(child, &"monitoring", active, false)
			_mask_cached(child, &"monitorable", active, false)
	for child in node.find_children("*", "CSGShape3D", true, false):
		_mask_cached(child, &"use_collision", active, false)
	for child in node.find_children("*", "GPUParticles3D", true, false):
		_mask_cached(child, &"emitting", active, false)
	for child in node.find_children("*", "CPUParticles3D", true, false):
		_mask_cached(child, &"emitting", active, false)
	for child in node.find_children("*", "AudioStreamPlayer3D", true, false):
		child.stream_paused = not active
	for child in node.find_children("*", "AudioStreamPlayer", true, false):
		child.stream_paused = not active


func _mask_cached(node: Node, key: StringName, active: bool, disabled: Variant) -> void:
	var original: Variant = _authored(node, key)
	node.set_deferred(key, original if active else disabled)


func _authored(node: Node, key: StringName) -> Variant:
	var id := str(node.get_instance_id()) + ":" + str(key)
	if not _sleep_nodes.has(id):
		_sleep_nodes[id] = node.get(key)
	return _sleep_nodes[id]


func _lock(locked: bool) -> void:
	_input_armed = false
	_player.can_move = not locked
	_player.set_look_enabled(not locked)
	_player.set_interaction_hidden(locked)
	_player.crosshair.visible = TapePreferences.aim and not locked and not _player.is_world_hud_masked()
	_player.velocity = Vector3.ZERO
	if not get_tree().paused:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func allows_locked_pause() -> bool:
	return _wake_retry_ready or stage not in [Stage.FINAL_DROP, Stage.END]


func set_player_locked(locked: bool) -> void:
	# DreamBase asks to unlock before changing scenes; keep this finale locked
	# until the next scene owns input, including the hidden interaction ray.
	if stage != Stage.END or locked:
		_lock(locked)


func _unlock() -> void:
	_walk_camera.global_transform = _head.global_transform
	_walk_camera.fov = _walking_fov
	_walk_camera.make_current()
	_lock(false)
	# Press used by the previous frame must not fall into a newly armed target.
	_input_armed = not Input.is_action_pressed("interact")


func _physics_process(delta: float) -> void:
	# END retry must accept a fresh E without re-enabling movement over a
	# floor whose collision was deliberately removed by the final drop.
	if _wake_retry_ready and not Input.is_action_pressed("interact"):
		_input_armed = true
	if _player.can_move and not _input_armed and not Input.is_action_pressed("interact"):
		_input_armed = true
	if not _outside_live or stage not in [Stage.WALK, Stage.DIG, Stage.TRAIL, Stage.AXE, Stage.CHOP]:
		return
	if not _player.can_move:
		return
	var feet: Vector3 = _player.global_position
	_update_entry_occupancy(feet)
	if stage == Stage.WALK and not _tunnel_passed and not _in_stairwell:
		var arch := yard.get_node_or_null("Residential/ArchBlock") as Node3D
		if arch:
			var local := arch.to_local(feet)
			if local.z < 1. and local.z > -5. and absf(local.x) < 1.7:
				_tunnel_passed = true
				_audio_at(preload("res://assets/audio/foley_b/door_inner_close.ogg"),arch.to_global(Vector3(0,1.6,5)),-8.)
				var lamp := arch.get_node_or_null("TunnelLamp") as OmniLight3D
				if lamp:
					var surge := lamp.create_tween()
					for energy in [.04,1.7,.0,.0,2.85]:
						surge.tween_property(lamp,"light_energy",energy,.095)
	# World-space flakes already in flight keep their trajectories.
	$SnowParticles.position = Vector3(feet.x,8.,feet.z-4.)
	_update_outdoor_grade(feet, delta)
	if stage == Stage.WALK:
		_update_meet_trigger(delta, feet)
		if stage != Stage.WALK:
			return
	if stage in [Stage.WALK, Stage.DIG] and not _early_forest_cues.has(stage):
		var cue := approach.get_node("ClearingCue") as Node3D
		if feet.z <= cue.global_position.z and absf(feet.x-cue.global_position.x) <= 5.5:
			_early_forest_cues[stage] = true
			# Reuse the current objective, do not author dialogue or block walking.
			say(GOALS[stage], 2.1)
	if stage == Stage.TRAIL and _bottle_revealed:
		_check_clearing_arrival()


func _update_entry_occupancy(feet: Vector3) -> void:
	var entry := yard.get_node("Residential/Entrance") as Node3D
	var local := entry.to_local(feet)
	if _in_stairwell:
		if not _outer_open and local.y < 1.65 and local.z < 2.25 and absf(local.x) < 1.12:
			_outer_open = true
			_audio_at(HALL_DOOR, entry.global_position, -19.0)
			create_tween().tween_property(entry.get_node("Hinge"), "rotation:y", 1.63, .39).set_trans(Tween.TRANS_SINE)
		if local.y < .65 and local.z < -3.14:
			_in_stairwell = false
			_player.set_dream_conventions(true, false)
			if stage == Stage.WALK and not _first_exit_done:
				_first_exit_done = true
				stairwell_exited.emit()
				_player.set_dream_objective(GOALS[Stage.WALK])
	elif local.y >= .95 and local.y <= 14.8 and local.z > -.08 and local.z < 6.65 and local.x > -3.75 and local.x < 4.8:
		# Actual opened door, floor and stair/lift stay alive after WAKE.
		# Re-entry changes acoustics/HUD, not the story or the music latch.
		_in_stairwell = true
		_player.set_dream_conventions(true, true)


func _update_outdoor_grade(feet: Vector3, delta: float) -> void:
	# Blend the existing clearing grade by position, in both directions.
	# Do not drive it during the authored tree/angel/finale shots.
	var target := 1.0-smoothstep(4.5,16.0,feet.z)
	_clearing_grade = lerpf(_clearing_grade, target, 1.0-exp(-delta/0.42))
	var env := _after if _after_garage_world else _residential_environment
	var normal_color := Color(.425,.49,.60) if _after_garage_world else Color(.49,.55,.65)
	env.ambient_light_energy = lerpf(.175 if _after_garage_world else .19, .104, _clearing_grade)
	env.ambient_light_color = normal_color.lerp(Color(.46,.49,.54), _clearing_grade)
	$MoonLight.light_energy = lerpf(.16, .093, _clearing_grade)
	$SnowParticles.amount_ratio = lerpf(.62 if _after_garage_world else .85, .94, _clearing_grade)


func _check_clearing_arrival() -> void:
	# The player can arrive from either side and look at the tree OR its stump.
	# Don't strand them in TRAIL if they walk by while watching the snow.
	var foot: Vector3 = _player.global_position
	var cue := approach.get_node("ClearingCue") as Marker3D
	if foot.z > cue.global_position.z or absf(foot.x - cue.global_position.x) > 5.5:
		return
	var view := get_viewport().get_camera_3d()
	var tree_view := tree_interact.global_position + Vector3.UP * 2.2
	var close := Vector2(foot.x - _axe.global_position.x, foot.z - _axe.global_position.z).length_squared() < 8.0
	close = close or foot.z < tree_interact.global_position.z - 1.0
	if close or (view and (_visible_point(view, _axe.global_position, _axe) or _visible_point(view, tree_view, tree_interact))):
		_set_stage(Stage.AXE)
		say(CLEARING_LINE, 2.05)


func _visible_point(cam: Camera3D, point: Vector3, target: Node) -> bool:
	if not cam.is_position_in_frustum(point):
		return false
	var p := point.lerp(cam.global_position, 0.007)
	var query := PhysicsRayQueryParameters3D.create(cam.global_position, p, 3, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty() or hit.collider == target


func can_chop_tree() -> bool:
	return stage == Stage.CHOP and _bottle_revealed and axe_taken and _input_armed and _player.can_move


func note_tree_fall() -> void:
	_set_stage(Stage.FALL)
	_hide_hint()
	_lock(true)


# Called only under the impact blackout. Keep the same Environment object
# that the tree cached for the under-branch and angel beats.
func cover_forest_lights() -> void:
	$Approach/PineRim.hide()
	_mist.hide()
	for child in $Forest.get_children():
		if child is FogVolume:
			child.hide()
	$MoonLight.light_energy = .20
	_set_tape_amount(0.0)


func note_memory_started() -> void:
	_set_stage(Stage.MEMORY)
	_request_church()


func _request_church() -> void:
	SceneHandoff.prepare_world_return(CHURCH_SCENE)
	if _church_requested or _church_warm_cache:
		return
	# Start loading the morning while the player is still reading. Hold the
	# result until DreamBase uses it, rather than blocking during the bell tail.
	_church_requested = SceneHandoff.request_world_return_base(CHURCH_SCENE)


func _keep_church_ready() -> void:
	if not _church_requested or _church_warm_cache:
		return
	match ResourceLoader.load_threaded_get_status(CHURCH_SCENE):
		ResourceLoader.THREAD_LOAD_LOADED:
			_church_warm_cache = ResourceLoader.load_threaded_get(CHURCH_SCENE) as PackedScene
			_church_requested = false
		ResourceLoader.THREAD_LOAD_FAILED, ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_church_requested = false


func flash_finale(beat: StringName) -> void:
	if _flash_tween and _flash_tween.is_running():
		_flash_tween.kill()
	var pitch := Color("#e5d8c3") if beat == &"forest" else Color("#d9ccba")
	_fade.color = pitch
	_fade.show()
	finale_flash.emit(beat)
	_flash_tween = create_tween()
	_flash_tween.tween_interval(.095)
	_flash_tween.tween_property(_fade, "color:a", 0.0, .83).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_flash_tween.tween_callback(func():
		_fade.color = Color(0.0, 0.0, 0.0, 0.0)
		_fade.hide())


func run_finale_void(forest_sequence: Node) -> void:
	if stage != Stage.ANGEL or is_instance_valid(_finale_room):
		return
	_lock(true)
	flash_finale(&"transfer")
	_cancel_camera()
	_stop_wind()
	forest_sequence.retire_forest_cutscene()
	_switch_set(false, false, false)
	$MoonLight.hide()
	$SnowParticles.emitting = false
	$SnowParticles.hide()
	_finale_room = FINALE_ROOM.new()
	_finale_room.name = "FinaleVoid"
	_finale_room.position = Vector3(0.0, 0.0, 175.0)
	add_child(_finale_room)
	_finale_room.create(_can_sit_finale, _sit_finale)
	$WorldEnvironment.environment = _finale_room.environment()
	var room_spawn: Vector3 = _finale_room.to_global(FINALE_ROOM.SPAWN)
	_warp_player(Transform3D(Basis.IDENTITY, room_spawn))
	_player.set_dream_conventions(true, true)
	_aim_player(_finale_room.to_global(Vector3(0.0, .56, 0.0)))
	# An actual camera on Head avoids the Phantom host briefly blending across
	# the 175 m set split. This camera is local to the void and never affects outdoors.
	_void_walk_camera = Camera3D.new()
	_void_walk_camera.name = "FinaleWalkCamera"
	_void_walk_camera.fov = _walking_fov
	_void_walk_camera.near = .035
	_void_walk_camera.far = 18.0
	_head.add_child(_void_walk_camera)
	_void_walk_camera.reset_physics_interpolation()
	_void_walk_camera.make_current()
	await _flash_tween.finished
	_set_stage(Stage.VOID_WALK)
	_lock(false)
	_input_armed = not Input.is_action_pressed("interact")


func _can_sit_finale() -> bool:
	if stage != Stage.VOID_WALK or not _input_armed or not _player.can_move:
		return false
	var offset: Vector3 = _finale_room.wood_chair.global_position - _player.global_position
	return Vector2(offset.x, offset.z).length_squared() <= 1.6 * 1.6


func _sit_finale() -> void:
	_keep_church_ready()
	if not _can_sit_finale():
		return
	_lock(true)
	_set_stage(Stage.SEATED)
	_sit_finale_beat.call_deferred(_run_id)


func _sit_finale_beat(run: int) -> void:
	_set_story_camera(_void_walk_camera.global_transform)
	var at: Vector3 = _finale_room.to_global(FINALE_ROOM.SEATED_EYE)
	var target: Vector3 = _finale_room.to_global(FINALE_ROOM.FOCUS)
	var seated_lens := create_tween()
	seated_lens.tween_property(story_camera, "fov", 64.0, .95).set_trans(Tween.TRANS_SINE)
	await _move_camera(_looking_from(at, target), .95)
	if not _still(run, Stage.SEATED):
		return
	flash_finale(&"seat")
	await _finale_room.reveal()
	if not _still(run, Stage.SEATED):
		return
	await get_tree().create_timer(.47,false).timeout
	var dialogue := load(ANGELESSA_DIALOGUE) as DialogueResource
	if dialogue:
		var balloon := DialogueManager.show_dialogue_balloon_scene(BALLOON, dialogue, "start")
		_finale_room.bind_angelessa_dialogue(balloon)
		while true:
			var ended: DialogueResource = await DialogueManager.dialogue_ended
			if ended == dialogue:
				break
	if not _still(run, Stage.SEATED):
		return
	_request_church() # A debug start can bypass the memory scene.
	_set_stage(Stage.FINAL_DROP)
	var dark := create_tween()
	dark.tween_interval(FINALE_ROOM.DROP_SECONDS - FINALE_ROOM.CLOSE_SECONDS - .025)
	if stylized_dawn:
		var closing := DAWN.close_material()
		dark.tween_callback(func():
			_fade.color = Color.WHITE
			_fade.material = closing
			_fade.show())
		dark.tween_method(func(value: float): closing.set_shader_parameter("progress", value),
			0.0, 1.0, FINALE_ROOM.CLOSE_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	else:
		dark.tween_method(_set_black, 0.0, 1.0, FINALE_ROOM.CLOSE_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _finale_room.drop(story_camera, _player)
	if _still(run, Stage.FINAL_DROP):
		# The local aperture has fully closed. The persistent cover takes
		# over opaque black before the dream and its CanvasLayer are freed.
		await finish_dream()


func note_angel_appeared() -> void:
	_set_stage(Stage.ANGEL)


func finish_dream() -> void:
	if stage == Stage.END:
		return
	_set_stage(Stage.END)
	var origin_day := GameState.day
	var origin_phase := GameState.phase
	_wake_commit = func():
		if GameState.day == origin_day and GameState.phase == origin_phase:
			GameState.advance_phase()
	await _try_wake()


func _unhandled_input(event: InputEvent) -> void:
	if not _wake_retry_ready or not _input_armed or event.is_echo() or not event.is_action_pressed(&"interact"):
		return
	get_viewport().set_input_as_handled()
	_wake_retry_ready = false
	_try_wake.call_deferred()


func _try_wake() -> void:
	_player.set_dream_objective("")
	_player.lock_interact_until_released()
	_lock(true)
	_request_church()
	# Consume an already completed prefetch now. Otherwise the shared
	# handoff takes over the same ticket and its bounded worker wait; the
	# dream must not independently collect it or wait on it indefinitely.
	_keep_church_ready()
	_church_requested = false
	var style := SceneHandoff.DREAM_DAWN if stylized_dawn else SceneHandoff.MORNING
	# END prevents replaying the finale, not retrying its handoff. Keep
	# the same covered shot while a competing transition releases it.
	var result := ERR_BUSY
	while result == ERR_BUSY and is_inside_tree() and get_tree().current_scene == self:
		result = await _handoff_to_morning(style)
		while result == ERR_BUSY and is_inside_tree() and SceneHandoff.busy:
			await get_tree().process_frame
	if result != OK and is_inside_tree() and get_tree().current_scene == self:
		_church_warm_cache = null
		_fade.material = null
		_set_black(0.0)
		_lock(true)
		_wake_retry_ready = true
		_player.set_dream_objective("Не удалось проснуться. [E] Повторить переход")


func _handoff_to_morning(style: StringName) -> Error:
	return await SceneHandoff.go(CHURCH_SCENE, style, _wake_commit, true, _church_warm_cache)


func can_use_prop(key: StringName) -> bool:
	if not _input_armed or not _player.can_move:
		return false
	match key:
		&"child": return stage in [Stage.CASH, Stage.EXIT]
		&"cash": return stage == Stage.CASH
		&"exit": return stage == Stage.EXIT and money_taken
		&"dig": return stage == Stage.DIG
		&"axe": return stage == Stage.AXE and _bottle_revealed
	return false


func use_prop(key: StringName) -> void:
	if not can_use_prop(key):
		return
	_input_armed = false
	match key:
		&"child":
			var run := _run_id
			_lock(true)
			await _say_and_wait("Папа, а Дед Мороз правда подарит подарки? Я себя весь год хорошо вела!", "Дочь")
			# As at the garage wake-up: Enter advances the line and is also jump.
			# The confirmation and its physics edge still belong to dialogue.
			while Input.is_action_pressed("ui_accept") or Input.is_action_pressed("interact"):
				await get_tree().physics_frame
				if run != _run_id or stage not in [Stage.CASH, Stage.EXIT]: return
			await get_tree().physics_frame
			if run == _run_id and stage in [Stage.CASH, Stage.EXIT]:
				_unlock()
		&"cash":
			money_taken = true
			_set_stage(Stage.EXIT)
			_set_active(_cash, false)
			_audio_at(PAPER, _cash.global_position, -15.0)
		&"exit":
			_set_stage(Stage.WALK)
			_lock(true)
			_leave_apartment.call_deferred(_run_id)
		&"dig":
			_set_stage(Stage.REVEAL)
			_lock(true)
			_reveal_bottle.call_deferred(_run_id)
		&"axe":
			axe_taken = true
			_set_stage(Stage.CHOP)
			_set_active(_axe, false)
			if _axe_visual:
				_axe_visual.hide()
			var glint := approach.get_node_or_null("AxeGlint") as Node3D
			if glint:
				glint.hide()
			_audio_at(AXE_PICKUP, _axe.global_position, -13.0)


func play_dig_sfx() -> void:
	if not can_use_prop(&"dig") or is_instance_valid(_shovel):
		return
	_shovel = _audio_at(SNOW_BRUSH, _drift.global_position, -13.0)


func stop_dig_sfx() -> void:
	if is_instance_valid(_shovel):
		_shovel.queue_free()
		_shovel = null


func _introduction(run: int) -> void:
	var tv := AudioStreamPlayer3D.new()
	tv.stream = preload("res://assets/audio/story_a/old_tv.wav")
	tv.volume_db = -7.
	tv.unit_size = 1.5
	apartment.get_node("TV").add_child(tv)
	tv.position = Vector3(0, .78, .34)
	tv.finished.connect(tv.queue_free)
	tv.play()
	var sofa := _marker_transform(apartment, "SofaView")
	var screen: Vector3 = tv.global_position
	await _move_camera(_looking_from(sofa.origin, screen), 4.15)
	if not _still(run, Stage.INTRO):
		return
	await _seconds(2.45)
	if not _still(run, Stage.INTRO):
		return
	var target := _node_point(apartment, "WifeLook", _head.global_position + Vector3(1.3, -0.17, -2.3))
	var entrance: Variant = apartment.call("play_wife_entrance") if apartment.has_method("play_wife_entrance") else null
	await _move_camera(_looking_from(story_camera.global_position, target), 1.05)
	if not _still(run, Stage.INTRO):
		return
	if entrance is Tween and entrance.is_running():
		await entrance.finished
	elif not entrance:
		await _seconds(1.2)
	if not _still(run, Stage.INTRO):
		return
	if apartment.has_method("wife_gesture"):
		apartment.wife_gesture()
	await _say_and_wait(WIFE_LINE, "Жена")
	if not _still(run, Stage.INTRO):
		return
	_warp_player(_marker_transform(apartment, "StandPoint"))
	_walking_fov = _walk_camera.fov
	await _move_camera(_head.global_transform, 0.63)
	if not _still(run, Stage.INTRO):
		return
	_set_stage(Stage.CASH)
	_unlock()


func _enter_stairwell() -> void:
	_in_stairwell = true
	_player.set_dream_conventions(true,true)
	_warp_player(_marker_transform(yard, "ExitSpawn"))
	_aim_player((yard.get_node("Residential/Entrance/StartLook") as Node3D).global_position)


func _leave_apartment(run: int) -> void:
	_audio_at(HALL_DOOR, _exit.global_position, -14.0)
	await _fade_to(1.0, 0.40)
	if not _still(run, Stage.WALK):
		return
	_switch_set(false, true, false)
	_enter_stairwell()
	_walk_camera.global_transform = _head.global_transform
	_walk_camera.make_current()
	_start_wind(-26.0)
	await _fade_to(0.0, 0.5)
	if _still(run, Stage.WALK):
		_unlock()


func _refresh_meet_trigger() -> void:
	if is_instance_valid(_meet_area):
		_meet_area.set_deferred("monitoring", _outside_live and stage == Stage.WALK and not _meet_consumed)


func _cast_point(member: Node3D) -> Vector3:
	return member.global_position + Vector3.UP * 1.42


func _cast_los(origin: Vector3, member: Node3D) -> bool:
	var point := _cast_point(member)
	var ray := PhysicsRayQueryParameters3D.create(origin, point, 3, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty():
		return true
	var collider := hit.get("collider") as Node
	return is_instance_valid(collider) and (collider == member or member.is_ancestor_of(collider))


func _meet_scan(feet: Vector3) -> Dictionary:
	var cast := yard.get_node_or_null("Residential/Companions") as Node3D
	var view := get_viewport().get_camera_3d()
	var actor: Node3D = null
	var nearest: Node3D = null
	var best := INF
	var distance := INF
	var audible := false
	var local_call := false
	if not cast or not cast.is_visible_in_tree() or view != _walk_camera:
		return {"actor":actor,"nearest":nearest,"distance":distance,"audible":false,"local_call":false}
	for name: String in ["Vasya", "Quiet", "Curly"]:
		var member := cast.get_node_or_null(name) as Node3D
		if not member:
			continue
		var point := _cast_point(member)
		var planar := Vector2(feet.x-point.x,feet.z-point.z).length()
		if planar < distance:
			distance = planar
			nearest = member
		# The call is spatial, not a prompt. Looking away cannot skip a
		# mandatory narrative trigger; a normal jump still counts as entry.
		var same_ground := absf(feet.y-member.global_position.y) <= 2.2
		if planar > MEET_REARM or not same_ground or not _cast_los(view.global_position, member):
			continue
		audible = audible or (planar >= MEET_CALL_NEAR and planar <= MEET_CALL_FAR)
		local_call = local_call or planar < MEET_CALL_NEAR
		if planar <= MEET_AUTO_REACH and planar < best:
			actor = member
			best = planar
	return {"actor":actor,"nearest":nearest,"distance":distance,"audible":audible,"local_call":local_call}


func _inside_live_meet_box(feet: Vector3) -> bool:
	var shape := _meet_area.get_node_or_null("Shape") as CollisionShape3D
	if not shape or shape.disabled:
		return false
	var box := shape.shape as BoxShape3D
	if not box:
		return false
	# Independent center-in-live-box fallback: if overlap cache has not yet
	# caught up to the real player body, still accept genuine path entry.
	# Center inside XZ, actual vertical body overlap, no broad legacy stripe.
	var local := shape.to_local(feet)
	var half := box.size*.5
	var player_shape := _player.get_node_or_null("CollisionShape3D") as CollisionShape3D
	var capsule := player_shape.shape as CapsuleShape3D if player_shape else null
	if not capsule:
		return false
	return absf(local.x) <= half.x and absf(local.z) <= half.z and local.y < half.y and local.y+capsule.height > -half.y


func _update_meet_trigger(delta: float, feet: Vector3) -> void:
	if _in_stairwell or _meet_consumed or not _first_exit_done:
		return
	_meet_retry = maxf(0.0, _meet_retry-delta)
	_meet_clock += delta
	var scan := _meet_scan(feet)
	if scan.distance > MEET_REARM:
		_meet_called = false
	if not _meet_called and _meet_clock-_meet_last_call >= MEET_COOLDOWN and (scan.audible or scan.local_call):
		_meet_called = true
		_meet_last_call = _meet_clock
		var cast := yard.get_node("Residential/Companions")
		if cast.has_method("play_invitation"):
			cast.play_invitation()
		_audio_at(MEET_SHUFFLE, cast.get_node("Vasya").global_position, -13.)
	# Physics overlap of the player's actual capsule in the mandatory
	# authored approach, independent of E, look direction or facing.
	if _meet_retry > 0.0 or not is_instance_valid(_meet_area):
		return
	var normal_overlap := _meet_area.monitoring and _meet_area.overlaps_body(_player)
	var geometric_overlap := _inside_live_meet_box(feet)
	if not normal_overlap and not geometric_overlap:
		return
	if scan.distance > MEET_AUTO_REACH:
		return
	# No remote or upper-floor capture. A normal ground jump is under this
	# limit; feet on the roofs/above the local courtyard cannot start it.
	var nearest := scan.nearest as Node3D
	if not is_instance_valid(nearest) or absf(feet.y-nearest.global_position.y)>1.65:
		return
	if not normal_overlap and geometric_overlap and not _meet_geometric_fallback_logged:
		_meet_geometric_fallback_logged = true
		print("Dream 0: live local meeting box fallback at ", feet)
	var member := scan.actor as Node3D
	if not is_instance_valid(member):
		# Off-axis/corner entry can be framed by a safe authored cut rather
		# than require the player to manually turn to a particular face.
		member = scan.nearest as Node3D
	if is_instance_valid(member):
		_accept_meeting(member)


func _note_camera_blocker(label: String, at: Vector3, hit: Dictionary) -> void:
	var collider := hit.get("collider") as Node
	var who := str(collider.get_path()) if is_instance_valid(collider) else str(hit.get("rid", "unknown"))
	var key := label + ":" + who
	if _camera_blocker_notes.has(key):
		return
	_camera_blocker_notes[key] = true
	print("Dream 0 camera rejected ", label, " at ", at, " collider ", who)


func _camera_segment_clear(a: Vector3, b: Vector3, label: String = "camera") -> bool:
	# A chain of overlapping spheres with radius CAMERA_PAD + half the
	# sample spacing completely covers the swept near-eye sphere. Actual
	# live physics, including generated/rotated bodies, decides every sample.
	# Unlike the old fraction-only cast, a rejected shot identifies the body.
	var length := a.distance_to(b)
	var count := maxi(1, ceili(length/.045))
	var sphere := SphereShape3D.new()
	sphere.radius = CAMERA_PAD + length/float(count)*.5
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = sphere
	query.collision_mask = 1
	query.exclude = [_player.get_rid()]
	var space := get_world_3d().direct_space_state
	for i in range(count+1):
		var at := a.lerp(b, float(i)/float(count))
		query.transform = Transform3D(Basis.IDENTITY, at)
		var hits := space.intersect_shape(query, 1)
		if not hits.is_empty():
			_note_camera_blocker(label, at, hits[0])
			return false
	return true


func _camera_ray_clear(at: Vector3, target: Vector3, label: String) -> bool:
	var end := target.lerp(at, .003)
	var ray := PhysicsRayQueryParameters3D.create(at, end, 1, [_player.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	if not hit.is_empty():
		_note_camera_blocker(label + " sightline", at, hit)
		return false
	return true


func _garage_marker(path: String, bay: Node3D, local_fallback: Vector3, look: Vector3) -> Transform3D:
	var marker := yard.get_node_or_null("Residential/" + path) as Marker3D
	var location := marker.global_position if marker else bay.to_global(local_fallback)
	return _looking_from(location, look)


func _prepare_meeting_camera(member: Node3D) -> void:
	# Meeting and garage are separate beats. A later rail can never suppress
	# the narrative trigger that the player has already physically entered.
	var origin := _walk_camera.global_transform
	var who := _cast_point(member)
	var framing := yard.get_node_or_null("Residential/MeetView") as Marker3D
	_meet_use_player_view = true
	_meet_cut_start = false
	_meet_frame = origin
	if framing and _camera_segment_clear(framing.global_position, framing.global_position, "meeting frame") and _cast_los(framing.global_position, member):
		_meet_frame = _looking_from(framing.global_position, _node_point(yard, "Residential/MeetLook", who))
		_meet_cut_start = not _camera_segment_clear(origin.origin, framing.global_position, "meeting approach")
		_meet_use_player_view = false
	elif _camera_segment_clear(origin.origin, origin.origin, "meeting current eye") and _cast_los(origin.origin, member):
		# Turn from the real player's safe position; no positional move.
		_meet_frame = _looking_from(origin.origin, who)
		_meet_use_player_view = false
	else:
		# No new shot can be verified: retain the actual player camera.
		print("Dream 0: meeting dialogue retains real player view; no safe authored framing")


func _choose_garage_shot(preferred: Transform3D, bay: Node3D, alternatives: Array[Vector3], look: Vector3, label: String) -> Dictionary:
	var candidates: Array[Transform3D] = [preferred]
	for local in alternatives:
		candidates.append(_looking_from(bay.to_global(local), look))
	for pose: Transform3D in candidates:
		if not _camera_segment_clear(pose.origin, pose.origin, label):
			continue
		if not _camera_ray_clear(pose.origin, look, label):
			continue
		return {"valid":true,"pose":pose}
	return {"valid":false}


func _prepare_garage_camera() -> void:
	_garage_steps.clear()
	var bay := yard.get_node("Residential/Garages/OpenTransitionBay") as Node3D
	# The live Godot bay's local +Z points toward its actual open front
	# (world +X here). Keep the entire rail bay-local, through the aperture.
	var look := bay.to_global(Vector3(0.,1.46,-1.18))
	var table: Vector3 = (bay.get_node("DrinkingInsert") as Marker3D).global_position
	# Keep the same look target while entering the box; the stale world
	# Mid/End markers could reverse the lens halfway through the beat.
	var start := _looking_from(bay.to_global(Vector3(0.,1.60,2.60)), look)
	var mid := _looking_from(bay.to_global(Vector3(.35,1.58,1.40)), look)
	var end := _looking_from(bay.to_global(Vector3(.04,1.52,.35)), look)
	var insert := _looking_from(bay.to_global(Vector3(.23,1.30,-.76)), table)
	var candidates: Array[Dictionary] = [
		_choose_garage_shot(start,bay,[Vector3(0.,1.60,2.60),Vector3(.35,1.60,2.30),Vector3(-.35,1.60,2.30)],look,"garage start"),
		_choose_garage_shot(mid,bay,[Vector3(0.,1.58,1.40),Vector3(-.35,1.58,1.40),Vector3(.35,1.58,1.70)],look,"garage middle"),
		_choose_garage_shot(end,bay,[Vector3(0.,1.52,.55),Vector3(-.35,1.52,.55),Vector3(.35,1.52,.55)],look,"garage threshold"),
		_choose_garage_shot(insert,bay,[Vector3(0.,1.30,-.65),Vector3(-.35,1.35,-.45),Vector3(.35,1.35,-.45)],table,"garage table")
	]
	var active := get_viewport().get_camera_3d()
	var prior: Transform3D = active.global_transform if is_instance_valid(active) else _walk_camera.global_transform
	var valid_count := 0
	for i in candidates.size():
		var shot: Dictionary = candidates[i]
		if shot.valid:
			valid_count += 1
			var pose: Transform3D = shot.pose
			shot["cut"] = not _camera_segment_clear(prior.origin, pose.origin, "garage segment %d" % i)
			prior = pose
		_garage_steps.append(shot)
	# If no new physical shot is valid, retain the real player-controlled
	# perspective (no fake garage image). Narrative fade/sound still runs.
	if valid_count == 0:
		_walk_camera.make_current()
	# Only validated poses selected; missing shots keep previous real view.
	print("Dream 0 garage camera plan: ", _garage_steps)


func _garage_camera_step(index: int, duration: float) -> void:
	if index >= _garage_steps.size() or not _garage_steps[index].valid:
		await _seconds(duration)
		return
	var shot: Dictionary = _garage_steps[index]
	var pose: Transform3D = shot.pose
	if shot.cut:
		# Valid endpoint, blocked sweep: editorial cut rather than clipping.
		_set_story_camera(pose)
		await _seconds(duration)
	else:
		var active := get_viewport().get_camera_3d()
		if active != story_camera:
			_set_story_camera(active.global_transform)
		await _move_camera(pose,duration)


func _accept_meeting(member: Node3D) -> void:
	if stage != Stage.WALK or not _player.can_move or _in_stairwell or _meet_consumed:
		return
	# The same physics tick owns validation and the Stage.MEET latch, so
	# repeated overlap notifications/held inputs cannot replay the dialogue.
	var res := GARAGE_DIALOGUE as DialogueResource
	if not res:
		_meet_retry = MEET_RETRY_DELAY
		if not _garage_diagnostics_issued:
			push_error("Dream 0: automatic meeting dialogue resource missing/wrong type")
			_garage_diagnostics_issued = true
		return
	_prepare_meeting_camera(member)
	_meet_consumed = true
	_set_stage(Stage.MEET)
	_player.lock_interact_until_released()
	_lock(true)
	_meet_beat.call_deferred(_run_id, res)


func _recover_meeting(run: int) -> void:
	if not _still(run, Stage.MEET):
		return
	var score := get_node_or_null("OutdoorLullaby") as AudioStreamPlayer
	var had_score := score != null and score.playing
	var at := score.get_playback_position() if had_score else 0.0
	garage_branch = -1
	_meet_consumed = false
	_meet_retry = MEET_RETRY_DELAY
	_set_stage(Stage.WALK)
	if had_score and score.has_method("_start_walk"):
		score.call("_start_walk")
		score.seek(at)
	_player.lock_interact_until_released()
	_unlock()


func _meet_beat(run: int, res: DialogueResource) -> void:
	if _meet_use_player_view:
		# Keep the real actual camera; never force a questionable shot.
		_walk_camera.make_current()
	elif _meet_cut_start:
		_set_story_camera(_meet_frame)
		await _seconds(.18)
	else:
		_set_story_camera(_walk_camera.global_transform)
		await _move_camera(_meet_frame, .84)
	if not _still(run, Stage.MEET):
		return
	var companions := yard.get_node_or_null("Residential/Companions")
	if companions and companions.has_method("play_invitation"):
		companions.play_invitation()
	var completed := [false]
	var ended := func(resource: DialogueResource):
		if resource == res:
			completed[0] = true
	DialogueManager.dialogue_ended.connect(ended)
	var balloon := DialogueManager.show_dialogue_balloon_scene(BALLOON, res, "start", [self])
	var startup_frames := 0
	while _still(run, Stage.MEET) and is_instance_valid(balloon) and not balloon.is_inside_tree():
		await get_tree().process_frame
		if not get_tree().paused:
			startup_frames += 1
		if startup_frames > 120:
			balloon.queue_free()
			break
	# Never time out authored lines: manual advance remains user-owned.
	while _still(run, Stage.MEET) and is_instance_valid(balloon) and not balloon.is_queued_for_deletion() and not completed[0]:
		await get_tree().process_frame
	if DialogueManager.dialogue_ended.is_connected(ended):
		DialogueManager.dialogue_ended.disconnect(ended)
	if not _still(run, Stage.MEET):
		return
	if not completed[0] or garage_branch not in [0, 1]:
		_recover_meeting(run)
		return
	_input_armed = false
	_set_stage(Stage.GARAGE)
	await _garage_beat(run)


func dream1_garage_choice(which: int) -> void:
	if stage == Stage.MEET and garage_branch == -1 and which in [0, 1]:
		garage_branch = which


func _install_garage_practical() -> void:
	var bay := yard.get_node("Residential/Garages/OpenTransitionBay")
	var aperture := bay.get_node("WhitePortal") as MeshInstance3D
	# Keep the veil just behind the sourced jambs. The visible fixture is deeper
	# inside the bay, in front of the veil at the top of the player's sightline.
	preload("res://scenes/dreams/dream_0/garage_shell.gd").dress(bay)
	aperture.position.z = -1.18
	var rig := Node3D.new()
	rig.name = "GaragePracticals"
	rig.position = Vector3(0.10, 2.09, -0.77)
	bay.add_child(rig)
	var body := BoxMesh.new()
	body.size = Vector3(0.50, 0.075, 0.16)
	var enamel := ShaderMaterial.new()
	enamel.shader = preload("res://scenes/dreams/dream_0/handcrafted_finish.gdshader")
	enamel.set_shader_parameter(&"finish_tex", preload("res://assets/textures/finish_library/iron.png"))
	enamel.set_shader_parameter(&"relief_tex", preload("res://assets/textures/final_world/rusty_iron_n.png"))
	enamel.set_shader_parameter(&"base_tone", Color(.19,.155,.11))
	enamel.set_shader_parameter(&"tiling", Vector2(4.1,4.1))
	enamel.set_shader_parameter(&"grain", .85)
	enamel.set_shader_parameter(&"relief", .11)
	enamel.set_shader_parameter(&"matte", .83)
	body.material = enamel
	var housing := MeshInstance3D.new()
	housing.mesh = body
	rig.add_child(housing)
	var lug_mesh := BoxMesh.new()
	lug_mesh.size = Vector3(.040,.044,.13)
	lug_mesh.material = preload("res://assets/materials/finish_library/forged_iron.tres")
	for side: float in [-1.0,1.0]:
		var lug := MeshInstance3D.new()
		lug.mesh = lug_mesh
		lug.position = Vector3(side*.233,.025,.006)
		rig.add_child(lug)
	var lens := BoxMesh.new()
	lens.size = Vector3(0.43, 0.022, 0.10)
	var warm := StandardMaterial3D.new()
	warm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	warm.albedo_color = Color(0.84, 0.58, 0.30)
	warm.emission_enabled = true
	warm.emission = Color(1.0, 0.69, 0.34)
	warm.emission_energy_multiplier = 1.38
	lens.material = warm
	var tube := MeshInstance3D.new()
	tube.mesh = lens
	tube.position.y = -0.044
	tube.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(tube)
	var overhead := SpotLight3D.new()
	overhead.name = "WarmBounce"
	overhead.light_color = Color(1.0, 0.73, 0.46)
	overhead.light_energy = 0.72
	overhead.spot_range = 5.45
	overhead.spot_angle = 48.0
	overhead.shadow_enabled = true
	overhead.light_volumetric_fog_energy = 2.4
	overhead.spot_angle_attenuation = .78
	overhead.rotation = Vector3(-.86, PI, 0.)
	overhead.spot_attenuation = 1.40
	overhead.light_specular = 0.22
	overhead.position = Vector3(0.0, -0.25, 0.22)
	rig.add_child(overhead)
	var threshold := OmniLight3D.new()
	threshold.name = "ThresholdBounce"
	threshold.position = Vector3(-.66,1.68,.43)
	threshold.light_color = Color("ffb069")
	threshold.light_energy = .64
	threshold.omni_range = 4.4
	threshold.light_size = .24
	threshold.light_specular = .42
	bay.add_child(threshold)
	var edge := SpotLight3D.new()
	edge.name = "CompanionRim"
	var cast_root := yard.get_node("Residential/Companions") as Node3D
	edge.light_color = Color("97bded")
	edge.light_energy = 2.40
	edge.spot_range = 6.5
	edge.spot_angle = 38.
	edge.light_volumetric_fog_energy = 1.4
	yard.get_node("Residential").add_child(edge)
	edge.global_position = cast_root.to_global(Vector3(-1.62,3.15,1.56))
	edge.look_at(cast_root.to_global(Vector3(.48,.3,.06)))
	# Amber haze comes off the actual lamp. Ease it back as the lens passes under the fixture.
	_garage_air = LOCAL_AIR.install(rig,&"PracticalDustAir",Vector3(.0,-.072,.012),
		Vector3(-.07,-1.45,.83), Vector2(.26,.079),Vector2(.56,.52),
		Color(.85,.66,.43),.196,.193,Vector2(6.,10.),Vector2(.38,0.))

	var spill := bay.get_node("RevealSpill") as SpotLight3D
	spill.spot_range = 5.05
	spill.spot_attenuation = 1.32
	_grade_garage(0.0, aperture, spill, overhead)


func _grade_garage(progress: float, aperture: MeshInstance3D, spill: SpotLight3D, overhead: SpotLight3D) -> void:
	var color_shift := smoothstep(0.32, 0.82, progress)
	var glare := smoothstep(0.78, 1.0, progress)
	aperture.set_instance_shader_parameter(&"exposure", progress)
	spill.light_color = Color(1.0, 0.76, 0.50).lerp(Color(0.68, 0.83, 1.0), color_shift)
	spill.light_energy = .52 + .18 * color_shift - .22 * glare
	overhead.light_energy = 1.5 - .6 * glare
	if is_instance_valid(_garage_air):
		_garage_air.set_instance_shader_parameter(&"strength",1.-.84*smoothstep(.56,.97,progress))



func _garage_beat(run: int) -> void:
	_hide_hint()
	# Revalidate actual live scene after the completed dialogue, on physics
	# tick. A blocked shot degrades to another verified pose / real view;
	# it can never retroactively prevent the original narrative.
	await get_tree().physics_frame
	if not _still(run, Stage.GARAGE):
		return
	_prepare_garage_camera()
	var bay := yard.get_node("Residential/Garages/OpenTransitionBay")
	var aperture := bay.get_node("WhitePortal") as MeshInstance3D
	var spill := bay.get_node("RevealSpill") as SpotLight3D
	var overhead := bay.get_node("GaragePracticals/WarmBounce") as SpotLight3D
	var exposure := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	exposure.tween_method(_grade_garage.bind(aperture, spill, overhead), 0.0, 1.0, 2.31)
	# Same original cadence and sound beats, only actual validated shots.
	for i in 3:
		await _garage_camera_step(i,[.53,.82,.96][i])
		if not _still(run, Stage.GARAGE):
			return
	_stop_wind()
	var tabletop: Vector3 = bay.get_node("DrinkingInsert").global_position
	_audio_at(preload("res://assets/audio/foley_b/stool_move.ogg"),tabletop,-25.)
	await _garage_camera_step(3,.55)
	if not _still(run, Stage.GARAGE):
		return
	_audio_at(preload("res://assets/audio/foley_b/can_open.ogg"),tabletop,-23.)
	# Hold the table in real low light; leave time for ears before the
	# exterior comes back. Only already-bundled diegetic sounds are used.
	await _seconds(.33)
	_audio_at(DREAM_GARAGE, bay.global_position, -23.0)
	await _fade_to(1.0, .47)
	if not _still(run, Stage.GARAGE):return
	_audio_at(preload("res://assets/audio/foley_b/wash_glass.ogg"),tabletop,-28.)
	await _seconds(.94)
	if not _still(run, Stage.GARAGE):
		return
	money_taken = false
	_switch_set(false, true, false, true)
	_warp_player(_marker_transform(yard, "WakeSpawn"))
	_aim_player(_node_point(yard, "WakeLook", Vector3(20.5, 2.05, 21.0)))
	_set_story_camera(_head.global_transform)
	_set_stage(Stage.WAKE)
	await _seconds(0.58)
	if _still(run, Stage.WAKE):
		await _wake_beat(run)


func _wake_beat(run: int) -> void:
	_set_warp(.72)
	var original := _lamp.light_energy if is_instance_valid(_lamp) else 0.0
	if is_instance_valid(_lamp):
		# The bulb, not an unexplained light in the snow, owns the authored
		# two-dip cue. Isolate its visible lens so another instance is untouched.
		var lens := _lamp.get_node_or_null("../Lens") as MeshInstance3D
		var glass: StandardMaterial3D
		if lens and lens.get_active_material(0) is StandardMaterial3D:
			glass = lens.material_override as StandardMaterial3D
			if not glass:
				glass = lens.get_active_material(0).duplicate() as StandardMaterial3D
				lens.material_override = glass
		var nominal := glass.emission_energy_multiplier if glass else 0.0
		var power := func(ratio: float) -> void:
			_lamp.light_energy = original * ratio
			if glass:
				glass.emission_energy_multiplier = nominal * ratio
		var flicker := create_tween()
		flicker.tween_interval(0.46)
		flicker.tween_method(power, 1.0, 0.64, 0.10)
		flicker.tween_method(power, 0.64, 1.0, 0.17)
		flicker.tween_interval(1.1)
		flicker.tween_method(power, 1.0, 0.78, 0.12)
		flicker.tween_method(power, 0.78, 1.0, 0.21)
	# First open the eyes from low against the real lamp pole, then sit
	# up. End the motion at the walking eye height before handing input back.
	var eyes:=_head.global_position
	var lens_at:Vector3=yard.get_node("Lamp/Lens").global_position
	var slumped:=_looking_from(Vector3(eyes.x,.60,eyes.z),lens_at)
	slumped.basis=slumped.basis.rotated(slumped.basis.z,.09)
	_set_story_camera(slumped)
	_audio_at(preload("res://assets/audio/foley_b/cloth_layers.ogg"),eyes,-24.)
	_start_wind(-30.0)
	await _fade_to(0.0, 0.54)
	if not _still(run, Stage.WAKE):
		return
	var shop_front:Vector3=_node_point(yard,"WakeLook",Vector3(21,2.1,21))
	await _move_camera(_looking_from(eyes,shop_front),.86)
	if not _still(run, Stage.WAKE):return
	await _say_and_wait("Ну.. *ик* и повселились мы с васьком..", "ГГ")
	if not _still(run, Stage.WAKE):
		return
	await _say_and_wait("эээ.. Елка.. точно!! Нузжа куплюю *ик*", "ГГ")
	if not _still(run, Stage.WAKE):
		return
	_player.show_manual_caption("Стоп! Где мои деньги... божеее")
	var sober := create_tween()
	sober.tween_method(_set_warp, _warp_amount, 0.0, 0.46).set_trans(Tween.TRANS_SINE)
	var dip := _looking_from(story_camera.global_position, _drift.global_position + Vector3.UP * 0.20)
	await _move_camera(dip, 0.58)
	if not _still(run, Stage.WAKE):
		return
	await _player.wait_for_manual_caption()
	if not _still(run, Stage.WAKE):
		return
	# Enter both confirms a caption and jumps. The release (including its
	# physics edge) belongs to this line, not to the subsequent walk.
	while Input.is_action_pressed("ui_accept") or Input.is_action_pressed("interact"):
		await get_tree().physics_frame
		if not _still(run,Stage.WAKE):return
	await get_tree().physics_frame
	if not _still(run,Stage.WAKE):return
	_sync_head_to(story_camera.global_transform)
	_set_stage(Stage.DIG)
	_unlock()


func _reveal_bottle(run: int) -> void:
	stop_dig_sfx()
	_set_story_camera(_walk_camera.global_transform)
	_set_active(_drift, false)
	_bottle.show()
	yard.show_disturbed_snow()
	Cues.snow(self)
	_audio_at(SNOW_BRUSH, _bottle.global_position, -10.0)
	var body := _bottle.global_position + Vector3.UP * 0.07
	var eye:Vector3=story_camera.global_position
	var crouch:=eye.lerp(body+Vector3.UP*.52,.42)
	await _move_camera(_looking_from(crouch,body),.59)
	if not _still(run,Stage.REVEAL):return
	_audio_at(preload("res://assets/audio/foley_b/cloth_layers.ogg"),body,-27.)
	await _seconds(.19)
	if not _still(run, Stage.REVEAL):
		return
	_player.show_manual_caption("Жена убьет...")
	await _player.wait_for_manual_caption()
	if not _still(run, Stage.REVEAL):
		return
	_player.show_manual_caption("Хотя...")
	var target := _node_point(yard, "ForestLook", Vector3(8, 1.5, 21))
	var direction := target - story_camera.global_position
	direction.y = 0.0
	_mist_material.set_shader_parameter(&"trail_direction", direction.normalized())
	# As the look settles, gradually clear only its forward sector. Near
	# foliage, the snowfall, the sky colour and the rest of the yard stay put.
	var clear := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	clear.tween_method(_set_mist_opening, 0.0, 1.0, 3.8).set_delay(.75).set_trans(Tween.TRANS_SINE)
	await _move_camera(_looking_from(story_camera.global_position, target), 1.82)
	if not _still(run, Stage.REVEAL):
		return
	await _player.wait_for_manual_caption()
	if not _still(run, Stage.REVEAL):
		return
	# The caption's E/Enter and the jump/interaction physics edge belong to
	# the reveal. Do not arm the walk or pickup while those inputs are held.
	while Input.is_action_pressed("ui_accept") or Input.is_action_pressed("interact"):
		await get_tree().physics_frame
		if not _still(run, Stage.REVEAL):
			return
	await get_tree().physics_frame
	if not _still(run, Stage.REVEAL):
		return
	_bottle_revealed = true
	_sync_head_to(story_camera.global_transform)
	_set_stage(Stage.TRAIL)
	_unlock()


func _set_mist_opening(amount: float) -> void:
	_mist_material.set_shader_parameter(&"opening", amount)


func _warp_player(target: Transform3D) -> void:
	_player.global_position = target.origin
	var yxz := target.basis.orthonormalized().get_euler(EULER_ORDER_YXZ)
	_player.rotation = Vector3(0.0, yxz.y, 0.0)
	_head.rotation = Vector3(yxz.x, 0.0, 0.0)
	_player.velocity = Vector3.ZERO
	_player.reset_physics_interpolation()


func _aim_player(target: Vector3) -> void:
	_sync_head_to(_looking_from(_head.global_position, target))


func _sync_head_to(target: Transform3D) -> void:
	var orientation := target.basis.orthonormalized().get_euler(EULER_ORDER_YXZ)
	_player.rotation = Vector3(0.0, orientation.y, 0.0)
	_head.rotation = Vector3(clampf(orientation.x, -1.39, 1.39), 0.0, 0.0)


func _marker_transform(from: Node, path: String, fallback: Transform3D = Transform3D.IDENTITY) -> Transform3D:
	var n := from.get_node_or_null(path) as Node3D
	return n.global_transform if n else fallback


func _node_point(from: Node, path: String, fallback: Vector3) -> Vector3:
	var n := from.get_node_or_null(path) as Node3D
	return n.global_position if n else fallback


func _looking_from(at: Vector3, target: Vector3) -> Transform3D:
	if at.distance_squared_to(target) < 0.00001:
		return Transform3D(Basis.IDENTITY, at)
	return Transform3D(Basis.IDENTITY, at).looking_at(target, Vector3.UP)


func _set_story_camera(world: Transform3D) -> void:
	story_camera.global_transform = world
	story_camera.fov = _walk_camera.fov
	story_camera.h_offset = 0.0
	story_camera.v_offset = 0.0
	story_camera.make_current()


func _cancel_camera() -> void:
	if _camera_tween and _camera_tween.is_running():
		_camera_tween.kill()


func _move_camera(target: Transform3D, seconds: float) -> void:
	_cancel_camera()
	_camera_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_camera_tween.tween_property(story_camera, "global_transform", target, seconds)
	await _camera_tween.finished


func _set_black(alpha: float) -> void:
	_fade.color.a = alpha
	_fade.visible = alpha > 0.0


func _fade_to(alpha: float, duration: float) -> void:
	if _fade_tween and _fade_tween.is_running():
		_fade_tween.kill()
	_fade.visible = true
	_fade_tween = create_tween()
	_fade_tween.tween_method(_set_black, _fade.color.a, alpha, duration)
	await _fade_tween.finished


func _set_warp(amount: float) -> void:
	_warp_amount = amount
	_sync_tape_pass()
	_warp_material.set_shader_parameter("amount", amount)
	if amount < .001:
		story_camera.h_offset = 0.0
		story_camera.v_offset = 0.0



func _update_tape_profile() -> void:
	if _warp_material == null:
		return
	var level := 0.0
	match stage:
		Stage.INTRO, Stage.CASH, Stage.EXIT, Stage.WALK, Stage.MEET:
			level = .34
		Stage.GARAGE, Stage.WAKE:
			level = .51
		Stage.DIG, Stage.REVEAL, Stage.TRAIL, Stage.AXE, Stage.CHOP, Stage.FALL:
			level = .39
	if _tape_tween and _tape_tween.is_running():
		_tape_tween.kill()
	_tape_tween = create_tween()
	_tape_tween.tween_method(_set_tape_amount, _tape_amount, level, .32)


func _set_tape_amount(value: float) -> void:
	_tape_amount = value
	_warp_material.set_shader_parameter(&"tape_amount", value)
	_sync_tape_pass()


func _sync_tape_pass() -> void:
	var running := _warp_amount > .001 or _tape_amount > .001
	_warp.visible = running
	# One screen copy for tape + awakening sway, under the HUD and fade.
	_warp_copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT if running else BackBufferCopy.COPY_MODE_DISABLED


func _process(delta: float) -> void:
	_update_wind(delta)
	if _church_requested:
		_keep_church_ready()
	if _warp and _warp.visible:
		_tape_phase += delta
		_warp_material.set_shader_parameter(&"tape_phase", _tape_phase)
	if _warp_amount < 0.001:
		return
	_roll_phase += delta
	_warp_material.set_shader_parameter("phase", _roll_phase)
	story_camera.h_offset = sin(_roll_phase * 1.5) * 0.045 * _warp_amount
	story_camera.v_offset = cos(_roll_phase * 2.1) * 0.028 * _warp_amount


func _say_and_wait(line: String, speaker := UI.HERO_THOUGHT) -> void:
	await _player.say_manual_line(line, speaker)


func _hide_hint() -> void:
	_player.clear_temp_hint()


func _still(run: int, expected: Stage) -> bool:
	return run == _run_id and stage == expected and is_inside_tree()


func _seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds, false, true).timeout


func _audio_at(stream: AudioStream, position: Vector3, db: float) -> AudioStreamPlayer3D:
	var player := AudioStreamPlayer3D.new()
	player.stream = stream
	player.volume_db = db
	player.unit_size = 2.0
	player.max_distance = 18.0
	add_child(player)
	player.global_position = position
	player.finished.connect(player.queue_free, CONNECT_ONE_SHOT)
	player.play()
	return player


func _start_wind(db: float) -> void:
	_stop_wind()
	_wind = AudioStreamPlayer.new()
	_wind.name = "DreamOutdoorWind"
	_wind_outdoors_db = db
	_wind_stair = yard.get_node_or_null("Residential/Entrance") as Node3D
	_wind_garage_end = yard.get_node_or_null("Residential/GarageCameraEnd") as Node3D
	var track := WIND.duplicate() as AudioStreamOggVorbis
	track.loop = true
	_wind.stream = track
	_wind.volume_db = -65.0
	add_child(_wind)
	_wind.play()


func _update_wind(delta: float) -> void:
	if get_tree().paused or not is_instance_valid(_wind):
		return
	var listener := get_viewport().get_camera_3d()
	if not listener:
		return
	var db := _wind_outdoors_db
	match stage:
		Stage.WALK, Stage.DIG, Stage.TRAIL, Stage.AXE, Stage.CHOP:
			if _wind_stair and _in_stairwell:
				var at_door := _wind_stair.to_local(listener.global_position)
				# Enough outside wind leaks into the stairwell to cue
				# the upcoming exit, without the exposed courtyard's loudness.
				var width := 1.0 - smoothstep(1.15, 2.20, absf(at_door.x))
				var depth := smoothstep(-.55, 2.05, at_door.z)
				var back := 1.0 - smoothstep(6.10, 6.65, at_door.z)
				var high_floor := smoothstep(3.0, 4.7, at_door.y)
				db -= lerpf(16.0 * width * depth * back, 19.0, high_floor)
		Stage.GARAGE:
			if _wind_garage_end:
				var distance := listener.global_position.distance_to(_wind_garage_end.global_position)
				db -= 31.0 * (1.0 - smoothstep(.30, 3.9, distance))
	if stage in [Stage.TRAIL, Stage.AXE, Stage.CHOP] and not _in_stairwell:
		db -= 3.4 * (1.0 - smoothstep(8.0, 26.0, listener.global_position.z))
	# Neither blend takes ownership of story sounds or changes stage timing.
	_wind.volume_db = lerpf(_wind.volume_db, db, 1.0 - exp(-delta / 0.26))


func _stop_wind() -> void:
	if is_instance_valid(_wind):
		_wind.stop()
		remove_child(_wind)
		_wind.queue_free()
		_wind = null
