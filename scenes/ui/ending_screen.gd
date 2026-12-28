extends CanvasLayer

const UI := preload("res://scenes/ui/tape_ui.gd")
const Credits := preload("res://scenes/ui/ending_credits.gd")
const STORY_AUDIO := "res://assets/audio/story_a/"
const MENU := "res://scenes/ui/main_menu/main_menu.tscn"
const OUTCOMES := {
	"family": {
		"chapter": "РОЖДЕСТВО  ·  КОНЕЦ", "title": "Дальше ты сам", "hold": 5.5,
		"desc": "До Нового года полтора часа.\nВ окне на моём этаже горит свет.",
		"cues": [["ending_home_step_1.wav", 1.05, -14.0], ["ending_home_step_2.wav", 1.51, -13.0]]
	},
	"father": {"chapter": "СОН 3", "title": "Конец", "hold": 0.0, "desc": ""},
	"angel": {
		"chapter": "КОНЦОВКА I", "title": "Дальше ты сам", "hold": 6.8,
		"desc": "Богиня вернула тебя домой.\nДо Нового года три часа. На столе мандарины, торт и звезда на ёлку.\nСлышны шаги в подъезде — семья возвращается.",
		"score": ["ending_memory.ogg", -10.0, 1.88],
		"cues": [["ending_home_step_1.wav", 1.05, -14.0], ["ending_home_step_2.wav", 1.51, -13.0]]
	},
	"demon": {
		"chapter": "СЕКРЕТНАЯ КОНЦОВКА", "title": "Новый пастырь", "hold": 6.6,
		"desc": "Ты отверг второй шанс.\nВ храме на горе снова зажёгся тусклый свет —\nтеперь за решёткой ждёшь следующего путника.",
		"score": ["ending_image.ogg", -11.0, 1.16],
		"cues": [["ending_demon_bell.wav", .56, -9.0]]
	},
	"bad": {
		"chapter": "ПЛОХАЯ КОНЦОВКА", "title": "Под ёлкой", "hold": 5.5,
		"desc": "Тени накрыли тебя в метели.\nУтром тело нашли замёрзшим в сугробе под срубленной ёлкой.",
		"score": ["ending_ghosts.ogg", -16.0, 2.16],
		"cues": [["ending_bad_branch.wav", .55, -12.0]]
	},
}

## All authored outcome cards share a single automatic credit roll.
@onready var title_label: Label = $Center/VBox/TitleLabel
@onready var desc_label: Label = $Center/VBox/DescLabel
@onready var retry_btn: Button = $Center/VBox/RetryButton
@onready var bg: ColorRect = $Background
@onready var card: MarginContainer = $Center

var _menu: Button
var _credits: Credits
var _credits_done := false
var _leaving := false
var _family_score := false
var _card_fade: Tween


func _ready() -> void:
	# Before the credits finish, this screen owns Esc, not the world pause menu.
	add_to_group(&"local_escape_overlay")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var chapter := $Center/VBox/Chapter as Label
	UI.type(chapter, 15, UI.EMPHASIS)
	UI.type(title_label, 52, UI.INK, true)
	UI.type(desc_label, 22, UI.DIM)
	_style_action(retry_btn, "Начать заново")
	retry_btn.pressed.connect(_on_retry)
	retry_btn.hide()
	_menu = Button.new()
	_menu.name = "MainMenuButton"
	_style_action(_menu, "В главное меню")
	retry_btn.get_parent().add_child(_menu)
	_menu.pressed.connect(_on_menu)
	_menu.hide()
	UI.vertical_navigation([retry_btn, _menu])
	bg.color = Color.BLACK

	var data: Dictionary = OUTCOMES.get(GameState.last_ending, OUTCOMES["bad"])
	chapter.text = data["chapter"]
	title_label.text = data["title"]
	desc_label.text = data["desc"]
	desc_label.visible = not desc_label.text.is_empty()
	_family_score = GameState.last_ending == "family"
	if _family_score:
		# A no-op if the forest reveal already started the player; also supports F1.
		GameState.begin_family_ending_music()
	elif data.has("score"):
		var score: Array = data["score"]
		_play_music(STORY_AUDIO + String(score[0]), float(score[1]), float(score[2]))
	for cue: Array in data.get("cues", []):
		_play_cue(STORY_AUDIO + String(cue[0]), float(cue[1]), float(cue[2]))
	await get_tree().create_timer(float(data["hold"]), false).timeout
	_show_credits()


func _style_action(button: Button, words: String) -> void:
	UI.button(button, 19)
	button.text = words
	button.autowrap_mode = TextServer.AUTOWRAP_OFF
	button.custom_minimum_size.x = 214.0
	button.alignment = HORIZONTAL_ALIGNMENT_CENTER


func _unhandled_input(event: InputEvent) -> void:
	if _leaving or _credits_done or SceneHandoff.busy:
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		get_viewport().set_input_as_handled()
		if is_instance_valid(_credits):
			_credits.skip()
		else:
			_show_credits()


func _show_credits() -> void:
	if _credits_done or is_instance_valid(_credits) or not is_inside_tree():
		return
	_credits = Credits.new()
	_credits.name = "EndingCredits"
	add_child(_credits)
	_credits.finished.connect(_on_credits_finished, CONNECT_ONE_SHOT)
	_credits.start_roll()
	_card_fade = create_tween()
	_card_fade.tween_property(card, "modulate:a", 0.0, .48)
	_card_fade.tween_callback(card.hide)


func _on_credits_finished() -> void:
	if _credits_done:
		return
	_credits_done = true
	remove_from_group(&"local_escape_overlay")
	if _card_fade and _card_fade.is_running():
		_card_fade.kill()
	card.hide()
	var fade := create_tween()
	fade.tween_property(_credits, "modulate:a", 0.0, .3)
	await fade.finished
	_credits.queue_free()
	card.show()
	card.modulate.a = 0.0
	retry_btn.show()
	_menu.show()
	create_tween().tween_property(card, "modulate:a", 1.0, .38)
	UI.focus_if_live.call_deferred(retry_btn.get_instance_id())


func _play_music(path: String, volume_db: float, delay: float) -> void:
	await get_tree().create_timer(delay, false).timeout
	if _leaving:
		return
	var stream := load(path) as AudioStream
	if not stream:
		return
	var p := AudioStreamPlayer.new()
	p.name = "EndingMusic"
	p.stream = stream
	p.volume_db = -56.0
	add_child(p)
	p.play()
	create_tween().tween_property(p, "volume_db", volume_db, .9)


func _play_cue(path: String, delay: float, db: float) -> void:
	var stream := load(path) as AudioStream
	if not stream:
		return
	await get_tree().create_timer(delay, false).timeout
	if _leaving:
		return
	var audio := AudioStreamPlayer.new()
	audio.name = "EndingSceneCue"
	audio.stream = stream
	audio.volume_db = db
	add_child(audio)
	audio.finished.connect(audio.queue_free)
	audio.play()


func _on_retry() -> void:
	await _leave("res://main.tscn")


func _on_menu() -> void:
	await _leave(MENU)


func _leave(path: String) -> void:
	if _leaving:
		return
	_leaving = true
	var result := await SceneHandoff.go(path, SceneHandoff.NORMAL, GameState.reset_game)
	if result != OK and is_inside_tree():
		_leaving = false


func _exit_tree() -> void:
	if _family_score and is_instance_valid(GameState):
		GameState.stop_family_ending_music()
