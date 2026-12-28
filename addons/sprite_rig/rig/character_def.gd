@tool
class_name CharacterDef
extends Resource

## Карточка персонажа-спрайта для док-панели «Sprite Rig 2.5D»:
## базовый PNG, набор эмоций, позы-пресеты, анимация по умолчанию, рост и наклон.
## Файл: assets/characters/<категория>/<id>/<id>.character.tres.
## Из дока персонаж добавляется в текущую сцену готовым CharacterSprite.

@export_group("Основное")
@export var id: String = ""
@export var display_name: String = ""
## Категория для списка в доке: parishioner / angel / demon / heroine / other.
@export var category: String = "other"
@export_multiline var notes: String = ""

@export_group("Визуал")
const Profile = preload("res://addons/sprite_rig/live/profile.gd")
@export var motion_profile: Profile = preload("res://addons/sprite_rig/live/paper.tres")
@export var base_texture: Texture2D
## Эмоции: ключ -> PNG (neutral, sad, angry, scared, hopeful, smile, ...).
@export var expressions: Dictionary = {}
## Рост в метрах (0 — не масштабировать, оставить pixel_size сцены).
@export_range(0.0, 4.0, 0.01) var height: float = 1.75
@export_enum("none", "breathing", "tremble", "float") var animation: String = "breathing"
@export_range(0.2, 3.0, 0.05) var animation_speed: float = 1.0
@export_range(0.0, 2.0, 0.05) var animation_amount: float = 1.0
@export var face_camera: bool = true
@export_range(-45.0, 45.0, 0.5) var lean_deg: float = 0.0
@export_range(-45.0, 45.0, 0.5) var pitch_deg: float = 0.0

@export_group("Позы")
## Пресеты поз: имя -> {emotion, animation, animation_speed, animation_amount,
## lean_deg, pitch_deg, face_camera, height}.
@export var poses: Dictionary = {}
@export var default_pose: String = ""


func get_pose_names() -> Array:
	var names: Array = poses.keys()
	names.sort()
	return names


## Переносит настройки карточки на готовый CharacterSprite.
func apply_to(sprite: CharacterSprite) -> void:
	if sprite == null:
		return
	sprite.actor_id = id
	sprite.motion_profile = motion_profile.duplicate(false) if motion_profile and not Engine.is_editor_hint() else motion_profile
	sprite.base_texture = base_texture
	sprite.expressions = expressions
	sprite.height = height
	sprite.animation = animation
	sprite.animation_speed = animation_speed
	sprite.animation_amount = animation_amount
	sprite.face_camera = face_camera
	sprite.lean_deg = lean_deg
	sprite.pitch_deg = pitch_deg
	sprite.poses = poses
	if not default_pose.is_empty() and poses.has(default_pose):
		sprite.pose = default_pose
	else:
		sprite.emotion = "none"


## Создаёт новый CharacterSprite с настройками карточки (ещё не в дереве сцены).
func create_sprite() -> CharacterSprite:
	var sprite := CharacterSprite.new()
	sprite.name = "Char_" + (id if not id.is_empty() else "character")
	apply_to(sprite)
	return sprite
