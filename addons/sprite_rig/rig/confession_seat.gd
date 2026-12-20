@tool
class_name ConfessionSeat
extends Marker3D

## Слот прихожанина на скамье (для очереди исповеди, scenes/events/confession/confessional.gd).
## Маркер ставится в точке «ноги сидящего» (на полу у скамьи) — двигай гизмо в 3D.
##
## occupant — id карточки из data/confessions/<id>.tres: этот прихожанин сидит здесь
## (в редакторе сразу видно его полупрозрачный силуэт). Пусто — место заполняется
## автоматически следующими по очереди прихожанами без явного места.
##
## В игре confessional.gd берёт слоты из сцены (ConfessionSeats) и сажает сюда людей;
## никаких формул рассадки в коде нет.

## id карточки прихожанина (data/confessions). Пусто — место свободное (авто-заполнение).
@export var occupant: String = "":
	set(v):
		occupant = v
		_refresh_preview()

@export_group("Вид на скамье")
## Какая часть силуэта видна над скамьёй (0.55 — только верх, как сидящий).
@export_range(0.2, 1.0, 0.01) var visible_part: float = 0.55:
	set(v):
		visible_part = v
		_refresh_preview()
## На сколько поднять спрайт над маркером (метры): маркер на полу, спрайт — над скамьёй.
@export_range(0.0, 1.5, 0.01) var raise_y: float = 0.55:
	set(v):
		raise_y = v
		_refresh_preview()
## Показывать силуэт прихожанина в режиме превью состояния сцены (StageDirector).
## В обычном режиме редактирования слоты пустые — сцена не забита «сидящими» спрайтами.
@export var preview_in_editor: bool = true:
	set(v):
		preview_in_editor = v
		_refresh_preview()
## На сколько метров выйти вперёд (к алтарю, -Z) перед подъёмом со скамьи.
@export_range(0.0, 1.5, 0.01) var stand_forward: float = 0.64:
	set(v):
		stand_forward = v

var _preview: CharacterSprite
var _preview_active := false
var _preview_snap: Dictionary = {}


func _ready() -> void:
	if Engine.is_editor_hint():
		_refresh_preview()


func _exit_tree() -> void:
	if _preview != null and is_instance_valid(_preview):
		_preview.queue_free()
	_preview = null


## Вызывается StageDirector/StageKit при включении/смене превью состояния сцены.
## Превью слота показывается только когда превью включено и выбран день этого прихожанина.
func on_stage_preview(snap: Dictionary, active: bool) -> void:
	if not Engine.is_editor_hint():
		return
	_preview_snap = snap
	_preview_active = active
	_refresh_preview()


## Настроить рантайм-спрайт под это место (положение над скамьёй + видимая часть).
func configure_sprite(sprite: CharacterSprite, data: ConfessionData) -> void:
	if sprite == null or data == null:
		return
	sprite.configure_from_data(data, global_position + Vector3(0.0, raise_y, 0.0))
	sprite.visible_part = visible_part
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.modulate = Color.WHITE


## Точка, где прихожанин встаёт перед скамьёй (шаг вперёд, к алтарю).
func stand_position() -> Vector3:
	return global_position + Vector3(0.0, 0.0, -stand_forward)


## Карточка назначенного прихожанина (или null).
func get_confession() -> ConfessionData:
	if occupant.is_empty():
		return null
	return ConfessionSeat.find_confession(occupant)


## Найти карточку исповеди по id среди data/confessions/*.tres.
static func find_confession(id: String) -> ConfessionData:
	if id.is_empty():
		return null
	var dir := DirAccess.open("res://data/confessions")
	if dir == null:
		return null
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".tres"):
			var card := load("res://data/confessions/" + file_name) as ConfessionData
			if card != null and card.id == id:
				dir.list_dir_end()
				return card
		file_name = dir.get_next()
	dir.list_dir_end()
	return null


func _refresh_preview() -> void:
	if not Engine.is_editor_hint() or not is_inside_tree():
		return
	if _preview != null and is_instance_valid(_preview):
		if _preview.get_parent() == self:
			remove_child(_preview)
		_preview.queue_free()
	_preview = null
	if not preview_in_editor or occupant.is_empty() or not _preview_active:
		return
	var data := get_confession()
	if data == null:
		return
	# В превью состояния — только прихожане выбранного дня.
	var day := int(_preview_snap.get("day", -1))
	if day >= 0 and data.day != day:
		return
	var sprite := CharacterSprite.new()
	sprite.name = "SeatPreview"
	add_child(sprite, false)
	sprite.configure_from_data(data)
	if data.performance:
		sprite.pin_pose_canvas = true
		sprite.expressions = data.performance.expressions
		sprite.poses = data.performance.poses
		sprite.pose = data.performance.default_pose
	sprite.visible_part = visible_part
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	sprite.position = Vector3(0.0, raise_y, 0.0)
	sprite.modulate = Color(1, 1, 1, 0.92)
	# Превью — только для редактора: не сохраняется в сцену.
	sprite.owner = null
	_preview = sprite
