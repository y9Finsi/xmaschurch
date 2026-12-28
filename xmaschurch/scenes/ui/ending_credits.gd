extends Control
## One scrolling roll for every ending variant. Uses project typography and
## actual in-repository source notices, not a borrowed screen or logo.
signal finished

const UI := preload("res://scenes/ui/tape_ui.gd")
const CUE := Color("#9aa2aa")
const PAPER := Color("#e6e7e6")
const SECTIONS := [
	["АВТОРЫ ИГРЫ",
	 "Алексейцева Мария",
	 "Цверкунов Богдан",
	 "Ручная отрисовка авторских персонажей и графики",
	 "Игра создана в рамках геймджема IThub 2026"],
	["МУЗЫКА",
	 "We Wish You a Merry Christmas — Kevin MacLeod",
	 "incompetech.com  /  CC BY 4.0  /  Ogg, громкость и повтор адаптированы",
	 "На сопках Маньчжурии — Илья Шатров",
	 "Оркестр под управлением В. Ф. Беккера, Zonophone (1909)  /  общественное достояние",
	 "Lullaby — Devtrap  /  devtrap.itch.io/fears"],
	["ЗВУК",
	 "woman crying — FreyaMaluk  /  Freesound 319537  /  CC BY 3.0",
	 "Адаптация: фрагмент, моно, фейды и перекодирование",
	 "Press and Click FREE — Makoto Hiramatsu  /  CC BY 4.0",
	 "Адаптация: обрезка, моно, фильтрация и фейды",
	 "FunWithSound, jodybruchon и OwlStorm  /  CC0"],
	["ОКРУЖЕНИЕ И РЕКВИЗИТ",
	 "KayKit Holiday Bits — Kay Lousberg  /  Food Kit — Kenney",
	 "WRAD ARMS — wriks  /  Wooden Axe 02 — Ulan Cabanilla (Poly Haven)",
	 "Ретро-посуда — chikievna  /  автобусная остановка — AHTu20",
	 "Japanese Railway Starter Kit — kimuj5090  /  адаптированные пролёты моста",
	 "Панельные дома — cortino и awesomeness3242",
	 "Подъезд: PODYEZD PSX — endivMi / endivmi.itch.io/podyezd-psx",
	 "Новые PBR-фотоматериалы: ambientCG и Poly Haven (CC0)",
	 "Выбранные дома: Full Modular Soviet Khrushchyovka — edmar_shppts (Free Standard)",
	 "Soviet Panel House — mrsanya333 (CC BY 4.0)",
	 "Дома адаптированы: масштаб, проходная арка, окна, вход и PBR-материалы",
	 "Гаражи — randombug и olegolegperepelica  /  CC BY 4.0",
	 "Бутылка — Stay Retro  /  магазин — Den0l_l  /  CC BY 4.0",
	 "Бумага для записок — Owltears  /  https://owltears.itch.io/oldpapers"],
	["ФОТОМАТЕРИАЛЫ",
	 "Salmon caviar — Maks D.  /  CC BY-SA 2.0",
	 "Sturgeon Aspic — Off-shell  /  CC BY-SA 4.0",
	 "Wikimedia Commons; в игре изменены масштаб, проекция и оттенки"],
	["ИНСТРУМЕНТЫ",
	 "Godot Engine  /  MIT",
	 "Шрифт Inter — The Inter Project Authors  /  SIL OFL 1.1",
	 "Teal Gold Lite — Montes Color",
	 "Полные ссылки, лицензии и описание адаптаций — в уведомлениях к игре"],
	["XMASCHURCH", "Спасибо, что дошли до конца."]
]

var _clip: Control
var _roll: VBoxContainer
var _skip: Button
var _scroll := 0.0
var _closed := false
var _intro: Tween


func start_roll() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var background := ColorRect.new()
	background.color = Color("#09090a")
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var heading := UI.label("X M A S C H U R C H    /    Т И Т Р Ы", 14, CUE)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(heading)
	heading.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	heading.offset_top = 27.
	heading.offset_bottom = 47.
	_rule(false)
	_rule(true)

	_clip = Control.new()
	_clip.name = "CreditWindow"
	_clip.clip_contents = true
	_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clip)
	_clip.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_clip.offset_top = 61.
	_clip.offset_bottom = -73.

	_roll = VBoxContainer.new()
	_roll.name = "RollingCredits"
	_roll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_roll.add_theme_constant_override("separation", 33)
	_clip.add_child(_roll)
	_roll.anchor_left = .08
	_roll.anchor_right = .92
	for section in SECTIONS:
		_add_section(section)

	_skip = Button.new()
	_skip.name = "SkipCredits"
	_skip.text = "ПРОПУСТИТЬ  /  ESC"
	UI.button(_skip, 14)
	_skip.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skip.autowrap_mode = TextServer.AUTOWRAP_OFF
	add_child(_skip)
	_skip.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_skip.offset_left = -130.
	_skip.offset_right = 130.
	_skip.offset_top = -61.
	_skip.offset_bottom = -13.
	_skip.pressed.connect(skip)
	_roll.position.y = _clip.size.y * .76
	modulate.a = 0.0
	_intro = create_tween()
	_intro.tween_property(self, "modulate:a", 1.0, .6)
	set_process(true)


func _rule(at_bottom: bool) -> void:
	var line := ColorRect.new()
	line.color = Color("#303034")
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(line)
	line.anchor_left = .08
	line.anchor_right = .92
	line.anchor_top = 1.0 if at_bottom else 0.0
	line.anchor_bottom = line.anchor_top
	line.offset_top = -72. if at_bottom else 57.
	line.offset_bottom = line.offset_top + 1.0


func _add_section(section: Array) -> void:
	var group := VBoxContainer.new()
	group.add_theme_constant_override("separation", 7)
	_roll.add_child(group)
	for i in section.size():
		var heading := i == 0
		var label := UI.label(section[i], 14 if heading else 21, CUE if heading else PAPER, not heading and i == 1)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		group.add_child(label)


func _process(delta: float) -> void:
	if not is_instance_valid(_roll) or _clip.size.y <= 0.0:
		return
	_scroll += delta * clampf(_clip.size.y * .072, 32.0, 61.0)
	_roll.position.y = _clip.size.y * .76 - _scroll
	if _roll.position.y < -_roll.size.y - 12.0:
		skip()


func skip() -> void:
	if _closed:
		return
	_closed = true
	if _intro and _intro.is_running():
		_intro.kill()
	set_process(false)
	_skip.disabled = true
	finished.emit()
