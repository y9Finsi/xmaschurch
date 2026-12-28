extends CanvasLayer
## Dream-only, fully manual page turns. The illustration is never needed to read.
signal finished

const UI := preload("res://scenes/ui/tape_ui.gd")
const REVEAL := preload("res://scenes/ui/tape_text_reveal.gd")
const CARD_ROOT := "res://assets/textures/dream_1_finale/"
const PAGES := [
	["Ну вот и мой конец.", "postcard_end"],
	["Такой же жалкий, такой же стремительно сокрушительный, как и мой мир…", "postcard_end"],
	["В такие моменты вся жизнь проносится перед глазами…", "postcard_bed"],
	["Помню себя. Мне 9.", "postcard_bed"],
	["В похожую новогоднюю ночь я лежу в кровати, молю и держу в себе надежду, что этот год будет лучше, чем предыдущий, что моя мама помирится с отцом,", "postcard_bed"],
	["что мне подарят велосипед, что этот праздник пройдёт в кругу семьи, без ссор и обид. Что родители вспомнят обо мне и на праздник к нам заглянет Дедушка Мороз.", "postcard_wish"],
	["Я лежу под одеялом, лежу так же, как лежу сейчас под ёлкой.", "postcard_under_tree"],
	["И вот, тогда, как и сейчас, во мне теплилась надежда, что всё будет хорошо… Хорошо… Забавно, иногда хочется во что-то верить.", "postcard_under_tree"],
]

var page := 0
var _card: TextureRect
var _line: Label
var _hint: Label
var _cards: Dictionary = {}
var _reveal := REVEAL.new()
var _live := false
var _ready_to_turn := false
var _mouse_down := false



func _ready() -> void:
	layer = 22
	var frame := Control.new()
	frame.name = "Page"
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(frame)

	_card = TextureRect.new()
	_card.name = "Postcard"
	_card.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_card)
	_box(_card, Rect2(.18, .115, .64, .40))

	_line = UI.label("", UI.SUBTITLE_PT)
	_line.name = "Thought"
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_line)

	_hint = UI.label("ЛКМ / E — дальше", 15, UI.DIM)
	_hint.name = "PageTurnHint"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(_hint)
	_box(_hint, Rect2(.12, .86, .76, .07))

	for entry: Array in PAGES:
		var key: String = entry[1]
		if not _cards.has(key):
			var source := CARD_ROOT + key + ".png"
			_cards[key] = load(source) as Texture2D if ResourceLoader.exists(source, "Texture2D") else null
	TapePreferences.changed.connect(_fit)
	frame.resized.connect(_fit)
	_show()
	_mouse_down = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	_live = true
	await get_tree().process_frame
	_ready_to_turn = true


func _box(control: Control, area: Rect2) -> void:
	control.anchor_left = area.position.x
	control.anchor_top = area.position.y
	control.anchor_right = area.end.x
	control.anchor_bottom = area.end.y
	control.offset_left = 0.0
	control.offset_top = 0.0
	control.offset_right = 0.0
	control.offset_bottom = 0.0


func _show() -> void:
	_card.texture = _cards.get(PAGES[page][1])
	_card.visible = _card.texture != null
	_line.text = PAGES[page][0]
	_fit()
	_reveal.start(_line, REVEAL.MAX_SECONDS, false, true, true)


func _fit() -> void:
	if not is_instance_valid(_line):
		return
	var physical := get_window().size
	var compact := physical.x < 760 or float(physical.x) / maxf(1.0, float(physical.y)) < 1.30
	var margin := .07 if compact else .145
	var top := .535 if _card.visible else .34
	var bottom := .82 if _card.visible else .68
	_box(_line, Rect2(margin, top, 1.0 - 2.0 * margin, bottom - top))
	UI.style_spoken_caption(_line)
	UI.type(_hint, roundi(16.0 * TapePreferences.text_scale * UI.reading_density(_hint)), UI.DIM, false, false)


func _input(event: InputEvent) -> void:
	if not _live:
		return
	var turn := false
	if REVEAL.is_pointer(event):
		turn = event.is_pressed() and not _mouse_down
		_mouse_down = event.is_pressed()
	elif REVEAL.is_advance_event(event):
		turn = event.is_pressed() and not event.is_echo()
	else:
		return
	get_viewport().set_input_as_handled()
	if not turn or not _ready_to_turn:
		return
	if _reveal.complete_if_active():
		return
	page += 1
	if page < PAGES.size():
		_show()
		return
	_live = false
	hide()
	finished.emit.call_deferred()
