class_name SpriteRigDef
extends Resource

## Описание 2.5D-рига: холст, пивоты, слои-кости. Один ресурс = один персонаж.
## Слои рисуются в рантайме, поэтому для нового персонажа нужно только:
##   1) PNG-слои в едином холсте canvas_size;
##   2) этот ресурс со списком слоёв (пивоты/родители/z/параллакс/нормали);
##   3) (опц.) карты нормалей: tools/gen_normal_maps.py <папка персонажа>.

@export var id: String = ""
const LiveProfile = preload("res://addons/sprite_rig/live/profile.gd")
@export var motion_profile: LiveProfile
@export var display_name: String = ""
@export var canvas_size: Vector2i = Vector2i(1344, 2985)
## Точка стоп — origin узла SpriteRig / SpriteRig3D.
@export var feet_pivot: Vector2 = Vector2(638, 2930)
## Центр тени на земле (в координатах холста).
@export var ground_pivot: Vector2 = Vector2(638, 2945)
@export var layers: Array[SpriteRigLayer] = []
## Референс-картинка для тест-стенда (опционально).
@export_file("*.png") var reference_texture: String = ""
## Композитная карта нормалей всего персонажа для SpriteRig3D (опционально).
@export_file("*.png") var composite_normal: String = ""


## Слои в порядке отрисовки (снизу вверх): по z_index, внутри равных z — по порядку в списке.
func get_draw_order() -> Array[SpriteRigLayer]:
	var indexed: Array = []
	for i in range(layers.size()):
		indexed.append([i, layers[i]])
	indexed.sort_custom(func(a: Array, b: Array) -> bool:
		var za: int = a[1].z_index
		var zb: int = b[1].z_index
		if za == zb:
			return a[0] < b[0]
		return za < zb)
	var out: Array[SpriteRigLayer] = []
	for entry in indexed:
		out.append(entry[1])
	return out


func get_layer(key: String) -> SpriteRigLayer:
	for layer in layers:
		if layer.key == key:
			return layer
	return null
