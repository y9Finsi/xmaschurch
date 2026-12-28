extends Node3D
## Story variant of the authored phone-dream room. It keeps its existing
## furniture and chair interactor, without running any phone-dream logic.
signal conversation_requested

const SeatedAngel := preload("res://scenes/characters/angelessa/angelessa_3d.gd")
const COPY := [
	["ГГ", "Что это были за существа на кладбище?"],
	["Ангелесса", "Я знаю, что ты их видел."],
	["ГГ", "Они хотели меня убить?"],
	["Ангелесса", "Нет."],
	["ГГ", "Тогда чего они хотели?"],
	["Ангелесса", "Вернуть тебя.", 1.0],
	["ГГ", "Куда?"],
	["Ангелесса", "Туда, где я тебя нашла.", 1.15],
	["ГГ", "Почему я не могу просто вернуться домой? К чему все эти испытания? Ты проверяешь меня?"],
	["Ангелесса", "Если бы я ничего не сделала, ты бы уже умер."],
	["Ангелесса", "Ты и храм сейчас очень уязвимы, поэтому следи, чтобы входные двери в храм всегда были закрыты, иначе работы будет вдвое больше."],
	["ГГ", "О чём ты говоришь? Почему я должен это делать?"],
	["Ангелесса", "Я не могу сказать точно. Но дам тебе два совета: держи крест ближе к себе и никому не доверяй ночью. Даже тем, кому думаешь, что можешь доверять."],
	["ГГ", "Да о чём ты?"],
	["Ангелесса", "Просыпайся."],
]

@onready var chair: StaticBody3D = $HeroChair
@onready var _angel: SeatedAngel = $AngelChair/Angelessa
@onready var _voice_anchor: Marker3D = $AngelChair/VoiceAnchor
var _actor: CharacterBody3D
var awaiting_hero := false
var _retry_wake := false

func play(actor: CharacterBody3D, destination: String) -> void:
	_actor = actor
	_actor.can_move = false
	_actor.set_look_enabled(false)
	_actor.set_dream_conventions(true, true)
	_actor.set_hud_suppressed(false)
	_actor.set_scripted_pause_allowed(true)
	_actor.global_position = to_global(Vector3(1.7, 0.1, 2.2))
	_actor.velocity = Vector3.ZERO
	var facing: Vector3 = $TableSet.global_position - _actor.global_position
	_actor.rotation.y = atan2(-facing.x, -facing.z)
	_actor.head.rotation.x = -.10
	_actor.reset_physics_interpolation()
	_angel.get_node("Quad").layers = 2
	_angel.show()
	_angel.set_arrival(1.0)
	if SceneHandoff.covering(destination):
		await SceneHandoff.destination_revealed

	await _await_chair(false)
	for line in COPY:
		await _actor.say_manual_line(line[1], line[0])
		if line.size() > 2:
			await get_tree().create_timer(line[2], false).timeout

func retry_wake() -> void:
	await _await_chair(true)


func _await_chair(retry: bool) -> void:
	_allow_approach(retry)
	await conversation_requested
	await _turn_to_angel()


func _allow_approach(retry: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_actor.set_look_enabled(true)
	_actor.can_move = true
	_actor.set_interaction_hidden(false)
	_actor.crosshair.visible = TapePreferences.aim and not _actor.is_world_hud_masked()
	_actor.lock_interact_until_released()
	awaiting_hero = true
	_retry_wake = retry
	_actor.show_temp_hint("Не удалось проснуться. Подойти к креслу и повторить" if retry else "Подойти к креслу напротив Ангелессы", 3.2, false, "")

func interaction_prompt(kind: String) -> String:
	if kind == "chair" and awaiting_hero and _actor.global_position.distance_to(chair.global_position) < 1.85:
		return "[E] Повторить пробуждение" if _retry_wake else "[E] Поговорить с Ангелессой"
	return ""

func use_fixture(kind: String) -> void:
	if interaction_prompt(kind).is_empty():
		return
	awaiting_hero = false
	_actor.velocity = Vector3.ZERO
	_actor.can_move = false
	_actor.set_look_enabled(false)
	_actor.lock_interact_until_released()
	_actor.set_interaction_hidden(true)
	_actor.crosshair.hide()
	conversation_requested.emit()

func _turn_to_angel() -> void:
	var direction: Vector3 = _voice_anchor.global_position - _actor.head.global_position
	var yaw := atan2(-direction.x, -direction.z)
	var pitch := atan2(direction.y, Vector2(direction.x, direction.z).length())
	var tween := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_actor, "rotation:y", _actor.rotation.y + angle_difference(_actor.rotation.y, yaw), .40)
	tween.tween_property(_actor.head, "rotation:x", pitch, .40)
	await tween.finished
	_actor.set_look_enabled(true)
