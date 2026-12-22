extends CanvasLayer

const UI := preload("res://scenes/ui/tape_ui.gd")
const STORY_AUDIO := "res://assets/audio/story_a/"

## Финальный экран концовок (Ангел / Демон / Плохая).

@onready var title_label: Label = $Center/VBox/TitleLabel
@onready var desc_label: Label = $Center/VBox/DescLabel
@onready var retry_btn: Button = $Center/VBox/RetryButton
@onready var bg: ColorRect = $Background


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var chapter := $Center/VBox/Chapter as Label
	UI.type(chapter, 16, UI.EMPHASIS)
	UI.type(title_label, 54, UI.INK, true)
	UI.type(desc_label, 23, UI.DIM)
	UI.button(retry_btn, 19)
	retry_btn.autowrap_mode = TextServer.AUTOWRAP_OFF
	retry_btn.custom_minimum_size.x = 210
	retry_btn.pressed.connect(_on_retry)
	UI.focus_if_live.call_deferred(retry_btn.get_instance_id())
	match GameState.last_ending:
		"father":
			bg.color = Color.BLACK
			chapter.text = "СОН 3"
			title_label.text = "Конец"
			desc_label.hide()
		"angel":
			bg.color = Color.BLACK
			chapter.text = "КОНЦОВКА I"
			title_label.text = "Дальше ты сам"
			desc_label.text = "Богиня вернула тебя домой.\nДо Нового года три часа. На столе мандарины, торт и звезда на ёлку.\nСлышны шаги в подъезде — семья возвращается."
			_play_music(STORY_AUDIO + "ending_memory.ogg", -10.0, 1.88)
			_play_cue(STORY_AUDIO + "ending_home_step_1.wav", 1.05, -14.0)
			_play_cue(STORY_AUDIO + "ending_home_step_2.wav", 1.51, -13.0)
		"demon":
			bg.color = Color.BLACK
			chapter.text = "СЕКРЕТНАЯ КОНЦОВКА"
			title_label.text = "Новый пастырь"
			desc_label.text = "Ты отверг второй шанс.\nВ храме на горе снова зажёгся тусклый свет —\nтеперь за решёткой ждёшь следующего путника."
			_play_music(STORY_AUDIO + "ending_image.ogg", -11.0, 1.16)
			_play_cue(STORY_AUDIO + "ending_demon_bell.wav", .56, -9.0)
		_:
			bg.color = Color.BLACK
			chapter.text = "ПЛОХАЯ КОНЦОВКА"
			title_label.text = "Под ёлкой"
			desc_label.text = "Тени накрыли тебя в метели.\nУтром тело нашли замёрзшим в сугробе под срубленной ёлкой."
			_play_music(STORY_AUDIO + "ending_ghosts.ogg", -16.0, 2.16)
			_play_cue(STORY_AUDIO + "ending_bad_branch.wav", .55, -12.0)


func _play_music(path: String, volume_db: float, delay: float) -> void:
	await get_tree().create_timer(delay, false).timeout
	var stream := load(path) as AudioStream
	if not stream:
		return
	var p := AudioStreamPlayer.new()
	p.name = "EndingMusic"
	p.stream = stream
	p.volume_db = -56.0
	add_child(p)
	p.play()
	create_tween().tween_property(p, "volume_db", volume_db, 0.9)

	
func _play_cue(path: String, delay: float, db: float) -> void:
	var stream := load(path) as AudioStream
	if not stream:
		return
	await get_tree().create_timer(delay, false).timeout
	var audio := AudioStreamPlayer.new()
	audio.name = "EndingSceneCue"
	audio.stream = stream
	audio.volume_db = db
	add_child(audio)
	audio.finished.connect(audio.queue_free)
	audio.play()


func _on_retry() -> void:
	await SceneHandoff.go("res://main.tscn", SceneHandoff.NORMAL, GameState.reset_game)
