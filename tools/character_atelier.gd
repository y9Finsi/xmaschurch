extends Node3D
## Non-story inspection and recording of original 2.5D production cast.
## F6 on character_atelier.tscn opens an interactive studio. User arguments
## atelier-check and atelier-capture are reserved for isolated QA/capture.

const DIAGNOSTICS := preload("./character_atelier_diagnostics.gd")
const SNOW := preload("res://scenes/dreams/snow_road/tableau_actor.gd")
const SNOW_STYLE := preload("res://scenes/dreams/snow_road/cast_finish.gd")
const DEMON := "res://scenes/characters/demon_girl_3d.tscn"
const ANGEL := "res://scenes/characters/angel/angel_3d.tscn"
const SEATED := "res://scenes/characters/angelessa/angelessa_3d.tscn"
const COOK := "res://scenes/characters/cook/cook_3d.tscn"
const COOK_REAR := "res://scenes/characters/cook/cook_rear_3d.tscn"
const WATCH := "res://scenes/characters/watchman/watchman.tscn"
const WINDOW := "res://scenes/yard/window_bust/bedroom_demoness.tscn"
const IDENTITY := preload("res://scenes/characters/demon_identity.gd")
const PERCHED_MAT := preload("res://scenes/events/day_02/day2_tree_spirit.gdshader")
const PARISH_IDS := ["day0_silhouette","day1_01_oldwoman","day1_02_man","day1_03_boy","day1_04_woman","day1_05_knows","day1_06_silent"]
const PARISH_NAMES := ["Прихожанка в платке","Пожилая прихожанка","Прихожанин с посохом","Мальчик","Девушка с косой","Всезнающий прихожанин","Молчаливый прихожанин"]
const SNOW_NAMES := {
	"boy_ground":["Герой в детстве","На полу · первая квартира"], "father_seat":["Отец","Сидя · первая квартира"],
	"liza_seat":["Лиза","Сидя · остановка"], "swing_boy":["Герой в детстве","На качелях"],
	"father_push":["Отец","Толкает качели"], "young_stand":["Молодой герой","Стоя"],
	"young_tea":["Молодой герой","С чаем"], "holiday_hold":["Молодой отец","Держит ребёнка"],
	"liza_camera":["Лиза","С фотоаппаратом"], "son_down":["Сын у могилы","Голова опущена"],
	"son_up":["Сын у могилы","Поднимает голову"], "guest_woman":["Прихожанка","Плащ · дальний архетип"],
	"guest_cap":["Прихожанин","Кепка · дальний архетип"], "guest_scarf":["Прихожанка","Шарф · дальний архетип"],
	"guest_man":["Прихожанин","Шапка · дальний архетип"], "guest_jacket":["Мальчик","Куртка · дальний архетип"],
	"guest_braid":["Девушка","Коса · дальний архетип"], "friend_cap":["Друг","В кепке"],
	"hero_seat":["Герой","За столом"], "liza_arms":["Лиза","Руки на поясе · ужин"],
	"girl_home":["Дочь","Дома"], "hero_lying":["Герой","На диване"], "hero_listen":["Герой","Слушает"],
	"liza_neutral":["Лиза","Спокойная стойка"], "girl_glass":["Дочь","За стеклом"],
	"girl_glass_reach":["Дочь","Тянется к стеклу"], "girl_vision_down":["Старшая дочь","Семейное видение · День 2"],
	"father_stand":["Отец","Стоя · искушение"], "father_carry":["Отец","Несёт ребёнка"],
	"father_floor":["Отец","На полу"], "friend_curls":["Друг","Кудрявый"],
	"mother":["Мама героя","Стоя · в фартуке"], "girl_star":["Дочь","Со звездой"],
}
const GROUPS := ["Ансамбль", "Дьяволица и Ангелесса", "Храм", "Семейные видения / Сон 3"]
const LIGHT_NAMES := ["Фронт", "Слева", "Контровой", "Слабый", "Движущийся",
	"Справа", "Сверху", "Тёплый", "Холодный"]
const DEFAULT_STILL_YAW := 0.13
const FRAME_RATE := 30

var entries: Array[Dictionary] = []
var actor: Node3D
var visual: Node3D
var _tableau: Node3D
var camera: Camera3D
var key: DirectionalLight3D
var fill: DirectionalLight3D
var rim_light: DirectionalLight3D
var world_env: Environment
var floor_node: MeshInstance3D
var selected := -1
var actor_height := 1.7
var target := Vector3.ZERO
var yaw := DEFAULT_STILL_YAW
var elev := .085
var zoom := 1.0
var crouch := false
var dragging := false
var auto_orbit := false
var clock := 0.0
var cue_clock := -1.0
var light_mode := 0
var _natural_orientation := false
var _capture := OS.get_cmdline_user_args().has("atelier-capture")
var _check := OS.get_cmdline_user_args().has("atelier-check")
var _clip := OS.get_cmdline_user_args().has("atelier-clip")
var _out := OS.get_environment("GODOT_QA_OUTPUT")
var _catalog: OptionButton
var _category: OptionButton
var _left: PanelContainer
var _headline: Label
var _subline: Label
var _mode_label: Label
var _record_ui: Control
var _progress: ColorRect
var _progress_fill: ColorRect
var _scene_caption: Label
var _stats_text: Label
var _anim: CheckButton
var _pause := false
var _transition_supported := false
var _orbit_toggle: CheckButton
var _lighting_picker: OptionButton
var _distance_picker: OptionButton
var _diagnostics_picker: OptionButton
var _diagnostics_status: Label
var _diagnostics := DIAGNOSTICS.new()
var _diagnostic_mode := 0
var _resolved_diagnostics := Vector2i.ZERO

func _ready() -> void:
	if not (_capture or _check):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# This stand-alone tool compares ungraded production actor materials.
	# Do not change any global preference or persist a settings value.
	var look := get_node_or_null("/root/WorldCameraLook")
	if look and look.get("_screen") is CanvasLayer:
		look.set_process(false)
		(look.get("_screen") as CanvasLayer).hide()
	_build_stage()
	_build_list()
	_build_ui()
	if _check:
		_check_playlist.call_deferred()
	elif _capture:
		_record_playlist.call_deferred()
	else:
		_select(0)

func _entry(title: String, variant: String, group: int, kind: String, data: Variant, seconds := 2.0) -> void:
	entries.append({"title":title,"variant":variant,"group":group,"kind":kind,"data":data,"seconds":seconds})

func _build_list() -> void:
	_entry("XMASCHURCH", "Живая живопись · ансамбль", 0, "ensemble", null, 2.9)
	for i in 4:
		_entry("Дьяволица", ["Удивление", "Размышление", "Скрещённые руки", "Улыбка"][i], 1, "demon", i, 2.4)
	if ResourceLoader.exists(WINDOW):
		_entry("Дьяволица", "У окна · сюжетное появление", 1, "window", null, 2.2)
	_entry("Дьяволица", "Мельком за занавеской · исходный рисунок", 1, "curtain", null, 2.0)
	_entry("Дьяволица", "На ветви · силуэт без лица", 1, "perched", null, 2.0)
	var standing := ["idle", "crossed", "thinking", "hair_touch"]
	for i in 4:
		_entry("Ангелесса", ["Стоя · спокойно","Стоя · руки скрещены","Стоя · размышляет","Стоя · рука в волосах"][i], 1, "standing", standing[i], 2.3)
	_entry("Ангелесса", "Сидя · руки на коленях", 1, "seated", true, 2.5)
	_entry("Ангелесса", "Сидя · ладонь у щеки", 1, "seated", false, 2.5)
	_entry("Повар", "Спереди · приветствие", 2, "packed", COOK, 2.3)
	_entry("Повар", "Со спины · у плиты", 2, "rear_cook", null, 2.3)
	_entry("Сторож", "Фонарь и кивок", 2, "packed", WATCH, 2.3)
	for i in PARISH_IDS.size():
		_entry(PARISH_NAMES[i], "Исповедь · спереди", 2, "parish", [PARISH_IDS[i], "front"], 2.1)
		if ResourceLoader.exists("res://assets/characters/parishioners/%s/back.png" % PARISH_IDS[i]):
			_entry(PARISH_NAMES[i], "Авторский задний ракурс", 2, "parish", [PARISH_IDS[i], "back"], 1.7)
	_entry("Молчаливый прихожанин", "В испуге · особая поза", 2, "parish", ["day1_06_silent", "distorted_close"], 2.0)
	_entry("Пожилая прихожанка", "Сидя за скамьёй · кадрирование", 2, "parish", ["day1_01_oldwoman", "seated"], 2.0)
	_entry("Прихожанка в платке", "Походка · сюжетный шаг", 2, "parish", ["day0_silhouette", "walk"], 2.0)
	if ResourceLoader.exists("res://scenes/characters/parish_spirit_rig.gd"):
		_entry("Дух прихожанки", "День 4 · сумерки", 2, "spirit", false, 1.8)
		_entry("Дух прихожанки", "День 4 · зеркальный рисунок", 2, "spirit", true, 1.8)
	for id in SNOW_STYLE.STUDIO_POSES:
		var names: Array = SNOW_NAMES.get(id, [id.replace("_"," ").capitalize(), "Авторская поза"])
		# Every authored cel is browsable. Matching church roles and distant
		# clones do not add redundant shots per placed actor instance.
		_entry(names[0], names[1], 3, "snow", id, 2.1 if id in ["mother","liza_seat","liza_camera","girl_star","father_carry"] else 1.9)
	_entry("Мама героя", "Сидя · первая квартира", 3, "tower_mother", null, 2.1)

func _build_stage() -> void:
	world_env = Environment.new()
	world_env.background_mode = Environment.BG_COLOR
	world_env.background_color = Color("#171c27")
	world_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	world_env.ambient_light_color = Color("#c7d9f4")
	world_env.ambient_light_energy = .56
	world_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var env_node := WorldEnvironment.new()
	env_node.environment = world_env
	add_child(env_node)
	floor_node = MeshInstance3D.new()
	floor_node.name = "StudioGround"
	var plane := PlaneMesh.new()
	plane.size = Vector2(26.,26.)
	floor_node.mesh = plane
	var finish := StandardMaterial3D.new()
	finish.albedo_color = Color("#343b47")
	finish.roughness = 1.
	floor_node.material_override = finish
	floor_node.position.y = -.032
	add_child(floor_node)
	key = _lamp("Key", Color("#fff0dd"), 1.40, Vector3(-28,-20,0))
	fill = _lamp("Fill", Color("#c9ddff"), .35, Vector3(-12,39,0))
	rim_light = _lamp("Rim", Color("#f5cb92"), .56, Vector3(-24,150,0))
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 43.
	camera.near = .04
	camera.current = true
	add_child(camera)
	_pose_camera()

func _lamp(id: String, color: Color, energy: float, angle: Vector3) -> DirectionalLight3D:
	var node := DirectionalLight3D.new()
	node.name = id
	node.light_color = color
	node.light_energy = energy
	node.rotation_degrees = angle
	add_child(node)
	return node

func _label(words: String, size: int, color: Color = Color("#edf1f8")) -> Label:
	var node := Label.new()
	node.text = words
	node.add_theme_font_size_override("font_size", size)
	node.add_theme_color_override("font_color",color)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node

func _style(bg: Color, edge: Color, rounding := 10, pad := 14) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = edge
	style.set_border_width_all(1)
	style.set_corner_radius_all(rounding)
	style.content_margin_left = pad
	style.content_margin_right = pad
	style.content_margin_top = pad
	style.content_margin_bottom = pad
	return style

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 15
	add_child(layer)
	var root_ui := Control.new()
	root_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(root_ui)
	_left = PanelContainer.new()
	_left.add_theme_stylebox_override("panel",_style(Color("#141922e8"),Color("#4a52667f")))
	_left.position = Vector2(22,22)
	_left.custom_minimum_size = Vector2(292,0)
	root_ui.add_child(_left)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation",10)
	_left.add_child(box)
	box.add_child(_label("XMASCHURCH",25,Color("#f6d79d")))
	box.add_child(_label("АТЕЛЬЕ ПЕРСОНАЖЕЙ",14,Color("#9faabf")))
	_category = OptionButton.new()
	_category.focus_mode = Control.FOCUS_NONE
	_category.add_item("Все группы")
	for group in GROUPS:
		_category.add_item(group)
	_category.item_selected.connect(_filter)
	box.add_child(_category)
	_catalog = OptionButton.new()
	_catalog.focus_mode = Control.FOCUS_NONE
	_catalog.fit_to_longest_item = false
	_catalog.custom_minimum_size.x = 266
	_catalog.item_selected.connect(func(i: int) -> void: _select(_catalog.get_item_id(i)))
	box.add_child(_catalog)
	var row := HBoxContainer.new()
	box.add_child(row)
	_button(row,"‹ Назад",func() -> void: _browse(-1))
	_button(row,"Вперёд ›",func() -> void: _browse(1))
	row = HBoxContainer.new()
	box.add_child(row)
	_button(row,"Жест · Space",_action)
	_button(row,"Сброс · R",_reset_camera)
	_lighting_picker = OptionButton.new()
	_lighting_picker.focus_mode = Control.FOCUS_NONE
	for choice in LIGHT_NAMES:
		_lighting_picker.add_item("Свет · " + choice)
	_lighting_picker.item_selected.connect(func(i: int) -> void: light_mode = i)
	box.add_child(_lighting_picker)
	_distance_picker = OptionButton.new()
	_distance_picker.focus_mode = Control.FOCUS_NONE
	for name in ["Крупный план","Средний план","Дальний план"]:
		_distance_picker.add_item("Камера · "+name)
	_distance_picker.select(1)
	_distance_picker.item_selected.connect(func(i: int) -> void:
		zoom = [.53,1.,1.90][i]
		_pose_camera())
	box.add_child(_distance_picker)
	_diagnostics_picker = OptionButton.new()
	_diagnostics_picker.focus_mode = Control.FOCUS_NONE
	for name in DIAGNOSTICS.MODES:
		_diagnostics_picker.add_item("Слой · "+name)
	_diagnostics_picker.item_selected.connect(_diagnostic)
	box.add_child(_diagnostics_picker)
	_diagnostics_status = _label("",13,Color("#aebbd1"))
	_diagnostics_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_diagnostics_status)
	_anim = CheckButton.new()
	_anim.text = "Движение · P"
	_anim.focus_mode = Control.FOCUS_NONE
	_anim.button_pressed = true
	_anim.toggled.connect(func(on: bool) -> void: _set_paused(not on))
	box.add_child(_anim)
	_orbit_toggle = CheckButton.new()
	_orbit_toggle.text = "Автообход · A"
	_orbit_toggle.focus_mode = Control.FOCUS_NONE
	_orbit_toggle.toggled.connect(func(on: bool) -> void: auto_orbit = on)
	box.add_child(_orbit_toggle)
	box.add_child(_label("ЛКМ · ракурс / колесо · зум\nC · ниже / ← → · выбор / L · свет",15,Color("#c0cadd")))
	_stats_text = _label("",14,Color("#aebbd1"))
	_stats_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_stats_text)
	_filter(0)
	# The capture version keeps the UI out of the picture, with a designed
	# chapter marker and a lower-third readable independently of the cast.
	_record_ui = Control.new()
	_record_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_record_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(_record_ui)
	var cap := _label("XMASCHURCH   /   АТЕЛЬЕ",16,Color("#f3d9a8"))
	cap.position = Vector2(28,20)
	_record_ui.add_child(cap)
	_mode_label = _label("",15,Color("#adb9cf"))
	_mode_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_mode_label.offset_left = -401.
	_mode_label.offset_right = -28.
	_mode_label.offset_top = 20.
	_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_record_ui.add_child(_mode_label)
	var caption := PanelContainer.new()
	caption.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	caption.offset_top = -126.
	caption.offset_bottom = -27.
	caption.offset_left = 28.
	caption.offset_right = 388.
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	caption.add_theme_stylebox_override("panel",_style(Color("#111722e7"), Color("#4d59717f"),9,12))
	_record_ui.add_child(caption)
	var labels := VBoxContainer.new()
	labels.add_theme_constant_override("separation",2)
	caption.add_child(labels)
	_scene_caption = _label("",13,Color("#d4b981"))
	labels.add_child(_scene_caption)
	_headline = _label("",26)
	labels.add_child(_headline)
	_subline = _label("",16,Color("#b9c9de"))
	labels.add_child(_subline)
	_progress = ColorRect.new()
	_progress.color = Color("#798aa85f")
	_progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_record_ui.add_child(_progress)
	_progress.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_progress.offset_left = 28.
	_progress.offset_right = -28.
	_progress.offset_top = -15.
	_progress.offset_bottom = -12.
	_progress_fill = ColorRect.new()
	_progress_fill.color = Color("#e9c78e")
	_progress_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_progress.add_child(_progress_fill)
	_progress_fill.size.y = 3.
	_left.visible = not _capture

func _button(parent: Control, words: String, callback: Callable) -> void:
	var button := Button.new()
	button.text = words
	button.focus_mode = Control.FOCUS_NONE
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.pressed.connect(callback)
	parent.add_child(button)

func _filter(category: int) -> void:
	_catalog.clear()
	var matched := -1
	for i in entries.size():
		var e := entries[i]
		if category > 0 and int(e.group) != category-1:
			continue
		_catalog.add_item("%s · %s" % [e.title,e.variant], i)
		if selected == i:
			matched = _catalog.item_count-1
	if _catalog.item_count == 0:
		return
	_catalog.select(maxi(0,matched))
	if selected >= 0 and matched < 0:
		_select(_catalog.get_item_id(0))

func _browse(step: int) -> void:
	if _catalog.item_count <= 0:
		return
	var item := posmod(_catalog.selected+step,_catalog.item_count)
	_catalog.select(item)
	_select(_catalog.get_item_id(item))

func _current_entry() -> Dictionary:
	return entries[selected] if selected >= 0 else {}

func _select(index: int) -> bool:
	if index < 0 or index >= entries.size():
		return false
	_diagnostics.restore()
	_diagnostic_mode=0
	_resolved_diagnostics=Vector2i.ZERO
	_diagnostics_picker.select(0)
	_diagnostics_status.text=""
	if is_instance_valid(actor):
		remove_child(actor)
		actor.queue_free()
	actor = null
	visual = null
	_tableau = null
	_transition_supported = false
	_natural_orientation = false
	_pause = false
	_anim.set_pressed_no_signal(true)
	selected = index
	clock = 0.
	cue_clock = -1.
	var e := entries[index]
	var kind: String = e.kind
	match kind:
		"ensemble": _make_ensemble()
		"packed","demon","standing","seated","window":
			var names := {"demon":DEMON,"standing":ANGEL,"seated":SEATED,"window":WINDOW}
			var path: String = names.get(kind,e.data)
			actor = _instance(path)
			if actor:
				if kind == "demon":
					actor.set("emotion",e.data)
				if kind == "standing":
					actor.call("set_pose",e.data)
				if kind == "seated":
					actor.set("start_with_hands_on_lap",e.data)
					_transition_supported = bool(e.data)
				add_child(actor)
				visual = actor.get_node_or_null("Figure") as Node3D if kind == "packed" and str(e.data) == WATCH else actor
				if kind == "window":
					actor.call("reveal")
					visual = actor.get("actor") as Node3D
					_natural_orientation = true
					actor.position.y = 1.695
					key.light_cull_mask = 0xFFFFFFFF
				if kind == "seated" and actor.has_method("set_arrival"):
					actor.call("set_arrival",1.)
		"curtain": _make_curtain()
		"perched": _make_perched()
		"rear_cook": _make_rear_cook()
		"parish": _make_parish(e.data[0],e.data[1])
		"spirit": _make_spirit(bool(e.data))
		"snow": _make_snow(e.data)
		"tower_mother": _make_snow("liza_seat",true)
	if not actor or not visual:
		push_error("ATELIER_MISSING %s / %s" % [e.title,e.variant])
		return false
	if visual is SpriteRig3D:
		actor_height = visual.world_height * visual.global_basis.y.length()
		if not _natural_orientation:
			visual.billboard_mode = 2
		target = visual.global_position+Vector3.UP*actor_height*.51
	elif _tableau:
		actor_height = float(_tableau.get("_height"))
		target = _tableau.call("paper_pin_world",Vector2(.5,.46))
	elif actor is CharacterSprite:
		actor_height = actor.height * actor.visible_part
		target = actor.global_position+Vector3.UP*actor_height*.52
	elif kind == "curtain":
		actor_height = 1.05
		target = Vector3.UP*.94
	elif kind == "perched":
		actor_height = 1.68
		target = Vector3.UP*.84
	elif kind == "spirit":
		actor_height = 1.76
		target = Vector3.UP*.88
	elif kind == "ensemble":
		actor_height = 2.23
		target = Vector3(0,1.12,0)
	else:
		actor_height = 1.73
		target = Vector3.UP*.89
	if kind == "window":
		target = Vector3(-.06,.92,-.10)
		yaw = .035
	_reset_camera()
	_update_header()
	_update_lighting(0.)
	_pose_camera()
	return true

func _instance(path: String) -> Node3D:
	if not ResourceLoader.exists(path):
		return null
	var packed := load(path) as PackedScene
	return packed.instantiate() as Node3D if packed else null

func _make_ensemble() -> void:
	actor = Node3D.new()
	add_child(actor)
	visual = actor
	for spec in [[WATCH,-2.14],[COOK,-1.06],[DEMON,0.0],[ANGEL,1.09],[SEATED,2.25]]:
		var cast := _instance(spec[0])
		if not cast:
			continue
		actor.add_child(cast)
		cast.position.x = spec[1]
		if cast is SpriteRig3D:
			cast.billboard_mode = 2
		if cast.has_method("set_arrival"):
			cast.call("set_arrival",1.)

func _make_curtain() -> void:
	# The same canonical keyhole actor mesh used through the doorway. The
	# studio deliberately omits the foreground curtain to expose the layers.
	actor = IDENTITY.curtain_card()
	visual = actor
	actor.position.y = 1.20
	add_child(actor)

func _make_perched() -> void:
	# Same viewport puppet and alpha-only production shader as the cemetery.
	# Keep facial RGB out of the mystery silhouette even in the studio.
	actor = Node3D.new()
	add_child(actor)
	var vp := SubViewport.new()
	vp.name = "PerchedRigViewport"
	vp.size = Vector2i(461,1024)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.gui_disable_input = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	actor.add_child(vp)
	var puppet := SpriteRig.new()
	puppet.name = "PerchedRig"
	puppet.rig_def = load("res://assets/characters/demon_girl/demon_girl.rig.tres") as SpriteRigDef
	puppet.ground_shadow = false
	puppet.canvas_tilt = false
	puppet.auto_orbit = false
	puppet.use_normal_maps = false
	puppet.breath_depth = 1.
	puppet.sway_amount = 1.
	puppet.depth_scale = 0.
	vp.add_child(puppet)
	var canvas := Vector2(puppet.rig_def.canvas_size)
	var stage_scale := float(vp.size.y)/canvas.y
	puppet.set_rig_transform(Vector2(vp.size)*.5-(canvas*.5-puppet.rig_def.feet_pivot)*stage_scale,stage_scale)
	var material := ShaderMaterial.new()
	material.shader = PERCHED_MAT
	material.set_shader_parameter("portrait",vp.get_texture())
	IDENTITY.plate_profile(false).bind_paper(material)
	var quad := QuadMesh.new()
	quad.size = Vector2(.755,1.68)
	quad.subdivide_depth = 26
	quad.subdivide_width = 4
	var painting := MeshInstance3D.new()
	painting.mesh = quad
	painting.material_override = material
	painting.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	painting.position = Vector3(.035,.87,.065)
	actor.add_child(painting)
	visual = painting

func _make_rear_cook() -> void:
	actor = _instance(COOK_REAR)
	if actor:
		add_child(actor)
		visual = actor
		if actor.has_method("set_activity"):
			actor.call("set_activity",1.)
		return
	push_error("Atelier: registered rear Cook scene unavailable")


func _make_parish(id: String, mode: String) -> void:
	var path := "res://assets/characters/parishioners/%s/%s.character.tres" % [id,id]
	var def := load(path) as CharacterDef
	if not def:
		return
	var person := def.create_sprite()
	person.visible_part = .55 if mode == "seated" else 1.
	person.emotion = "none" if mode in ["front","seated","back","walk"] else mode
	person.face_camera = false
	person.native_billboard = 2
	actor = person
	visual = actor
	add_child(actor)
	var drawing := actor.get_node_or_null("ParishDrawing")
	if not drawing:
		return
	if mode == "back":
		if "inspection_rear" in drawing:
			drawing.set("inspection_rear",true)
		else:
			drawing.call("set_travel_direction",Vector3.FORWARD)
	if mode == "walk" and "inspection_walk" in drawing:
		drawing.set("inspection_walk",true)
	if "inspection_facing" in drawing:
		drawing.set("inspection_facing",false)

func _make_spirit(flipped: bool) -> void:
	var spirit := Sprite3D.new()
	spirit.texture = load("res://assets/characters/parishioners/day0_silhouette/base.png") as Texture2D
	spirit.pixel_size = 1.76/spirit.texture.get_height()
	spirit.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	spirit.modulate = Color(.24,.22,.28)
	spirit.flip_h = flipped
	spirit.position.y = .88
	spirit.set_meta(&"character_id", &"day0_silhouette")
	var style := load("res://scenes/characters/profiles/day0_silhouette.tres") as LivePaintingProfile
	var cutout := load("res://addons/sprite_rig/live/cutout.gd") as Script
	cutout.call("attach",spirit,.36,style)
	var adapter := load("res://scenes/characters/parish_spirit_rig.gd") as Script
	adapter.call("attach",spirit,style)
	actor = spirit
	visual = spirit
	add_child(actor)

func _make_snow(id: String, tower := false) -> void:
	var cast := SNOW.new()
	cast.name = "Mother" if tower else "Atelier_"+id
	cast.studio_pose = "" if tower else id
	cast.inspection_facing = false
	cast.inspection_motion = true
	if "studio_detail" in cast:
		cast.set("studio_detail",true)
	if tower:
		actor = Node3D.new()
		actor.name = "Tower"
		add_child(actor)
		actor.add_child(cast)
	else:
		actor = cast
		add_child(actor)
	_tableau = cast
	visual = cast
	var baseline: Vector3 = cast.paper_pin_world(Vector2(.50,.985))
	cast.position.y -= baseline.y

func _reset_camera() -> void:
	yaw = DEFAULT_STILL_YAW
	elev = .085
	zoom = 1.
	if _distance_picker:
		_distance_picker.select(1)
	crouch = false
	_pose_camera()

func _pose_camera() -> void:
	var e := _current_entry()
	var distance := maxf(.95,actor_height*1.64)*zoom
	if e.get("kind") == "ensemble":
		distance = 5.42*zoom
	if e.get("kind") == "parish" and e.data[1] == "seated":
		distance *= 1.28
	if _tableau and e.get("data") == "hero_lying":
		# The sofa drawing is a landscape card. Fit its width independently
		# of the usual portrait height so the hero keeps their head and feet.
		var width: float = _tableau.paper_pin_world(Vector2(0.,.5)).distance_to(_tableau.paper_pin_world(Vector2(1.,.5)))
		var viewport_size := get_viewport().get_visible_rect().size
		var aspect := viewport_size.x/maxf(1.,viewport_size.y)
		distance = maxf(distance,width*zoom/(2.*tan(deg_to_rad(camera.fov*.5))*aspect*.65))
	var view := target
	if not _capture or e.get("kind") != "ensemble":
		# Keep the inspectable model clear of the controls / lower third.
		view.x -= minf(.39,.21*distance) if not _capture else minf(.24,.11*distance)
	if zoom < 1.:
		view.y += (.95-zoom)*actor_height*.64
	var pos := view+Vector3(sin(yaw)*distance,distance*tan(elev)-(.40 if crouch else 0.),cos(yaw)*distance)
	camera.global_position = pos
	camera.look_at(view)

func _update_lighting(t: float) -> void:
	var energy := [1.40,1.33,.12,.08,1.34,1.33,1.34,1.40,1.40]
	var ambient := [.56,.38,.48,.12,.45,.38,.38,.56,.56]
	key.light_energy = energy[light_mode]
	fill.light_energy = .11 if light_mode in [2,3] else .35
	rim_light.light_energy = .84 if light_mode == 2 else (.10 if light_mode == 3 else .54)
	world_env.ambient_light_energy = 0. if _resolved_diagnostics.x>0 else ambient[light_mode]
	var angle := [-20.0,-81.0,12.0,-26.0,-10.+sin(t*1.85)*65.0,81.0,0.0,-20.0,-20.0]
	key.rotation_degrees = Vector3(-83. if light_mode==6 else -28.,angle[light_mode],0.)
	key.light_color = Color("#ffcf9c") if light_mode==7 else (Color("#cadfff") if light_mode==8 else Color("#fff0dd"))
	if _mode_label:
		_mode_label.text = "2.5D   /   СВЕТ · "+LIGHT_NAMES[light_mode].to_upper()

func _diagnostic(mode: int) -> void:
	_diagnostic_mode=mode
	_resolved_diagnostics=_diagnostics.display(actor,mode)
	_diagnostics_picker.select(mode)
	if _resolved_diagnostics.x>0:
		var omitted := " · %d без этого канала" % _resolved_diagnostics.y if _resolved_diagnostics.y>0 else ""
		_diagnostics_status.text="Снимок текущей фазы; ракурс и свет доступны"+omitted
	elif mode>0:
		_diagnostics_status.text="N/A: нет активного канала в этой постановке"
	else:
		var issues := _diagnostics.inspect(actor) if actor else PackedStringArray()
		_diagnostics_status.text="; ".join(issues)
	_update_lighting(clock)

func _update_header() -> void:
	var e := entries[selected]
	_headline.text = e.title
	_subline.text = e.variant
	_scene_caption.text = "%02d / %02d   ·   %s" % [selected+1,entries.size(),GROUPS[e.group].to_upper()]
	_progress_fill.size.x = _progress.size.x*float(selected+1)/entries.size()

func _set_paused(value: bool) -> void:
	if _resolved_diagnostics.x>0:
		_diagnostic(0)
	_pause = value
	_anim.set_pressed_no_signal(not value)
	if not actor or _resolved_diagnostics.x>0:
		return
	if visual is SpriteRig3D:
		visual.playing = not value
	elif _tableau and "inspection_motion" in _tableau:
		_tableau.set("inspection_motion",not value)
	elif actor is CharacterSprite:
		var drawing := actor.get_node_or_null("ParishDrawing")
		if drawing and "inspection_motion" in drawing:
			drawing.set("inspection_motion",not value)

func _action() -> void:
	if not is_instance_valid(actor) or _resolved_diagnostics.x>0:
		return
	cue_clock = 0.
	var kind: String = _current_entry().kind
	if kind == "demon":
		actor.call("play_action")
	elif kind == "standing" and actor.has_method("play_action"):
		actor.call("play_action")
	elif kind == "standing" and actor.has_method("motion_cue"):
		actor.call("motion_cue",.77)
	elif kind == "seated" and _transition_supported and not _capture:
		actor.call("relax_to_cheek")
	elif actor.has_method("play_greeting"):
		actor.call("play_greeting")
	elif kind == "window":
		actor.call("reveal")
	elif kind == "parish" and _current_entry().data[1] == "front" and not actor.expressions.is_empty():
		# Use the same authored reaction selector as the carried card. Capture
		# keeps a stable pose per chapter; the interactive button cycles cues.
		if not _capture:
			var keys: Array = actor.expressions.keys()
			actor.emotion = keys[posmod(keys.find(actor.emotion)+1,keys.size())]

func _drive_cue(t: float) -> void:
	var kind: String = _current_entry().kind
	if kind == "window" and actor.has_method("play_at"):
		actor.call("play_at",clampf(t*.64,.0,1.26))
	if kind == "curtain" and actor is MeshInstance3D:
		var mat := actor.material_override as ShaderMaterial
		mat.set_shader_parameter("expression",smoothstep(.20,1.40,t))
		mat.set_shader_parameter("head_roll",.035*sin(t*2.7))
	if cue_clock < 0. or _pause:
		return
	if kind in ["seated","standing"] and actor.has_method("set_mouth_open"):
		# Preview the production mouth driver without inventing spoken audio.
		var syllables := pow(maxf(0.,sin(cue_clock*19.)),1.6)
		var contour := smoothstep(.02,.13,cue_clock)*(1.-smoothstep(.75,1.20,cue_clock))
		actor.call("set_mouth_open",syllables*contour*.8)
	if kind == "packed" and str(_current_entry().data) == WATCH and visual is SpriteRig3D:
		var material := visual._mesh.material_override as ShaderMaterial if visual._mesh else null
		if material:
			material.set_shader_parameter("nod",pow(sin(clampf(cue_clock/1.1,0.,1.)*PI),2.))

func _process(dt: float) -> void:
	if not actor or selected < 0:
		return
	if not _pause and _resolved_diagnostics.x==0:
		clock += dt
		if cue_clock >= 0.:
			cue_clock += dt
	if _capture or _check:
		return
	if auto_orbit and not dragging:
		yaw = sin(clock*.85)*.60
	if _resolved_diagnostics.x==0:
		_drive_cue(clock)
	_update_lighting(clock)
	_pose_camera()
	if Engine.get_process_frames()%12 == 0:
		_stats_text.text = _backend_label()
		if _diagnostic_mode==0 and actor:
			_diagnostics_status.text="; ".join(_diagnostics.inspect(actor))

func _backend_label() -> String:
	var rig: SpriteRig3D
	if visual is SpriteRig3D:
		rig = visual
	elif _tableau:
		rig = _tableau.get_node_or_null("RegisteredFamilyRig") as SpriteRig3D
	elif actor:
		rig = actor.find_child("CloseParishRig",true,false) as SpriteRig3D
		if not rig:
			rig = actor.find_child("CloseSpiritRig",true,false) as SpriteRig3D
	if rig and rig.rig_def:
		return "Живой риг · %d слоёв" % rig.rig_def.layers.size()
	return "2.5D · исходная постановка" if _current_entry().kind != "ensemble" else "5 героев · один студийный свет"

func _unhandled_input(event: InputEvent) -> void:
	if _capture or _check:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			dragging = event.pressed
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom = clampf(zoom*(.91 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1),.47,2.4)
	elif event is InputEventMouseMotion and dragging and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		yaw = clampf(yaw-event.relative.x*.006,-1.08,1.08)
		elev = clampf(elev+event.relative.y*.005,-.55,.72)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_LEFT: _browse(-1)
			KEY_RIGHT: _browse(1)
			KEY_SPACE: _action()
			KEY_R: _reset_camera()
			KEY_C: crouch = not crouch
			KEY_P: _set_paused(not _pause)
			KEY_A:
				auto_orbit = not auto_orbit
				_orbit_toggle.set_pressed_no_signal(auto_orbit)
			KEY_L:
				light_mode = (light_mode+1)%LIGHT_NAMES.size()
				_lighting_picker.select(light_mode)
			KEY_H: _left.visible = not _left.visible

func _wait_frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _check_playlist() -> void:
	var failed := 0
	var distinct := {}
	for i in entries.size():
		if not _select(i):
			failed += 1
			continue
		await _wait_frames(4)
		var e := entries[i]
		var id := "%s/%s" % [e.title,e.variant]
		if distinct.has(id) or not actor.is_inside_tree() or not visual.is_inside_tree():
			failed += 1
		distinct[id] = true
		print("ATELIER_CHECK ",i," ",id," ",_backend_label())
		if i == 0:
			_filter(1)
			_browse(1)
			_filter(0)
			_reset_camera()
			_set_paused(true)
			_set_paused(false)
	print("ATELIER_CHECK_DONE entries=",entries.size()," failures=",failed)
	get_tree().quit(int(failed > 0))

func _record_playlist() -> void:
	if _out.is_empty() or DisplayServer.get_name() == "headless":
		push_error("ATELIER_CAPTURE requires guarded native Metal and GODOT_QA_OUTPUT")
		get_tree().quit(2)
		return
	var renderer := RenderingServer.get_current_rendering_driver_name()
	if renderer != "metal":
		push_error("ATELIER expected Metal, got "+renderer)
		get_tree().quit(2)
		return
	var folder := _out.path_join("frames")
	DirAccess.make_dir_recursive_absolute(folder)
	var manifest: Array[Dictionary] = []
	var frame_no := 0
	var playlist: Array[int] = []
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("atelier-take=") and arg.get_slice("=",1).is_valid_int():
			var take := int(arg.get_slice("=",1))
			if take >= 0 and take < entries.size():
				playlist.append(take)
	if playlist.is_empty():
		if _clip:
			playlist.assign([0,1,5,12,15,18,32,34,entries.size()-3,entries.size()-1])
		else:
			for idx in entries.size():
				playlist.append(idx)
	for i in playlist:
		if not _select(i):
			get_tree().quit(2)
			return
		var e := entries[i]
		var chapter_kind: String = e.kind
		var frames := roundi(float(e.seconds)*FRAME_RATE)
		await _wait_frames(7)
		var start := frame_no
		print("ATELIER_CAPTURE ",i," ",e.title," / ",e.variant," ",_backend_label())
		for f in frames:
			var phase := float(f)/maxi(1,frames-1)
			var time := float(f)/FRAME_RATE
			if f == 3:
				_action()
			var arc := .40 if chapter_kind != "ensemble" else .27
			if chapter_kind in ["window","parish"]:
				arc *= .70
			yaw = lerpf(-arc,arc,smoothstep(0.,1.,phase))
			zoom = 1.0 - pow(sin(phase*PI),2.)*(.10 if chapter_kind != "ensemble" else .06)
			elev = .065 + sin(phase*PI)*.115
			light_mode = 0
			_update_lighting(0.)
			# A consistent low-speed key sweep reads the normal layers, with
			# identical lighting motion for each pose rather than local cheats.
			key.rotation_degrees.y = lerpf(-46.,27.,smoothstep(0.,1.,phase))
			_pose_camera()
			cue_clock = time-.10
			_drive_cue(time)
			await RenderingServer.frame_post_draw
			var frame := get_viewport().get_texture().get_image()
			if not frame or frame.is_empty() or frame.save_jpg(folder.path_join("%06d.jpg"%frame_no),.91) != OK:
				push_error("ATELIER_FRAME_FAIL %d"%frame_no)
				get_tree().quit(2)
				return
			frame_no += 1
		manifest.append({"index":i,"title":e.title,"pose":e.variant,"group":GROUPS[e.group],"begin_frame":start,"end_frame":frame_no-1,"backend":_backend_label()})
	var out := FileAccess.open(_out.path_join("atelier_timeline.json"),FileAccess.WRITE)
	if not out:
		get_tree().quit(2)
		return
	out.store_string(JSON.stringify({"renderer":renderer,"fps":FRAME_RATE,"frames":frame_no,"chapters":manifest},"  ")+"\n")
	out.close()
	print("ATELIER_CAPTURE_DONE renderer=",renderer," frames=",frame_no," chapters=",manifest.size())
	get_tree().quit(0)
