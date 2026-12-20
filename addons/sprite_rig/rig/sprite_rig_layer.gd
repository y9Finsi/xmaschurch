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
