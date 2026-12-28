extends StaticBody3D

const BOUGH_SNOW := preload("res://scenes/dreams/dream_0/bough_snow_release.gd")
const AIR_MESHES := preload("res://scenes/environment/atmosphere_reset/air_meshes.gd")

const Cues := preload("res://scripts/game_cues.gd")

## Сон 0 — «Ёлка в лесу».
## Сценарий: 3 удара по ёлке (E) -> дерево падает НА игрока (ветки закрывают камеру) ->
## камера «лежит» и смотрит вверх, темнеет, мысли ГГ -> в темноте дерево отводится вбок ->
## является Ангел вплотную (dissolve + нимб + частицы) -> диалог с выбором из .dialogue ->
## затем комната с табуреткой и возврат в День 1.
##
## ВСЁ, что можно крутить без правки кода, вынесено в @export-группы ниже —
## выдели нод TreeInteract в dream_0.tscn и меняй значения в Инспекторе.

@export_group("Ссылки (ноды сцены)")
@export var dream_root_path: NodePath = NodePath("..")
@export var tree_visual_path: NodePath = NodePath("TreeVisual")
@export var angel_sprite_path: NodePath = NodePath("../AngelSprite")
@export var angel_light_path: NodePath = NodePath("../AngelLight")
@export var tree_glow_path: NodePath = NodePath("../TreeGlow")
@export var world_env_path: NodePath = NodePath("../WorldEnvironment")
@export var player_path: NodePath = NodePath("../Player")
## Запасной маркер (Marker3D) для камеры: используется, только если в сцене нет CutsceneCam.
## Если маркера нет — камера строится по cam_offset от игрока.
@export var cam_anchor_path: NodePath = NodePath("../CamAnchor")
## Запасной маркер (Marker3D) для позиции Ангела: используется, только если в сцене
## нет AngelSprite. Обычно не нужен — двигай сам AngelSprite, где он стоит, там он и в игре.
@export var angel_anchor_path: NodePath = NodePath("../AngelAnchor")
## Настоящая камера катсцены в сцене (Camera3D). Если она есть — катсцена летит
## ровно в её Transform (позиция + поворот + крен + FOV), и её вид можно смотреть
## в редакторе через Preview. Если ноды нет — камера строится кодом по cam_offset.
@export var cutscene_cam_path: NodePath = NodePath("../CutsceneCam")
## Автоматически проиграть катсцену при старте сцены (для дебаг-меню / проверки).
@export var auto_play_cutscene: bool = false

@export_group("Ёлка")
## Сколько ударов топором нужно, чтобы дерево упало.
@export_range(1, 10, 1) var chops_required: int = 3
## На сколько градусов заваливается ствол (90 = плашмя).
@export_range(30.0, 90.0, 1.0) var fall_angle_deg: float = 74.0
## Длительность падения, сек.
@export_range(0.1, 3.0, 0.05) var fall_duration: float = 1.24
## На сколько градусов довернуть упавшее дерево вбок, пока экран тёмен (0 = оставить на игроке).
@export_range(0.0, 180.0, 1.0) var side_shift_deg: float = 78.0
## Подсветка дерева, которое нужно срубить (нод TreeGlow): базовая энергия берётся
## из самого нода TreeGlow (Light → Energy), тут только амплитуда и скорость пульсации.
@export var tree_glow_pulse: float = 0.35
@export var tree_glow_pulse_speed: float = 2.2

@export_group("Камера")
## Смещение «лежачей» камеры от позиции игрока (y — высота над снегом, z — назад).
@export var cam_offset: Vector3 = Vector3(0.0, 0.2, 0.35)
## Крен камеры на бок, градусы.
@export_range(0.0, 40.0, 1.0) var cam_roll_deg: float = 16.0
## Куда смотрит камера относительно центра Ангела (смещение точки взгляда).
@export var cam_look_bias: Vector3 = Vector3(0.0, -1.0, 0.0)
@export_range(0.1, 3.0, 0.05) var cam_move_duration: float = 0.9
@export_range(30.0, 100.0, 1.0) var cam_fov: float = 64.0
## Амплитуда «дыхания» камеры, м.
@export var cam_breath_amp: float = 0.022

@export_group("Ангел")
## Позиция Ангела относительно игрока (x — влево/вправо, y — вверх, z — вперёд).
@export var angel_offset: Vector3 = Vector3(-0.85, 2.4, -1.3)
## Энергия света Ангела (AngelLight) после появления.
@export var angel_light_energy: float = 2.8
## Размер нимба (множитель).
@export var halo_scale: float = 4.4
## Смещение нимба относительно центра Ангела.
@export var halo_offset: Vector3 = Vector3(0.0, 0.35, 0.1)
## Длительность «проявления» (dissolve), сек.
@export_range(0.1, 5.0, 0.05) var angel_appear_duration: float = 4.65
@export_range(0.0, 3.0, 0.05) var angel_glow_from: float = 0.9
@export_range(0.0, 3.0, 0.05) var angel_glow_to: float = 1.55
## Парение Ангела в воздухе.
@export var angel_bob_amp: float = 0.1
@export var angel_bob_speed: float = 0.9

@export_group("Затемнение")
@export_range(0.0, 1.0, 0.01) var dark_overlay_alpha: float = 0.38
@export_range(0.0, 1.0, 0.01) var lit_overlay_alpha: float = 0.04
@export var dark_fog_density: float = 0.13
@export var dark_ambient_energy: float = 0.24
@export var dark_fog_color: Color = Color(0.04, 0.05, 0.08)
@export var dark_bg_color: Color = Color(0.02, 0.025, 0.04)
@export var lit_fog_color: Color = Color(0.38, 0.32, 0.22)
@export var lit_bg_color: Color = Color(0.08, 0.09, 0.12)
@export_range(0.0, 1.0, 0.01) var vignette_strength: float = 0.62
@export_range(0.0, 1.0, 0.01) var vignette_lit_alpha: float = 0.45

@export_group("Контент")
## Файл диалога с Ангелом (формат Dialogue Manager). Правь текст там, а не в коде.
@export_file("*.dialogue") var angel_dialogue_path: String = "res://data/dialogues/dream_1_angel.dialogue"
## Пузырь диалога (сцена-UI).
@export var balloon_scene: PackedScene = preload("res://scenes/ui/confession_balloon.tscn")

const MEMORY := preload("res://scenes/dreams/dream_0/finale_memory.gd")

var _snow_mesh: SphereMesh
var _chops: int = 0
var _done: bool = false
var _cutscene_running: bool = false
var _chop_sway: Tween

# Ноды сцены
var _dream: Node = null
var _angel_sprite: Node3D = null
var _angel_light: OmniLight3D = null
var _tree_glow: OmniLight3D = null

# Катсцена
var _cam: Camera3D = null
var _impact_cam: Camera3D
var _cam_base: Transform3D = Transform3D.IDENTITY
var _overlay: ColorRect = null
var _halo: MeshInstance3D = null
var _motes: CPUParticles3D = null
var _angel_mat: ShaderMaterial = null
var _angel_base_pos: Vector3 = Vector3.ZERO
var _angel_base_scale: Vector3 = Vector3.ONE
var _tree_glow_base: float = 1.0
var _pinned: bool = false
var _under_tree: AudioStreamPlayer
var _shake: float = 0.0
var _t: float = 0.0
var _angel_shown: bool = false

# Окружение
var _env: Environment = null
var _orig_ambient: float = 0.0
var _orig_fog_density: float = 0.0
var _orig_fog_color: Color = Color.WHITE
var _orig_bg: Color = Color.BLACK


func _ready() -> void:
	_dream = get_node_or_null(dream_root_path)
	_angel_sprite = get_node_or_null(angel_sprite_path) as Node3D
	_angel_light = get_node_or_null(angel_light_path) as OmniLight3D
	_tree_glow = get_node_or_null(tree_glow_path) as OmniLight3D
	if _angel_sprite and _angel_sprite is Sprite3D and _angel_sprite.material_override is ShaderMaterial:
		_angel_mat = _angel_sprite.material_override
	if _tree_glow:
		# Базовая яркость — та, что выставлена у нода TreeGlow в Инспекторе
		_tree_glow_base = _tree_glow.light_energy
	# В сцене Ангел виден специально (чтобы его было видно в редакторе при настройке
	# CutsceneCam). В игре прячем до начала катсцены.
	if _angel_sprite:
		# Масштаб, выставленный у AngelSprite в редакторе, сохраняем как базовый
		_angel_base_scale = _angel_sprite.scale
		_angel_sprite.visible = false
	# CutsceneCam не должна перехватывать камеру в обычной игре (Camera3D в сцене
	# автоматически становится активной при входе в дерево) — возвращаем камеру игроку.
	var scene_cam := get_node_or_null(cutscene_cam_path) as Camera3D
	if scene_cam and not auto_play_cutscene:
		scene_cam.current = false
		var player := _get_player()
		if player:
			var pcam := player.get_node_or_null("Camera3D") as Camera3D
			if pcam:
				pcam.current = true
	if auto_play_cutscene:
		call_deferred("_check_start")


## Вызывается дебаг-меню после применения флагов: мгновенный запуск катсцены.
func _check_start() -> void:
	if auto_play_cutscene and not _cutscene_running and not _done:
		_done = true
		if _dream and _dream.has_method("prepare_fast_tree"):
			_dream.prepare_fast_tree()
		var tree := get_node_or_null(tree_visual_path)
		_run_cutscene(tree, _dream)


func get_prompt() -> String:
	if _done or (_dream and _dream.has_method("can_chop_tree") and not _dream.can_chop_tree()):
		return ""
	return "[E] Срубить ёлку (%d/%d)" % [_chops, chops_required]


func interact(_player: Node = null) -> void:
	if _cutscene_running or get_prompt().is_empty():
		return
	_chops += 1
	_play_sfx(preload("res://assets/audio/story_a/tree_axe_1.wav") if _chops % 2 == 1 else preload("res://assets/audio/story_a/tree_axe_2.wav"), -7.0, "DreamAxe")
	var tree := get_node_or_null(tree_visual_path) as Node3D
	if _chop_sway and _chop_sway.is_running():
		_chop_sway.kill()
	_emit_chips()
	if tree and _chops < chops_required:
		BOUGH_SNOW.cast(self, tree, _chops, global_position.y)
		_emit_branch_snow(tree, false)
	if _chops < chops_required:
		if tree:
			# One owner for both axes: a subsequent E interrupts the old shake.
			_chop_sway = create_tween()
			_chop_sway.tween_property(tree, "rotation", Vector3(deg_to_rad(2), 0.0, deg_to_rad(_chops * 4)), 0.08)
			_chop_sway.tween_property(tree, "rotation", Vector3.ZERO, 0.16)
		return
	_done = true
	_run_cutscene(tree, _dream)


func _emit_chips() -> void:
	var chips := CPUParticles3D.new()
	chips.amount = 7
	chips.lifetime = .39
	chips.one_shot = true
	chips.emitting = false
	chips.explosiveness = 1.0
	chips.direction = Vector3(0.10, .70, .60)
	chips.spread = 41.0
	chips.gravity = Vector3(0, -6.0, 0)
	chips.initial_velocity_min = 0.85
	chips.initial_velocity_max = 2.25
	chips.scale_amount_min = .55
	chips.scale_amount_max = 1.3
	var chip := BoxMesh.new()
	chip.size = Vector3(.046, .018, .015)
	var bark := StandardMaterial3D.new()
	bark.albedo_color = Color("#9a7047")
	chip.material = bark
	chips.mesh = chip
	add_child(chips)
	chips.position = Vector3(0.0, 1.0, 0.44)
	chips.finished.connect(chips.queue_free, CONNECT_ONE_SHOT)
	chips.emitting = true


func _emit_branch_snow(tree: Node3D, crown: bool) -> void:
	if _snow_mesh == null:
		_snow_mesh = SphereMesh.new()
		_snow_mesh.radius = .016
		_snow_mesh.height = .029
		_snow_mesh.radial_segments = 5
		_snow_mesh.rings = 2
		var snow := StandardMaterial3D.new()
		snow.albedo_color = Color("#d7e2eb")
		snow.roughness = .94
		snow.vertex_color_use_as_albedo = true
		snow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_snow_mesh.material = snow
	var clumps: Array[Vector3] = [Vector3(-.40, 1.74, .23), Vector3(.51, 2.04, .24)]
	if crown:
		clumps.assign([Vector3(-.65, 2.38, .22), Vector3(.61, 2.62, .32), Vector3(.08, 3.22, .16)])
	for limb: Vector3 in clumps:
		var flurry := CPUParticles3D.new()
		flurry.name = "DreamBranchSnow"
		flurry.amount = 36 if crown else 21
		flurry.color_ramp = AIR_MESHES.life_ramp(PackedFloat32Array([0.,.08,.6,1.]),PackedFloat32Array([0.,.96,.72,0.]))
		flurry.lifetime = 1.12 if crown else .92
		flurry.one_shot = true
		flurry.emitting = false
		flurry.explosiveness = .81
		flurry.local_coords = false
		flurry.direction = Vector3(limb.x, -.24, .36).normalized()
		flurry.spread = 38.0
		flurry.gravity = Vector3(0.0, -5.2, 0.0)
		flurry.initial_velocity_min = .36
		flurry.initial_velocity_max = 1.22
		flurry.scale_amount_min = .38
		flurry.scale_amount_max = 1.25
		flurry.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		flurry.emission_sphere_radius = .165 if crown else .10
		flurry.mesh = _snow_mesh
		add_child(flurry)
		flurry.global_position = tree.to_global(limb)
		flurry.finished.connect(flurry.queue_free, CONNECT_ONE_SHOT)
		flurry.emitting = true


func _run_cutscene(tree: Node, dream: Node) -> void:
	_cutscene_running = true
	if dream and dream.has_method("note_tree_fall"):
		dream.note_tree_fall()
	var player := _get_player()
	if dream and dream.has_method("set_player_locked"):
		dream.set_player_locked(true)
	if player:
		_hide_hud_prompts(player)
	_cache_environment()
	_fade_tree_glow()

	var onto_yaw := 0.0
	if player and tree is Node3D:
		GameState.tree_impact = player.global_position
		var to_player := Vector3(player.global_position.x - tree.global_position.x, 0.0, player.global_position.z - tree.global_position.z)
		if to_player.length() > 0.01:
			onto_yaw = atan2(to_player.x, to_player.z)
	if tree:
		var hinge := Vector3(cos(onto_yaw), 0., -sin(onto_yaw))
		_open_impact_camera(tree as Node3D)
		_emit_branch_snow(tree as Node3D, false)
		_play_sfx(preload("res://assets/audio/story_a/tree_falling.wav"), -7.0, "DreamTreeFall")
		# Wood carries load for a beat before it gives. First motion opposes
		# the final direction, then the crown overtakes the camera.
		var pre:=create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		pre.tween_property(tree,"quaternion",Quaternion(hinge,deg_to_rad(-2.6)),.24)
		pre.tween_interval(.16)
		_play_sfx(preload("res://assets/audio/foley_b/roof_beam.ogg"),-25.0,"StressedTrunk")
		await pre.finished
		var fall := create_tween()
		fall.tween_property(tree, "quaternion", Quaternion(hinge,deg_to_rad(fall_angle_deg)), fall_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		var detach_snow := create_tween()
		detach_snow.tween_interval(fall_duration * .62)
		detach_snow.tween_callback(_emit_branch_snow.bind(tree, true))
		await fall.finished

	Cues.scare(self,.76)
	_play_sfx(preload("res://assets/audio/story_a/tree_lands.wav"), -9.0, "DreamTreeImpact")
	# Keep the branch sweep and physical hit visible from the player's side.
	# The fixed reprise camera and the alternate tree pose come only under black.
	_build_dark_overlay()
	_overlay.color = Color(0, 0, 0, 0)
	await _take_visible_impact()
	_shake = 0.8
	_setup_cutscene_camera(player, true)
	if is_instance_valid(_impact_cam):
		_impact_cam.queue_free()
		_impact_cam = null
	# The changed camera and the new tree pose must first render under full black.
	if dream and dream.has_method("cover_forest_lights"):
		dream.cover_forest_lights()
	_shift_tree_aside(tree, onto_yaw)
	_darken_world(dark_fog_density, dark_ambient_energy, 0.24)
	_play_under_tree()
	# First blink after impact. Give the player a view from the snow before
	# the first memory card interrupts the scene.
	var blink := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	blink.tween_interval(.85)
	blink.tween_property(_overlay,"color:a",dark_overlay_alpha,.93)
	blink.tween_interval(2.15)
	blink.tween_property(_overlay,"color:a",1.,.72)
	await blink.finished

	if dream and dream.has_method("note_memory_started"):
		dream.note_memory_started()
	var memory := MEMORY.new()
	memory.name = "FinaleMemory"
	add_child(memory)
	await memory.finished
	memory.queue_free()

	# Return to the fallen view before the light, with room for a full
	# thought even at the slowest typing setting.
	var recover := create_tween().set_trans(Tween.TRANS_SINE)
	recover.tween_property(_overlay,"color:a",dark_overlay_alpha,1.36)
	recover.tween_interval(1.72)
	await recover.finished
	if is_instance_valid(player):
		_play_sfx(preload("res://assets/audio/story_a/intro_breath.ogg"),-17.,"SnowBreath")
		player.show_temp_hint("Пальцев не чувствую… Сколько я здесь пролежал?",2.55,true)
		while is_instance_valid(player) and player.has_active_hint():
			await get_tree().process_frame
	await get_tree().create_timer(.82,false).timeout

	if dream and dream.has_method("flash_finale"):
		dream.flash_finale(&"forest")
	await _show_angel(dream)
	if dream and dream.has_method("note_angel_appeared"):
		dream.note_angel_appeared()
	await _run_angel_dialogue()

	if dream and dream.has_method("run_finale_void"):
		await dream.run_finale_void(self)
	elif dream and dream.has_method("finish_dream"):
		dream.finish_dream()


func _open_impact_camera(tree: Node3D) -> void:
	var from := get_viewport().get_camera_3d()
	if from == null:
		return
	_impact_cam = Camera3D.new()
	_impact_cam.name = "TreeImpactView"
	_impact_cam.fov = from.fov
	_impact_cam.near = .030
	_impact_cam.far = from.far
	add_child(_impact_cam)
	var eye := from.global_transform
	_impact_cam.global_transform = eye
	_impact_cam.make_current()
	var toward := tree.global_position + Vector3.UP * 2.30
	if eye.origin.distance_squared_to(toward) > .05:
		var framing := eye.interpolate_with(eye.looking_at(toward, Vector3.UP), .56)
		var gaze := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		gaze.tween_property(_impact_cam, "global_transform", framing, fall_duration * .71)


func _take_visible_impact() -> void:
	if is_instance_valid(_impact_cam):
		var standing := _impact_cam.global_transform
		var squeezed := standing
		squeezed.origin += Vector3.DOWN * .48 + standing.basis.x * .065 + standing.basis.z * .056
		squeezed.basis = squeezed.basis.rotated(standing.basis.z, -.11)
		var hit := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		hit.tween_property(_impact_cam, "global_transform", squeezed, .145)
		var sinking := squeezed
		sinking.origin += Vector3.DOWN * .22 + standing.basis.z * .055
		hit.tween_property(_impact_cam, "global_transform", sinking, .31).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# The compressed impact is readable before the first frame of blackout.
	await get_tree().create_timer(.165, false, true).timeout
	var curtain := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	curtain.tween_property(_overlay, "color:a", 1.0, .285)
	await curtain.finished
	_overlay.color = Color.BLACK


func retire_forest_cutscene() -> void:
	_pinned = false
	_angel_shown = false
	for element: Node in [_angel_sprite, _angel_light, _halo, _overlay]:
		if is_instance_valid(element):
			element.hide()
	if is_instance_valid(_motes):
		_motes.emitting = false
		_motes.hide()
	if is_instance_valid(_under_tree):
		_under_tree.queue_free()


func _get_player() -> Node3D:
	var player := get_tree().get_first_node_in_group("player")
	if player == null:
		player = get_node_or_null(player_path)
	if player == null and _dream:
		player = _dream.find_child("Player", true, false)
	return player as Node3D


func _fade_tree_glow() -> void:
	if _tree_glow == null:
		return
	var tw := create_tween()
	tw.tween_property(_tree_glow, "light_energy", 0.0, 0.35)


func _shift_tree_aside(tree: Node, onto_yaw: float) -> void:
	if tree == null or side_shift_deg <= 0.0:
		return
	# Доворачиваем упавшее дерево вокруг своей оси: крона уходит вбок,
	# часть ветвей остаётся в кадре по краям, центр свободен для Ангела.
	tree.rotation = Vector3(deg_to_rad(fall_angle_deg), onto_yaw + deg_to_rad(side_shift_deg), 0.)


func _run_angel_dialogue() -> void:
	if angel_dialogue_path.is_empty():
		return
	var res: DialogueResource = load(angel_dialogue_path)
	if res == null:
		return
	var balloon := DialogueManager.show_dialogue_balloon_scene(balloon_scene, res, "start")
	var line := balloon.get_node_or_null("%DialogueLabel") as DialogueLabel
	if line and _angel_sprite and _angel_sprite.has_method("set_mouth_open"):
		line.spoke.connect(_on_angel_glyph.bind(line))
		line.finished_typing.connect(_reset_angel_speech)
		line.skipped_typing.connect(_reset_angel_speech)
		balloon.tree_exiting.connect(_reset_angel_speech, CONNECT_ONE_SHOT)
	while true:
		var ended: DialogueResource = await DialogueManager.dialogue_ended
		if ended == res:
			break

func _reset_angel_speech() -> void:
	if is_instance_valid(_angel_sprite) and _angel_sprite.has_method("set_mouth_open"):
		_angel_sprite.call("set_mouth_open",0.)

func _on_angel_glyph(letter: String, _idx: int, _speed: float, line: DialogueLabel) -> void:
	if not is_instance_valid(line.dialogue_line) or line.dialogue_line.character != "Ангел":
		_reset_angel_speech()
		return
	var lower := letter.to_lower()
	var opening := .82 if "аеёиоуыэюяaeiouy".contains(lower) and not lower.is_empty() else (.30 if lower != lower.to_upper() else 0.)
	_angel_sprite.call("set_mouth_open",opening)

func _cache_environment() -> void:
	var we: WorldEnvironment = null
	if world_env_path != NodePath():
		we = get_node_or_null(world_env_path) as WorldEnvironment
	if we == null:
		var root := get_tree().current_scene
		if root:
			we = root.find_child("WorldEnvironment", true, false) as WorldEnvironment
	if we and we.environment:
		_env = we.environment
		_orig_ambient = _env.ambient_light_energy
		_orig_fog_density = _env.fog_density
		_orig_fog_color = _env.fog_light_color
		_orig_bg = _env.background_color


func _darken_world(fog_target: float, ambient_target: float, duration: float) -> void:
	if _env == null:
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_env, "fog_density", fog_target, duration).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_env, "ambient_light_energy", ambient_target, duration).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_env, "fog_light_color", dark_fog_color, duration)
	tw.tween_property(_env, "background_color", dark_bg_color, duration)


func _brighten_world(duration: float) -> void:
	if _env == null:
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_env, "fog_density", _orig_fog_density * 1.4, duration).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_env, "ambient_light_energy", _orig_ambient * 1.1, duration).set_trans(Tween.TRANS_SINE)
	tw.tween_property(_env, "fog_light_color", lit_fog_color, duration)
	tw.tween_property(_env, "background_color", lit_bg_color, duration)


func _setup_cutscene_camera(player: Node3D, snap := false) -> void:
	# Камера катсцены: если в сцене есть CutsceneCam (Camera3D) — используем её
	# как есть (позиция/поворот/крен/FOV из редактора). Иначе создаём кодом.
	var scene_cam := get_node_or_null(cutscene_cam_path) as Camera3D
	var scene_target := Transform3D.IDENTITY
	if scene_cam:
		_cam = scene_cam
		scene_target = scene_cam.global_transform
	else:
		if _cam == null:
			_cam = Camera3D.new()
			_cam.name = "DreamCutsceneCamera"
			_cam.fov = cam_fov
			_cam.near = 0.05
			add_child(_cam)

	var viewport_cam := get_viewport().get_camera_3d()
	if viewport_cam and viewport_cam != _cam:
		_cam.global_transform = viewport_cam.global_transform
	var from_xform := _cam.global_transform

	# Цель: камера лежит на снегу у головы игрока и смотрит вверх-вперёд.
	var p: Vector3 = player.global_position if player else Vector3.ZERO
	# Где Ангел стоит в сцене (AngelSprite в редакторе) — там он и в игре.
	# Если спрайта нет — берём маркер AngelAnchor, иначе смещение от игрока.
	var angel_pos: Vector3
	if _angel_sprite:
		angel_pos = _angel_sprite.global_position
	else:
		var angel_anchor := get_node_or_null(angel_anchor_path) as Node3D
		angel_pos = angel_anchor.global_position if angel_anchor else p + angel_offset
	_angel_base_pos = angel_pos
	if _angel_sprite:
		if _angel_mat:
			_angel_mat.set_shader_parameter("appear", 0.0)
	if _angel_light:
		_angel_light.position = Vector3(angel_pos.x, angel_pos.y - 0.3, angel_pos.z + 0.5)
		_angel_light.omni_range = 10.0
		_angel_light.light_energy = 0.0

	var target: Transform3D
	if scene_cam:
		target = scene_target
	else:
		var cam_anchor := get_node_or_null(cam_anchor_path) as Node3D
		var target_pos: Vector3 = cam_anchor.global_position if cam_anchor else p + cam_offset
		target = Transform3D(Basis.IDENTITY, target_pos)
		target = target.looking_at(angel_pos + cam_look_bias, Vector3.UP)
		# Крен — камера действительно «лежит на боку» в снегу
		target.basis = target.basis.rotated(target.basis.z, deg_to_rad(cam_roll_deg))
	_cam_base = target
	if snap:
		_cam.global_transform = target
		_cam.make_current()
		_pinned = true
		return

	_cam.global_transform = from_xform
	_cam.make_current()
	var tw := create_tween()
	tw.tween_property(_cam, "global_transform", target, cam_move_duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): _pinned = true)


func _build_dark_overlay() -> void:
	if _overlay:
		return
	# layer 0: перекрывает 3D, но остаётся ПОД подсказками игрока (у него layer 1)
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	_overlay = ColorRect.new()
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.color = Color(0.01, 0.012, 0.02, 0.0)
	layer.add_child(_overlay)


func _build_angel_fx(dream: Node) -> void:
	if dream == null or _halo != null:
		return
	# Only a bounded body of air at the real moving AngelLight.
	_halo = MeshInstance3D.new()
	_halo.name = "AngelHalo"
	var cloud := AIR_MESHES.puff(Color(.95,.83,.65), .10, .020)
	var hmat := cloud.material as ShaderMaterial
	hmat.set_shader_parameter("energy", 0.0)
	hmat.render_priority = -1
	_halo.mesh = cloud
	_halo.scale = Vector3.ONE * halo_scale * .48
	_halo.position = _angel_base_pos + halo_offset
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	dream.add_child(_halo)

	# Светящаяся «пыль»/перья, всплывающие вокруг Ангела
	_motes = CPUParticles3D.new()
	_motes.name = "AngelMotes"
	_motes.amount = 58
	_motes.lifetime = 3.4
	_motes.preprocess = 0.4
	_motes.randomness = 0.6
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_motes.emission_sphere_radius = 0.8
	_motes.direction = Vector3(0, 1, 0)
	_motes.spread = 40.0
	_motes.gravity = Vector3(0, 0.3, 0)
	_motes.initial_velocity_min = 0.1
	_motes.initial_velocity_max = 0.32
	_motes.scale_amount_min = 0.02
	_motes.scale_amount_max = 0.041
	_motes.color = Color(1.0, 0.88, 0.62, 0.9)
	_motes.local_coords = false
	_motes.position = _angel_base_pos
	_motes.emitting = false
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.vertex_color_use_as_albedo = true
	var pmesh := SphereMesh.new()
	pmesh.radius = 0.23
	pmesh.height = 0.51
	pmesh.radial_segments = 4
	pmesh.rings = 1
	pmesh.material = pm
	_motes.mesh = pmesh
	_motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_motes.color_ramp = AIR_MESHES.life_ramp(
			PackedFloat32Array([0., .17, .61, 1.]), PackedFloat32Array([0., .76, .50, 0.]))
	dream.add_child(_motes)


func _set_appear(v: float) -> void:
	if _angel_mat:
		_angel_mat.set_shader_parameter("appear", v)


func _set_glow(v: float) -> void:
	if _angel_mat:
		_angel_mat.set_shader_parameter("glow_strength", v)
	elif _angel_sprite and _angel_sprite.has_method("set_glow_strength"):
		_angel_sprite.call("set_glow_strength", v)


func _show_angel(dream: Node) -> void:
	if dream == null:
		return
	_angel_shown = true
	_build_angel_fx(dream)
	var duration := angel_appear_duration
	var arrival := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if is_instance_valid(_under_tree):
		arrival.tween_property(_under_tree,"volume_db",-60.,duration*.68)
		arrival.tween_callback(_under_tree.queue_free).set_delay(duration*.7)
	_play_sfx(preload("res://assets/audio/story_a/dream_angel_arrives.wav"),-8.,"DreamAngelArrives")
	if _motes:
		_motes.emitting = true
	if _halo:
		var hmat := (_halo.mesh as SphereMesh).material as ShaderMaterial
		arrival.tween_method(func(v: float): hmat.set_shader_parameter("energy",v),0.,1.,duration*.55)
	if _angel_light:
		arrival.tween_property(_angel_light,"light_energy",angel_light_energy,duration*.68)
	if _angel_sprite:
		_angel_sprite.visible = true
		if _angel_sprite is Sprite3D:
			_angel_sprite.modulate = Color(1.,.97,.88,1.)
		_angel_sprite.scale = _angel_base_scale*.92
		arrival.tween_property(_angel_sprite,"scale",_angel_base_scale,duration)
		arrival.tween_method(_set_appear,0.,1.,duration*.82).set_delay(duration*.18).set_trans(Tween.TRANS_LINEAR)
		arrival.tween_method(_set_glow,angel_glow_from,angel_glow_to,duration)
	arrival.tween_property(_overlay,"color:a",lit_overlay_alpha,duration*.83)
	_brighten_world(duration*.78)
	await arrival.finished
	await get_tree().create_timer(.86,false).timeout


func _hide_hud_prompts(player: Node) -> void:
	for n in ["PromptLabel", "HoldProgressBar", "ToastBar", "StatusLabel", "Crosshair"]:
		var node := player.find_child(n, true, false)
		if node is CanvasItem:
			node.visible = false


func _play_sfx(stream: AudioStream, db: float, cue_name: String) -> void:
	var p := AudioStreamPlayer.new()
	p.name = cue_name
	p.stream = stream
	p.volume_db = db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()


func _play_under_tree() -> void:
	_under_tree = AudioStreamPlayer.new()
	_under_tree.name = "UnderTree"
	var loop_stream := preload("res://assets/audio/story_a/dream_1_under_tree.ogg").duplicate() as AudioStreamOggVorbis
	loop_stream.loop = true
	_under_tree.stream = loop_stream
	_under_tree.volume_db = -58.0
	add_child(_under_tree)
	_under_tree.play()
	create_tween().tween_property(_under_tree, "volume_db", -13.0, .68)


func _process(delta: float) -> void:
	_t += delta
	# Пульс подсветки дерева, которое нужно срубить (пока катсцена не началась)
	if _tree_glow and not _cutscene_running:
		var armed: bool = not _dream or not _dream.has_method("can_chop_tree") or _dream.axe_taken
		_tree_glow.light_energy = maxf(0.0, _tree_glow_base + sin(_t * tree_glow_pulse_speed) * tree_glow_pulse) if armed else 0.0

	if _cam == null or not _pinned:
		return
	# Дыхание + остаточная тряска: камера «лежит» и чуть покачивается
	var breath := sin(_t * 1.7) * cam_breath_amp
	var off := Vector3(0.0, breath, 0.0)
	if _shake > 0.0:
		_shake = maxf(_shake - delta * 1.6, 0.0)
		off += Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * 0.05 * _shake
	_cam.global_transform = Transform3D(_cam_base.basis, _cam_base.origin + off)

	# Ангел мягко парит в воздухе
	if _angel_shown and _halo:
		var bob := Vector3(0.0, sin(_t * angel_bob_speed) * angel_bob_amp, 0.0)
		_halo.position = _angel_base_pos + halo_offset + bob
		if _angel_sprite:
			_angel_sprite.position = _angel_base_pos + bob
		if _angel_light:
			_angel_light.position = _angel_base_pos + Vector3(0.0, -0.3, 0.5) + bob
