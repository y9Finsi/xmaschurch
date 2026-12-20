@tool
class_name ConfessionData
extends Resource

## Карточка прихожанина для исповеди.
## Создаётся как .tres ресурс в data/confessions/ и редактируется через
## плагин «Confession Studio» (док в редакторе) или в Инспекторе.
##
## Структура реплик и последствий полностью data-driven: движок исповеди
## (scenes/events/confession/confessional.gd) читает только эти поля и не содержит текстов.
## Тексты и выборы проигрываются через Dialogue Manager из .dialogue
## (data/dialogues/<id>.dialogue), который экспортируется из этих полей
## (scripts/confession_exporter.gd, кнопка «Сохранить» в Confession Studio).

@export_group("Основное")
@export var id: String = ""
@export var penitent_name: String = ""
@export_range(0, 3) var day: int = 0
@export var order: int = 0
@export var silhouette_texture: Texture2D
@export var expressions: Dictionary = {}
## Ссылка на .dialogue (Dialogue Manager). Если не задана — берётся
## data/dialogues/<id>.dialogue (см. get_dialogue()).
@export var dialogue: Resource
## A cinematic can designate its .dialogue as the primary source.
@export var manual_dialogue_source := false
@export var performance: CharacterDef
@export var start_node: String = "start"
@export_range(0.5, 1.5, 0.05) var voice_pitch: float = 1.0
@export var priest_name: String = "Батюшка"
@export_group("Постановка")
## Маркер входа под ConfessionPoints (Entry / Waiting / Close / любой свой).
@export var entry_point: String = "Waiting"
## Маркер, где прихожанин останавливается (Stop / Close / Lectern / свой).
@export var stop_point: String = "Stop"
## Маркер ухода (Exit / Vestibule / свой).
@export var exit_point: String = "Exit"
@export_range(1.2, 1.5, 0.05) var walk_speed: float = 1.35
@export_range(0.9, 2.1, 0.01) var height: float = 1.75
@export var vanish_on_leave: bool = false
## Анимация спрайта: none / breathing (дыхание, как у Demon Girl) / tremble / float.
@export_enum("none", "breathing", "tremble", "float") var animation: String = "breathing"
@export_range(0.2, 3.0, 0.05) var animation_speed: float = 1.0
@export_range(0.0, 2.0, 0.05) var animation_amount: float = 1.0
## Спрайт сам поворачивается к камере с учётом наклона lean_deg / pitch_deg.
@export var face_camera: bool = true
## Наклон вбок, градусы (работает при face_camera = true).
@export_range(-45.0, 45.0, 0.5) var lean_deg: float = 0.0
## Наклон вперёд/назад, градусы (работает при face_camera = true).
@export_range(-45.0, 45.0, 0.5) var pitch_deg: float = 0.0

@export_group("Особенности поведения")
## Тип странности: "", "no_cross", "wrong_shadow", "long_pause", "knows_too_much", "silent".
@export var anomaly: String = ""
## Беззвучный вызов, без повторного нажатия.
@export var bell_fails: bool = false
## Свеча не зажигается с первого раза (№5).
@export var candle_fails: bool = false
## Благословение не проходит (№6).
@export var bless_fails: bool = false
## Не уходит, пока не ответишь на вопрос (№3).
@export var hold_on_leave: bool = false
## Исчезает, если отвернуться во время исповеди, оставляя мокрый след (№6).
@export var vanishes_on_look_away: bool = false

@export_group("Реплики")
## Приветствие («Благослови, отче»). Пустой массив — прихожанин молчит.
@export var greet_lines: Array[String] = []
## Монолог: [{text, pause_after, condition (ключ выполненной задачи), fallback}].
@export var listen_lines: Array[Dictionary] = []
## Реплики, если прихожанин не уходит, пока не ответишь (hold_on_leave).
@export var leave_hold_lines: Array[String] = []
## Ответ игрока, после которого прихожанин уходит.
@export var leave_answer_line: String = ""

@export_group("Уточняющий вопрос")
## После какой по счёту реплики монолога (с 0) появляется выбор вопроса.
@export var question_after_line: int = 1
## Варианты вопроса: [{player_line: String, answer_lines: [{text, pause_after}],
## temptation_delta: int, faith_delta: int, interrupt: bool}].
@export var continue_label := "Слушать дальше"
@export var continue_first := false
@export var question_options: Array[Dictionary] = []
## Упрощённый вариант без выбора (используется, если question_options пуст).
@export var question_player_line: String = ""
@export var question_answer_lines: Array[Dictionary] = []

@export_group("Вердикты и последствия")
## [{id, label, verdict_key, response_lines: [{text, pause_after}],
##   temptation_delta, faith_delta, requires_blessing}]
@export var verdicts: Array[Dictionary] = []

@export_group("Просьбы и интеракции")
## [{id, kind: "water"|"stool"|"candle"|"door"|"log", prompt, response_lines, declined_lines,
##   temptation_delta, faith_delta, required, after_line (с нуля), condition,
##   move_to (точка ожидания), action (событие при выполнении)}]
@export var requests: Array[Dictionary] = []

@export_group("События паузы")
## [{type: "steps"|"candle_out"|"door_slam"|"figure_bench"|"whisper"|"candle_flicker",
##   when: "pause"|"listen", delay, after_line, text}]
@export var pause_events: Array[Dictionary] = []


## Приводит массив строк/словарей к виду [{text, pause_after}].
static func normalize_lines(raw: Array, default_pause: float = 1.8) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in raw:
		if item is Dictionary:
			var text := str(item.get("text", ""))
			var pause := float(item.get("pause_after", default_pause))
			var line: Dictionary = item.duplicate()
			line.text = text
			line.pause_after = pause
			out.append(line)
		elif item is String or item is StringName:
			out.append({"text": str(item), "pause_after": default_pause})
	return out


func get_listen_lines(default_pause: float = 1.8) -> Array[Dictionary]:
	return normalize_lines(listen_lines, default_pause)


func get_greet_lines() -> Array[String]:
	var out: Array[String] = []
	for l in greet_lines:
		if str(l).length() > 0:
			out.append(str(l))
	return out


func get_leave_hold_lines() -> Array[String]:
	var out: Array[String] = []
	for l in leave_hold_lines:
		if str(l).length() > 0:
			out.append(str(l))
	return out


func get_question_options() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in question_options:
		if not (item is Dictionary):
			continue
		var opt := {
			"player_line": str(item.get("player_line", "")),
			"interrupt": bool(item.get("interrupt", false)),
			"answer_lines": normalize_lines(item.get("answer_lines", [])),
			"temptation_delta": int(item.get("temptation_delta", 0)),
			"faith_delta": int(item.get("faith_delta", 0)),
		}
		if opt["player_line"].length() > 0 or not (opt["answer_lines"] as Array).is_empty():
			out.append(opt)
	if out.is_empty() and (question_player_line.length() > 0 or not question_answer_lines.is_empty()):
		out.append({
			"player_line": question_player_line,
			"answer_lines": normalize_lines(question_answer_lines),
			"temptation_delta": 0,
			"faith_delta": 0,
		})
	return out


func has_question() -> bool:
	return not get_question_options().is_empty()


func get_verdicts() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in verdicts:
		if not (item is Dictionary):
			continue
		var key := str(item.get("verdict_key", item.get("id", "")))
		var v := {
			"id": str(item.get("id", key)),
			"label": str(item.get("label", "Ответить")),
			"verdict_key": key,
			"emotion": str(item.get("emotion", "")),
			"response_lines": normalize_lines(item.get("response_lines", []), 1.4),
			"temptation_delta": int(item.get("temptation_delta", 0)),
			"faith_delta": int(item.get("faith_delta", 0)),
			"requires_blessing": bool(item.get("requires_blessing", false)),
		}
		out.append(v)
	return out


func get_requests() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in requests:
		if not (item is Dictionary):
			continue
		var kind := str(item.get("kind", "other"))
		out.append({
			"id": str(item.get("id", kind)),
			"kind": kind,
			"accept_label": str(item.get("accept_label", "")),
			"after_line": clampi(int(item.get("after_line", 0)), 0, maxi(0, listen_lines.size() - 1)),
			"condition": str(item.get("condition", "")),
			"move_to": str(item.get("move_to", "")),
			"action": str(item.get("action", "")),
			"prompt": str(item.get("prompt", "")),
			"response_lines": normalize_lines(item.get("response_lines", []), 1.4),
			"declined_lines": normalize_lines(item.get("declined_lines", []), 1.4),
			"temptation_delta": int(item.get("temptation_delta", 0)),
			"faith_delta": int(item.get("faith_delta", 0)),
			"required": bool(item.get("required", false)),
		})
	return out


func get_pause_events() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for item in pause_events:
		if not (item is Dictionary):
			continue
		out.append({
			"type": str(item.get("type", "steps")),
			"when": str(item.get("when", "pause")),
			"delay": float(item.get("delay", 1.0)),
			"after_line": int(item.get("after_line", 0)),
			"text": str(item.get("text", "")),
		})
	return out


func has_anomaly(kind: String) -> bool:
	return anomaly == kind


## Ресурс диалога для Dialogue Manager: из поля dialogue или по соглашению
## data/dialogues/<id>.dialogue.
func get_dialogue() -> DialogueResource:
	if dialogue is DialogueResource:
		return dialogue
	if not id.is_empty():
		var path := "res://data/dialogues/%s.dialogue" % id
		if ResourceLoader.exists(path):
			var res := load(path)
			if res is DialogueResource:
				return res
	return null
