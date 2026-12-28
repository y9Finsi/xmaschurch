extends Node

const Cues := preload("res://scripts/game_cues.gd")
const TAPE_FX := preload("res://assets/shaders/dream_tape_fx.gdshader")
const FestiveAudience := preload("res://scenes/dreams/festive_red_room.gd")
const FESTIVE_DREAM := "res://scenes/dreams/marusia_festive_dream/festive_dream.tscn"
const SHARED_RED_ROOM := "res://scenes/dreams/red_room_authored.tscn"

const DemonGirl := preload("res://scenes/characters/demon_girl_3d.gd")
const UI := preload("res://scenes/ui/tape_ui.gd")

## Сон 2 (Катсцена в Красной комнате): Ангел №3 -> глитч/красный свет -> Демоница №2 с выбором -> возврат в День 3.

@export var dream_root_path: NodePath = NodePath("..")
@export var room_light_path: NodePath

@onready var _demon: DemonGirl = $"../DemonActor"
@onready var _face_key: OmniLight3D = $"../DemonFaceKey"

var _from_festive := false
var _choice_ui: CanvasLayer = null
var _previous_choice_mouse := Input.MOUSE_MODE_CAPTURED


func _ready() -> void:
	# Capture the handoff source while its persistent curtain is still active.
	_from_festive = SceneHandoff.coming_from(FESTIVE_DREAM)
	call_deferred("_run_cutscene")


func _run_cutscene() -> void:
	var dream := get_node_or_null(dream_root_path)
	if not dream:
		return
	if _from_festive:
		var festive_player := dream.get_node_or_null("Player") as CharacterBody3D
		if festive_player:
			var audience := _mount_festive_room(dream as Node3D)
			if audience:
				var original_light := get_node_or_null(room_light_path) as OmniLight3D
				if original_light:
					original_light.light_energy = .30
				await audience.play(festive_player, dream.scene_file_path)
				# A failed load returns to the chair; the finished conversation
				# is not replayed and does not become a choice or a score.
				while is_inside_tree() and is_instance_valid(audience):
					if await dream.request_wake() == OK:
						break
					if not is_inside_tree() or not is_instance_valid(audience):
						break
					await audience.retry_wake()
				return
	dream.set_player_locked(true)
	var player := get_tree().get_first_node_in_group("player")
	if player:
		player.set_interaction_hidden(true)
		player.crosshair.hide()
	var amb := AudioStreamPlayer.new()
	amb.name = "RedRoomIntrusion"
	var loop_stream := preload("res://assets/audio/story_a/dream_3_intrusion.ogg").duplicate() as AudioStreamOggVorbis
	loop_stream.loop = true
	amb.stream = loop_stream
	amb.volume_db = -48.0
	add_child(amb)
	amb.play()
	create_tween().tween_property(amb, "volume_db", -14.0, .85)
	await get_tree().create_timer(.92,false).timeout
	await dream.show_entity("angel",.95,2.42)
	await get_tree().create_timer(.7,false).timeout
	await dream.say_manual("«Последний день. Остался только крест на крыше...»", "Ангел")

	# Врывается Демоница №2: свет краснеет, Ангел гаснет
	var light: OmniLight3D = get_node_or_null(room_light_path)
	if light:
		var tw := create_tween()
		tw.set_parallel(true)
		tw.tween_property(light, "light_color", Color(0.86, 0.25, 0.35), 0.34)
		tw.tween_property(light, "light_energy", 1.66, 0.34)
	create_tween().tween_property(amb, "volume_db", -22.0, .20)
	if is_instance_valid(_demon):
		_demon.prepare_pose_textures(DemonGirl.Emotion.THINKING)
	await dream.hide_entity("angel", .88)
	await get_tree().create_timer(.72,false).timeout
	var reveal := AudioStreamPlayer.new()
	reveal.name = "RedRoomDemonCue"
	reveal.stream = preload("res://assets/audio/story_a/dream_3_reveal.wav")
	reveal.volume_db = -10.0
	add_child(reveal)
	reveal.finished.connect(reveal.queue_free)
	reveal.play()
	await _reveal_actor()
	await get_tree().create_timer(.74,false).timeout
	_demon.emotion = DemonGirl.Emotion.THINKING
	_demon.prepare_pose_textures(DemonGirl.Emotion.ANGRY)
	create_tween().tween_property(amb, "volume_db", -16.0, 1.45)
	await dream.say_manual("«Она врёт тебе. Ты уже замёрз в том лесу.»", "Демоница")
	_demon.emotion = DemonGirl.Emotion.ANGRY
	_demon.prepare_pose_textures(DemonGirl.Emotion.GRIN)
	_show_choice(dream)


func _mount_festive_room(dream: Node3D) -> FestiveAudience:
	var shared := load(SHARED_RED_ROOM) as PackedScene
	if shared == null:
		return null
	var room := shared.instantiate() as Node3D
	if room == null:
		return null
	# The shared authored set never instantiates the phone story, another
	# Player, or its UI. The direct cutscene keeps its own light/material
	# variant; swap only the decor whose names the shared set actually owns.
	room.set_script(FestiveAudience)
	room.name = "FestiveAudience"
	for child in room.get_children():
		var previous := dream.get_node_or_null(NodePath(String(child.name)))
		if previous != null:
			dream.remove_child(previous)
			previous.queue_free()
	dream.add_child(room)
	return room as FestiveAudience


func _reveal_actor() -> void:
	_demon._material.albedo_color = Color(.87, .82, .82, 0.0)
	_demon._material.roughness = .88
	_demon._material.metallic_specular = .18
	_demon.visible = true
	_pulse_tape_reveal()
	Cues.scare(self,.87)
	_demon.play_action()
	var reveal := create_tween().set_parallel(true)
	reveal.tween_property(_face_key, "light_energy", 1.24, 1.36)
	reveal.tween_method(_set_reveal_opacity, 0.0, 1.0, 1.06)
	await reveal.finished



func _set_reveal_opacity(progress: float) -> void:
	# Establish the silhouette during the tape tear, then settle to the
	# existing fully visible pose. Dialogue cue length remains the same.
	var alpha := .56 * smoothstep(.035, .23, progress) + .41 * smoothstep(.21, 1.0, progress)
	var tint := _demon._material.albedo_color
	tint.a = alpha
	_demon._material.albedo_color = tint


func _pulse_tape_reveal() -> void:
	# The cue rides over the 3D frame, never the subtitles or the choice UI.
	var layer := CanvasLayer.new()
	layer.name = "DemonTapeCue"
	layer.layer = -1
	add_child(layer)
	var copy := BackBufferCopy.new()
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	layer.add_child(copy)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(rect)
	var mat := ShaderMaterial.new()
	mat.shader = TAPE_FX
	rect.material = mat
	var pulse := create_tween()
	pulse.tween_method(_set_tape_burst.bind(mat), .0, .88, .14)
	pulse.tween_method(_set_tape_burst.bind(mat), .88, .0, .42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	pulse.tween_callback(layer.queue_free)


func _set_tape_burst(value: float, mat: ShaderMaterial) -> void:
	mat.set_shader_parameter(&"burst", value)
	mat.set_shader_parameter(&"tape_phase", value * .65)


func _show_choice(dream: Node, retry := false) -> void:
	_previous_choice_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_choice_ui = UI.choices(self, "Не удалось проснуться. Повторить выбор?" if retry else "«Откажись от неё прямо сейчас.»", [
		["Отвергнуть", _choose.bind(dream, false)], ["Поддаться", _choose.bind(dream, true)],
	], true, "Демоница")


func _choose(dream: Node, accepted: bool) -> void:
	if not is_instance_valid(_choice_ui):
		return
	_choice_ui.hide()
	_choice_ui.queue_free()
	_choice_ui = null
	Input.mouse_mode = _previous_choice_mouse
	if accepted:
		_demon.emotion = DemonGirl.Emotion.GRIN
		await dream.say_manual("...холод будто отступает.")
	else:
		await dream.say_manual("Нет. Я дойду до утра.")
	var outcome := func():
		GameState.red_room_answer = GameState.RedRoomAnswer.TRUST_DEMON if accepted else GameState.RedRoomAnswer.TRUST_ANGEL
		GameState.temptation += int(accepted)
		GameState.faith += int(not accepted)
	if await dream.request_wake(outcome) != OK and is_inside_tree():
		var player := get_tree().get_first_node_in_group("player")
		if is_instance_valid(player):
			player.lock_interact_until_released()
		_show_choice(dream, true)
