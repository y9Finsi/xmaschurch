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
const PROP := preload("res://scenes/dreams/dream_1/interactable.gd")
const DREAM_DISTORT := preload("res://assets/shaders/dream_tape_fx.gdshader")
const DAWN := preload("res://scenes/dreams/dream_1/dawn_effect.gd")
## Can be set off per Dream 1 scene without changing the shared safe handoff.
@export var stylized_dawn := true

const FINALE_ROOM := preload("res://scenes/dreams/dream_1/finale_room.gd")
const ANGELESSA_DIALOGUE := "res://data/dialogues/dream_1_angelessa.dialogue"
const GARAGE_DIALOGUE := "res://data/dialogues/dream_1_garage.dialogue"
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
var _clearing_grade := false
var _sleep_nodes: Dictionary = {}
var _finale_room: Node3D
var _void_walk_camera: Camera3D
var _flash_tween: Tween
var _church_warm_cache: PackedScene
var _church_requested := false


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
	var screen := apartment.get_node("TV").global_position as Vector3
	screen += Vector3(0, .78, .29)
	_set_story_camera(_looking_from(screen + Vector3(.02,.02,.57), screen))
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
			_meet_area.set_deferred("monitoring", true)
			_unlock()
		2:
			_switch_set(false, true, false, true)
			_warp_player(_marker_transform(yard, "WakeSpawn"))
			_aim_player(_node_point(yard, "WakeLook", Vector3(20, 1.9, 21)))
			_set_stage(Stage.WAKE)
			_set_story_camera(_head.global_transform)
			_wake_beat(_run_id)
		3:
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
	const Air := preload("res://scripts/winter_air.gd")
	Air.bank($Forest, Vector3(-4,1.2,-18), Vector3(31,7,9), .39, true)
	Air.bank($Forest, Vector3(8,1.35,-15), Vector3(13,6,17), .28, true)
	Air.bank($Forest, Vector3(-7,.45,1), Vector3(13,4.3,23), .25, true)
	Air.bank($Forest, Vector3(-3,.17,-14.65), Vector3(14,1.7,3.4), .24, true)
	Air.bank($Forest, Vector3(5,.15,6), Vector3(9,2.5,11), .14)
	Air.bank(yard, Vector3(19,.3,55), Vector3(21,3.8,24), .086)
	Air.bank(yard, Vector3(21,.4,24), Vector3(19,2.4,9), .085)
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
	_residential_environment.fog_light_color = Color(.145,.178,.236)
	_after = _outdoor.duplicate() as Environment
	# Distant silhouettes remain in the cold air. The view-opening shader,
	# not a background swap, thins the nearer fog along the ForestLook axis.
	_after.fog_density = .0215
	_after.ambient_light_color = Color(.425,.49,.60)
	_after.ambient_light_energy = .175
	_after.fog_light_color = Color(.09,.125,.165)
	_mist_material = ShaderMaterial.new()
	_mist_material.shader = preload("res://scenes/dreams/dream_1/directional_mist.gdshader")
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
	var ray := LOCAL_AIR.install(kitchen,&"KitchenApertureAir",Vector3(-2.462,1.58,-3.53),
		Vector3(-.68,1.10,-4.93),Vector2(.31,.36),Vector2(.45,.58),
		Color(.50,.60,.77),.074,.067,Vector2(4.,7.5),Vector2(.56,.71))
	LOCAL_AIR.aperture_dust(ray,Vector2(.17,.16),Color(.55,.65,.79),11,2.35)


func _setup_forest_needles() -> void:
	# Draw the cutout needle cards in the depth-writing pass. A transparent
	# edge drawn against the fog's distant ground depth was erasing near
	# boughs. This is a Dream 1 override only; the source spruces stay intact.
	$TreeInteract/TreeVisual/Spruce.set_instance_shader_parameter(&"fixed_frost", true)
	var finishes: Dictionary = {}
	for stand: Node in [$Approach/ForestPassage, $Approach/PineRim, $Forest, $Yard/AfterLandscape]:
		for tree: MeshInstance3D in stand.find_children("*", "MeshInstance3D", true, false):
			if not tree.mesh:
				continue
			for slot in tree.mesh.get_surface_count():
				var source := tree.get_active_material(slot) as StandardMaterial3D
				if not source or "picea_abies_branch" not in source.resource_name.to_lower():
					continue
				if not finishes.has(source):
					var cutout := source.duplicate() as StandardMaterial3D
					cutout.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					cutout.alpha_scissor_threshold = .34
					finishes[source] = cutout
				tree.set_surface_override_material(slot, finishes[source])


func _install_interactions() -> void:
	_bind(apartment.get_node("Family/Child/Talk") as StaticBody3D, &"child")
	_cash = _bind(apartment.get_node("Cash") as StaticBody3D, &"cash")
	_exit = _bind(apartment.get_node("ExitDoor") as StaticBody3D, &"exit")
	_drift = _bind(yard.get_node("DigDrift") as StaticBody3D, &"dig")
	_bottle = yard.get_node("Bottle")
	_bottle.hide()
	_meet_area = yard.get_node("Residential/MeetArea")
	_meet_area.body_entered.connect(_on_meet_area)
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
		_mist_material.set_shader_parameter(&"clearing_banks", next in [Stage.TRAIL, Stage.AXE, Stage.CHOP, Stage.FALL])
	_update_tape_profile()
	# The shop goal starts only after crossing the outside threshold.
	_player.set_dream_objective("" if next == Stage.WALK else GOALS.get(next, ""))
	if next != Stage.WALK and _meet_area:
		_meet_area.set_deferred("monitoring", false)
	stage_changed.emit(Stage.keys()[next])


func _switch_set(in_room: bool, in_yard: bool, on_trail: bool, after_garage := false) -> void:
	_set_active(apartment, in_room)
	_set_active(yard, in_yard)
	_set_active(yard.get_node("Residential"), in_yard and not after_garage)
	var after_bounds := yard.get_node_or_null("AfterBounds") as Node3D
	if after_bounds:
		_set_active(after_bounds, in_yard and after_garage)
	# When the garage goes dark, load the entire route before the player
	# opens their eyes. The bottle beat must never swap its geometry in.
	var forest_present := on_trail or after_garage
	_set_active(approach, forest_present)
	_mist.visible = after_garage
	if after_garage:
		_set_mist_opening(0.0)
	if after_garage and in_yard and yard.has_method("transition_after_garage"):
		yard.transition_after_garage()
	_set_active($Floor, forest_present)
	$Forest.visible = forest_present
	$TreeInteract/TreeVisual.visible = forest_present
	var moon := $MoonLight as DirectionalLight3D
	moon.visible = not in_room
	moon.light_energy = .20 if forest_present else .16
	# Woods-only: preserve the authored courtyard lighting when leaving the trail.
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if forest_present else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	$SnowParticles.visible = not in_room
	$SnowParticles.emitting = not in_room
	$SnowParticles.position = Vector3(14,8,32) if in_yard else Vector3(0,9,0)
	$SnowParticles.amount_ratio = .62 if after_garage else .85
	$SnowParticles.speed_scale = .82 if after_garage else 1.0
	_player.set_dream_conventions(true, in_room)
	$WorldEnvironment.environment = _indoors if in_room else (_after if after_garage else (_residential_environment if in_yard else _outdoor))


func _set_active(node: Node3D, active: bool) -> void:
	node.visible = active
	node.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED
	# Capture every authored value *before* its first disabled write. An
	# inactive→active switch must never cache its own zero as the baseline.
	if node is CollisionObject3D:
		_mask_cached(node, &"collision_layer", active, 0)
		_mask_cached(node, &"collision_mask", active, 0)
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
	return stage not in [Stage.FINAL_DROP, Stage.END]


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


func _physics_process(_delta: float) -> void:
	if stage == Stage.WALK and _player.can_move:
		var feet: Vector3 = _player.global_position
		$SnowParticles.position.z = clampf(feet.z, 34., 84.)
		if not _tunnel_passed and feet.z < 79. and feet.z > 73. and absf(feet.x-5.) < 1.7:
			_tunnel_passed = true
			_audio_at(preload("res://assets/audio/foley_b/door_inner_close.ogg"),Vector3(5,1.6,83),-8.)
			var lamp := yard.get_node("Residential/ArchBlock/TunnelLamp") as OmniLight3D
			var surge := lamp.create_tween()
			for energy in [.04,1.7,.0,.0,2.85]:
				surge.tween_property(lamp,"light_energy",energy,.095)
	if stage == Stage.WALK and _player.can_move and _in_stairwell:
		var entry := yard.get_node("Residential/Entrance") as Node3D
		var local := entry.to_local(_player.global_position)
		if not _outer_open and local.z < 2.35:
			_outer_open = true
			_audio_at(HALL_DOOR, entry.global_position, -19.0)
			create_tween().tween_property(entry.get_node("Hinge"), "rotation:y", 1.63, .39).set_trans(Tween.TRANS_SINE)
		if local.z < 0.0:
			_in_stairwell = false
			stairwell_exited.emit()
			_player.set_dream_objective(GOALS[Stage.WALK])
			_player.set_dream_conventions(true,false)
	if _player.can_move and not _input_armed and not Input.is_action_pressed("interact"):
		_input_armed = true
	if stage in [Stage.TRAIL, Stage.AXE, Stage.CHOP]:
		# World-space flakes already in flight keep their trajectories.
		var feet: Vector3 = _player.global_position
		$SnowParticles.position = Vector3(feet.x,8.,feet.z - 4.)
		$SnowParticles.amount_ratio = .94
	if stage == Stage.TRAIL and not _clearing_grade and _player.global_position.z < 11.0:
		_clearing_grade = true
		var blend := create_tween().set_parallel(true)
		# The short open patch is lit mostly by the gap from the right,
		# not by gradually raising the ambient fill over the whole clearing.
		blend.tween_property(_after, "ambient_light_energy", .104, 2.4)
		blend.tween_property(_after, "ambient_light_color", Color(.46,.49,.54), 2.4)
		blend.tween_property($MoonLight, "light_energy", .093, 2.4)
	if stage == Stage.TRAIL and _player.can_move:
		_check_clearing_arrival()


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
	return stage == Stage.CHOP and axe_taken and _input_armed and _player.can_move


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
	if _church_requested or _church_warm_cache:
		return
	# Start loading the morning while the player is still reading. Hold the
	# result until DreamBase uses it, rather than blocking during the bell tail.
	var request := ResourceLoader.load_threaded_request(CHURCH_SCENE, "PackedScene")
	_church_requested = request == OK or request == ERR_BUSY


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
	if stage==Stage.END:
		return
	_set_stage(Stage.END)
	_request_church()
	# Slow storage may outlast the fall. Keep drawing the opaque cover and
	# processing audio until the worker finishes. Never join a pending load.
	while _church_requested:
		_keep_church_ready()
		if _church_requested:
			await get_tree().process_frame
	var style := SceneHandoff.DREAM_DAWN if stylized_dawn else SceneHandoff.MORNING
	var origin_day := GameState.day
	var origin_phase := GameState.phase
	var advance := func():
		if GameState.day == origin_day and GameState.phase == origin_phase:
			GameState.advance_phase()
	# END prevents replaying the finale, not retrying its handoff. Keep
	# the same covered shot while a competing transition releases it.
	var result := ERR_BUSY
	while result == ERR_BUSY and is_inside_tree() and get_tree().current_scene == self:
		result = await SceneHandoff.go(CHURCH_SCENE, style, advance, true, _church_warm_cache)
		while result == ERR_BUSY and is_inside_tree() and SceneHandoff.busy:
			await get_tree().process_frame
	if is_inside_tree():
		_fade.material = null
		_set_black(0.0)
		_lock(false)


func can_use_prop(key: StringName) -> bool:
	if not _input_armed or not _player.can_move:
		return false
	match key:
		&"child": return stage in [Stage.CASH, Stage.EXIT]
		&"cash": return stage == Stage.CASH
		&"exit": return stage == Stage.EXIT and money_taken
		&"dig": return stage == Stage.DIG
		&"axe": return stage == Stage.AXE
	return false


func use_prop(key: StringName) -> void:
	if not can_use_prop(key):
		return
	_input_armed = false
	match key:
		&"child":
			var run := _run_id
			_lock(true)
			await _say_and_wait("Папа, а Дед Мороз правда подарит подарки? Я себя весь год хорошо вёл!", "Ребёнок")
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
	_aim_player(yard.get_node("Residential/Entrance").global_position + Vector3(0, 1.48, 0))


func _leave_apartment(run: int) -> void:
	_audio_at(HALL_DOOR, _exit.global_position, -14.0)
	await _fade_to(1.0, 0.40)
	if not _still(run, Stage.WALK):
		return
	_switch_set(false, true, false)
	_enter_stairwell()
	_walk_camera.global_transform = _head.global_transform
	_walk_camera.make_current()
	_meet_area.set_deferred("monitoring", true)
	_start_wind(-26.0)
	await _fade_to(0.0, 0.5)
	if _still(run, Stage.WALK):
		_unlock()


func _on_meet_area(body: Node3D) -> void:
	if body != _player or stage != Stage.WALK:
		return
	_set_stage(Stage.MEET)
	_lock(true)
	_meet_beat.call_deferred(_run_id)


func _meet_beat(run: int) -> void:
	_set_story_camera(_walk_camera.global_transform)
	var who := _node_point(yard, "Residential/MeetLook", _node_point(yard, "Residential/Companions", Vector3(15, 0.0, 41)) + Vector3.UP * 1.55)
	# A short step to the side separates all three silhouettes, even from the curb.
	var framing := yard.get_node("Residential/MeetView") as Marker3D
	await _move_camera(_looking_from(framing.global_position, who), .84)
	if not _still(run, Stage.MEET):
		return
	var res: DialogueResource = load(GARAGE_DIALOGUE)
	if res == null:
		push_error("Dream 1: garage dialogue is not imported.")
		return
	var companions := yard.get_node_or_null("Residential/Companions")
	if companions and companions.has_method("play_invitation"):
		companions.play_invitation()
	var balloon := DialogueManager.show_dialogue_balloon_scene(BALLOON, res, "start", [self])
	while is_instance_valid(balloon) and balloon.is_inside_tree() == false:
		await get_tree().process_frame
		if not _still(run, Stage.MEET):
			return
	if not _still(run, Stage.MEET):
		return
	while true:
		var completed: DialogueResource = await DialogueManager.dialogue_ended
		if completed == res:
			break
	if not _still(run, Stage.MEET):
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
	preload("res://scenes/dreams/dream_1/garage_shell.gd").dress(bay)
	aperture.position.z = -1.18
	var rig := Node3D.new()
	rig.name = "GaragePracticals"
	rig.position = Vector3(0.10, 2.09, -0.77)
	bay.add_child(rig)
	var body := BoxMesh.new()
	body.size = Vector3(0.50, 0.075, 0.16)
	var enamel := ShaderMaterial.new()
	enamel.shader = preload("res://scenes/dreams/dream_1/handcrafted_finish.gdshader")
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
	edge.position = Vector3(12.9,3.15,36.2)
	edge.light_color = Color("97bded")
	edge.light_energy = 2.40
	edge.spot_range = 6.5
	edge.spot_angle = 38.
	edge.light_volumetric_fog_energy = 1.4
	yard.get_node("Residential").add_child(edge)
	edge.look_at(yard.to_global(Vector3(15,.3,34.7)))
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
	var garage_light := _node_point(yard, "Residential/GarageLook", Vector3(13.7, 1.56, 38.0))
	var start := _marker_transform(yard, "Residential/GarageCameraStart", _looking_from(Vector3(18.7, 1.65, 39.5), garage_light))
	var mid := _marker_transform(yard, "Residential/GarageCameraMid", _looking_from(start.origin.lerp(garage_light, .4), garage_light))
	var end := _marker_transform(yard, "Residential/GarageCameraEnd", _looking_from(Vector3(14.22, 1.62, 38.05), garage_light))
	var bay := yard.get_node("Residential/Garages/OpenTransitionBay")
	var aperture := bay.get_node("WhitePortal") as MeshInstance3D
	var spill := bay.get_node("RevealSpill") as SpotLight3D
	var overhead := bay.get_node("GaragePracticals/WarmBounce") as SpotLight3D
	var exposure := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	# Light follows the same 2.31 s rail. The interior dims before the cut.
	exposure.tween_method(_grade_garage.bind(aperture, spill, overhead), 0.0, 1.0, 2.31)
	var track := create_tween().set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
	_cancel_camera()
	_camera_tween = track
	track.tween_property(story_camera, "global_transform", start, 0.53).set_trans(Tween.TRANS_SINE)
	track.tween_property(story_camera, "global_transform", mid, 0.82).set_trans(Tween.TRANS_SINE)
	track.tween_property(story_camera, "global_transform", end, 0.96).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await track.finished
	if not _still(run, Stage.GARAGE):
		return
	_stop_wind()
	_audio_at(DREAM_GARAGE, end.origin, -19.0)
	await _fade_to(1.0, 0.26)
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
	var flicker: Tween
	if is_instance_valid(_lamp):
		flicker = create_tween()
		flicker.tween_interval(0.46)
		flicker.tween_property(_lamp, "light_energy", original * 0.64, 0.10)
		flicker.tween_property(_lamp, "light_energy", original, 0.17)
		flicker.tween_interval(1.1)
		flicker.tween_property(_lamp, "light_energy", original * 0.78, 0.12)
		flicker.tween_property(_lamp, "light_energy", original, 0.21)
	_start_wind(-30.0)
	await _fade_to(0.0, 0.54)
	if not _still(run, Stage.WAKE):
		return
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
	await _move_camera(_looking_from(story_camera.global_position, body), 0.24)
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
		Stage.WALK:
			if _wind_stair:
				var at_door := _wind_stair.to_local(listener.global_position)
				# Enough outside wind leaks into the stairwell to cue
				# the upcoming exit, without the exposed courtyard's loudness.
				var width := 1.0 - smoothstep(1.15, 2.20, absf(at_door.x))
				var depth := smoothstep(-.55, 2.05, at_door.z)
				var back := 1.0 - smoothstep(6.10, 6.65, at_door.z)
				db -= 16.0 * width * depth * back
		Stage.GARAGE:
			if _wind_garage_end:
				var distance := listener.global_position.distance_to(_wind_garage_end.global_position)
				db -= 31.0 * (1.0 - smoothstep(.30, 3.9, distance))
		Stage.TRAIL, Stage.AXE, Stage.CHOP:
			db -= 3.4 * (1.0 - smoothstep(8.0, 26.0, listener.global_position.z))
	# Neither blend takes ownership of story sounds or changes stage timing.
	_wind.volume_db = lerpf(_wind.volume_db, db, 1.0 - exp(-delta / 0.26))


func _stop_wind() -> void:
	if is_instance_valid(_wind):
		_wind.stop()
		remove_child(_wind)
		_wind.queue_free()
		_wind = null
