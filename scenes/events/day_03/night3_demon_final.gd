extends StaticBody3D

const UI := preload("res://scenes/ui/tape_ui.gd")
const DemonGirl = preload("res://scenes/characters/demon_girl_3d.gd")
const DEMON_SCENE = preload("res://scenes/characters/demon_girl_3d.tscn")

const NEAREST_STAGE_DISTANCE := 1.8
const PLAYER_FACING_OFFSET := 0.65

## Финальная исповедь Демоницы №3 у алтаря (мини-катсцена в 3 акта):
## 1. Подсвечивается багровым светом, игрок заблокирован и сфокусирован на ней.
## 2. Три давящие реплики о жене, ёлке и сугробе — Демоница медленно приближается.
## 3. Финальный выбор с вспышкой (белой для Ангела / кровавой для Демона) и переходом к концовке.

var _available: bool = false
var _choice_ui: CanvasLayer = null
var _choice_mouse_before := Input.MOUSE_MODE_CAPTURED
var _demon_light: OmniLight3D = null
var _face_light: OmniLight3D = null
var _flash_layer: CanvasLayer = null
var _flash_rect: ColorRect = null

var sprite: DemonGirl
var _pose_textures: Array[Texture2D] = []
var _pose_warming := -1
var _pose_warmup_done := false


func prepare_pose_textures(index := 0) -> void:
	if _pose_warming == index:
		return
	_pose_warming = index
	_pose_warmup_done = false
	_pose_textures.clear()
	_warm_while_alive(get_tree(), weakref(self), index)


static func _warm_while_alive(tree: SceneTree, actor_ref: WeakRef, index: int) -> void:
	# Drain the sole in-flight request if a retry removes the altar. Only retain
	# the next pose; the currently displayed layers already own their textures.
	for path in DemonGirl.pose_texture_paths(index):
		var actor = actor_ref.get_ref()
		if not is_instance_valid(actor) or not actor.is_inside_tree() or actor._pose_warming != index:
			return
		if ResourceLoader.load_threaded_request(path, "Texture2D") != OK:
			continue
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			await tree.process_frame
		var tex: Texture2D
		if ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			tex = ResourceLoader.load_threaded_get(path) as Texture2D
		actor = actor_ref.get_ref()
		if not is_instance_valid(actor) or not actor.is_inside_tree() or actor._pose_warming != index:
			return
		if tex:
			actor._pose_textures.append(tex)
		await tree.process_frame
	var actor = actor_ref.get_ref()
	if is_instance_valid(actor) and actor.is_inside_tree() and actor._pose_warming == index:
		actor._pose_warmup_done = true


func _show_actor_pose(pose: DemonGirl.Emotion) -> void:
	sprite.emotion = pose
	if pose < DemonGirl.Emotion.GRIN:
		prepare_pose_textures(int(pose) + 1)
	else:
		_pose_warming = -1
		_pose_warmup_done = false
		_pose_textures.clear()

func set_available(on: bool) -> void:
	_available = on
	visible = on
	collision_layer = 1 if on else 0
	collision_mask = 1 if on else 0
	# Создаём постоянно обновляемый SubViewport только у финального алтаря.
	if on and not sprite:
		sprite = DEMON_SCENE.instantiate()
		sprite.name = "AltarDemoness"
		sprite.world_height = 2.1
		add_child(sprite)
		$Sprite3D.hide()
		prepare_pose_textures(DemonGirl.Emotion.THINKING)
	if on and not _demon_light:
		# Красный остаётся акцентом у алтаря, а не заливкой всей сцены.
		_demon_light = _make_light(Color(0.82, 0.25, 0.20), 0.7, 4.5)
		_demon_light.position = Vector3(0, 2.02, -0.44)
		_face_light = _make_light(Color(0.69, 0.73, 0.83), 0.84, 3.1)
		_face_light.position = Vector3(0.25, 1.90, 1.25)


func _make_light(color: Color, energy: float, distance: float) -> OmniLight3D:
	var lamp := OmniLight3D.new()
	lamp.light_color = color
	lamp.light_energy = energy
	lamp.omni_range = distance
	add_child(lamp)
	return lamp


func get_prompt() -> String:
	return "[E] Подойти к Демонице"


func interact(player: Node = null) -> void:
	if not _available:
		return
	_available = false
	collision_layer = 0
	collision_mask = 0
	await _run_final_cutscene(player)


func _run_final_cutscene(player: Node) -> void:
	var body := player as Node3D
	var head: Node3D = player.get_node_or_null("Head") if is_instance_valid(player) else null
	if head:
		player.can_move = false
		player.set_look_enabled(false)
		player.set_interaction_hidden(true)
		player.crosshair.hide()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Мягкий перевод существующей камеры от первого лица; без скачка позиции или FOV.
	var focus := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	focus.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if head:
		var from_yaw := body.rotation.y
		var from_pitch := head.rotation.x
		focus.tween_method(func(weight: float):
			_frame_actor(body, head, from_yaw, from_pitch, weight), 0.0, 1.0, 0.34)
	else:
		focus.tween_interval(0.34)
	if _demon_light:
		focus.parallel().tween_property(_demon_light, "light_energy", 1.06, 0.5)

	_show_actor_pose(DemonGirl.Emotion.THINKING)
	_play_score(preload("res://assets/audio/story_a/altar_thinking.wav"), -11.0, "AltarThinking")
	await _say_and_wait(player, "«Ты правда думаешь, что успеешь?»")

	_show_actor_pose(DemonGirl.Emotion.ANGRY)
	if body:
		# Зазор считаем вдоль подхода: актриса не проходит сквозь игрока сбоку.
		var horizontal := body.global_position - sprite.global_position
		horizontal.y = 0.0
		var step := minf(.62, maxf(horizontal.length() - NEAREST_STAGE_DISTANCE, 0.0))
		var direction := global_basis.inverse() * horizontal.normalized()
		var from := sprite.position
		var move := create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
		move.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		move.tween_method(func(progress: float):
			sprite.position = from + direction * step * progress
			if _face_light:
				_face_light.position = Vector3(0.25, 1.90, 1.25) + direction * step * progress
			if head:
				_frame_actor(body, head, 0.0, 0.0, 1.0)
		, 0.0, 1.0, 1.4)
	await _say_and_wait(player, "«Она ждала с мандаринами… пока ты лежал в сугробе.»")

	_show_actor_pose(DemonGirl.Emotion.GRIN)
	_play_score(preload("res://assets/audio/story_a/altar_offer.wav"), -10.0, "AltarOffer")
	if _demon_light:
		var warmth := create_tween()
		warmth.tween_property(_demon_light, "light_energy", 1.34, 0.55)
	await _say_and_wait(player, "«Здесь тебя никто не осуждает. Останься моим пастырем.»")

	_show_final_choice(player)


func _frame_actor(body: Node3D, head: Node3D, from_yaw: float, from_pitch: float, weight: float) -> void:
	var gaze := sprite.global_position + Vector3.UP * (sprite.world_height * PLAYER_FACING_OFFSET)
	var dir := head.global_position.direction_to(gaze)
	body.rotation.y = lerp_angle(from_yaw, atan2(-dir.x, -dir.z), weight)
	head.rotation.x = lerpf(from_pitch, atan2(dir.y, Vector2(dir.x, dir.z).length()), weight)


func _show_final_choice(player: Node) -> void:
	if is_instance_valid(_choice_ui):
		return
	_choice_mouse_before = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_instance_valid(player):
		player.hint_label.hide()
		player.mask_world_hud(true)
	_choice_ui = UI.choices(self, "«Кем ты останешься?»", [
		["Отвергнуть тьму и вернуться к семье", _finish.bind(false, player)],
		["Принять её предложение", _finish.bind(true, player)],
	], true, "Демоница")


func _finish(accepted: bool, player: Node) -> void:
	if not _choice_ui:
		return
	_choice_ui.hide()
	_choice_ui.queue_free()
	_choice_ui = null
	Input.mouse_mode = _choice_mouse_before
	if is_instance_valid(player):
		player.mask_world_hud(false)
	if accepted:
		GameState.temptation += 1
	else:
		GameState.faith += 1

	var go_demon := accepted and (GameState.temptation >= 3 or GameState.temptation > GameState.faith)
	_flash_layer = CanvasLayer.new()
	_flash_layer.layer = 18
	add_child(_flash_layer)
	_flash_rect = ColorRect.new()
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.color = Color(0.65, 0.02, 0.03, 0.0) if go_demon else Color(1.0, 0.96, 0.85, 0.0)
	_flash_layer.add_child(_flash_rect)

	if go_demon:
		_play_score(preload("res://assets/audio/story_a/altar_demon.wav"), -8.0, "AltarDemon")
		await _say_and_wait(player, "«Добро пожаловать домой, пастырь.»")
	else:
		_play_score(preload("res://assets/audio/story_a/altar_home.wav"), -10.0, "AltarHome")
		var farewell := "«Я всё ещё слышу их. Мне домой.»" if accepted else "«Дальше ты сам.»"
		await _say_and_wait(player, farewell, "ГГ" if accepted else "Ангел")

	var tw := create_tween()
	tw.tween_property(_flash_rect, "color:a", 1.0, 1.6)
	await tw.finished
	await get_tree().create_timer(0.6).timeout
	GameState.trigger_ending("demon" if go_demon else "angel")


func _say_and_wait(player: Node, text: String, speaker := "Демоница") -> void:
	if is_instance_valid(player) and player.has_method("say_manual_line"):
		await player.say_manual_line(text, speaker)


func _play_score(stream: AudioStream, volume_db: float, cue_name: String) -> void:
	var p := AudioStreamPlayer.new()
	p.name = cue_name
	p.stream = stream
	p.volume_db = volume_db
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
