@tool
class_name SpriteRigLayer
extends Resource

## Один слой-кость 2.5D-рига. Пивот задаётся в координатах холста (canvas_size у SpriteRigDef).

## Стандартный ключ анимации: legs, torso, arm_left, arm_right, head, eyes, brows, nose, mouth, hair.
## Нестандартные ключи получают только параллакс (layer.parallax).
@export var key: String = ""
## Имя узла-кости в дереве рига (Legs, Torso, ...).
@export var node_name: String = ""
## Ключ родительской кости; пусто — корень (Legs).
@export var parent: String = ""
## Точка вращения (сустав) в координатах холста.
@export var pivot: Vector2 = Vector2.ZERO
## Абсолютный z_index слоя (рисуется поверх слоёв с меньшим z).
@export var z_index: int = 0
## Глубина слоя для 2.5D-параллакса: смещение слоя в пикселях холста при взгляде -1..1.
@export var parallax: Vector2 = Vector2.ZERO
## Условная глубина слоя (0 — опора/земля, больше — ближе к камере). Для теней, сортировки, отладки.
@export var depth: float = 0.0
@export_file("*.png") var texture_path: String = ""
## Карта нормалей слоя (опционально): CanvasTexture для 2D-света, композит — для 3D.
@export_file("*.png") var normal_path: String = ""
## Оптимизированная (очищенная/обрезанная) копия без изменения исходного texture_path.
@export_file("*.png") var packed_texture_path: String = ""
## Оптимизированная карта нормалей слоя (полноразмерная или обрезанная под content_offset/content_size).
@export_file("*.png") var packed_normal_path: String = ""
## Смещение верхнего левого угла обрезанной текстуры в пикселях полного холста.
@export var content_offset: Vector2 = Vector2.ZERO
## Размер обрезанной текстуры в пикселях полного холста (0,0 = полный холст).
@export var content_size: Vector2 = Vector2.ZERO


func effective_texture_path() -> String:
	if not packed_texture_path.is_empty() and ResourceLoader.exists(packed_texture_path):
		return packed_texture_path
	return texture_path


func effective_normal_path() -> String:
	if not packed_normal_path.is_empty() and ResourceLoader.exists(packed_normal_path):
		return packed_normal_path
	return normal_path


func canvas_uv_rect(canvas_size: Vector2) -> Vector4:
	if content_size.x <= 0.0 or content_size.y <= 0.0 or packed_texture_path.is_empty() or not ResourceLoader.exists(packed_texture_path):
		return Vector4(0.0, 0.0, 1.0, 1.0)
	var min_uv := content_offset / canvas_size
	var max_uv := (content_offset + content_size) / canvas_size
	return Vector4(min_uv.x, min_uv.y, max_uv.x, max_uv.y)
