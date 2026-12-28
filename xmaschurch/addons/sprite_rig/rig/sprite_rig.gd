@tool
class_name SpriteRig
extends Node2D

## 2.5D спрайтовый риг из слоёв: иерархия костей + процедурное дыхание,
## моргание, 3D-параллакс. Описание персонажа — в SpriteRigDef (layers, пивоты, z, parallax).
## Origin узла = точка стоп (rig_def.feet_pivot).
##
## Поддерживаемые ключи слоёв для анимации: legs, torso, arm_left, arm_right, head,
## eyes, brows, nose, mouth, hair. Остальные слои двигаются только параллаксом.

@export var rig_def: SpriteRigDef

@export_group("Breathing")
@export_range(0.4, 2.6, 0.05) var breath_speed: float = 1.0
@export_range(0.2, 2.0, 0.05) var breath_depth: float = 1.0
@export_range(0.0, 2.0, 0.05) var sway_amount: float = 1.0

@export_group("3D Parallax")
@export var mode_3d: bool = true
@export_range(0.0, 2.0, 0.05) var volume_3d: float = 1.0
@export var auto_orbit: bool = true
## Наклон всего холста (аффинный rotateX/rotateY). Для билборда в 3D выключается.
@export var canvas_tilt: bool = true

@export_group("Depth Settings")
## Множитель глубины слоёв (параллакс + наклон). 0 — плоская картинка, 1 — как в референсе.
@export_range(0.0, 2.0, 0.05) var depth_scale: float = 1.0
@export var ground_shadow: bool = true

@export_group("Lighting")
## Оборачивать слои в CanvasTexture(diffuse + normal) — для 2D Light2D.
@export var use_normal_maps: bool = true

@export_group("Size")
## Размер персонажа: множитель масштаба костей (независимо от scale/position самого узла).
@export_range(0.05, 4.0, 0.01) var rig_scale: float = 1.0:
	set(v):
		rig_scale = v
		if not _bones.is_empty():
			_apply_pose(0.0)

@export_group("Playback")
@export var playing: bool = true

## Взгляд от курсора/камеры: -1..1 по осям. Активен только при pointer_active = true.
var pointer_active: bool = false
var pointer_look: Vector2 = Vector2.ZERO

var _bones: Dictionary = {}
var _base_pos: Dictionary = {}
var _layers: Dictionary = {}
var _keys: Array[String] = []
var blink_rate := 1.0
var _time: float = 0.0
var _blink_timer: float = 2.4
var _blink_phase: float = 0.0
var _double_blink: bool = false
var _look: Vector2 = Vector2.ZERO
var _target_look: Vector2 = Vector2.ZERO
var _base_xform: Transform2D = Transform2D.IDENTITY
var _ground_shadow: Sprite2D
var _canvas_size: Vector2 = Vector2(1344, 2985)
var _feet_pivot: Vector2 = Vector2(638, 2930)


func _ready() -> void:
	_base_xform = transform
	rebuild()


## Пересобрать риг из rig_def (вызывать после смены ресурса в рантайме).
func rebuild() -> void:
	_clear_built()
	if rig_def == null:
		push_warning("SpriteRig: rig_def не задан")
		return
	_canvas_size = Vector2(rig_def.canvas_size)
	_feet_pivot = rig_def.feet_pivot
	for layer in _topo_order():
		_layers[layer.key] = layer
		_keys.append(layer.key)
	_build_bones()
	_build_ground_shadow()
	_apply_pose(0.0)


## Порядок сборки костей: родитель всегда раньше ребёнка (z_index на порядок не влияет).
func _topo_order() -> Array[SpriteRigLayer]:
	var out: Array[SpriteRigLayer] = []
	var pending: Array[SpriteRigLayer] = []
	pending.assign(rig_def.layers)
	var built: Dictionary = {}
	var guard := 0
	while not pending.is_empty() and guard < 128:
		guard += 1
		var progressed := false
		for i in range(pending.size()):
			var layer: SpriteRigLayer = pending[i]
			if layer.parent == "" or built.has(layer.parent):
				out.append(layer)
				built[layer.key] = true
				pending.remove_at(i)
				progressed = true
				break
		if not progressed:
			break
	for layer in pending:
		out.append(layer)
	return out


## Позиция/масштаб рига в родителе. Вызывать после add_child или до него — _base_xform перечитается в _ready.
func set_rig_transform(pos: Vector2, scl: float) -> void:
	_base_xform = Transform2D(0.0, Vector2(scl, scl), 0.0, pos)
	transform = _base_xform


## Точки пивотов в глобальных координатах — для отладочного оверлея костей.
func get_bone_points() -> Array:
	var out: Array = []
	for key in _keys:
		var layer: SpriteRigLayer = _layers[key]
		var bone: Node2D = _bones[key]
		var parent_key: String = layer.parent
		out.append({
			"name": key,
			"pos": bone.global_position,
			"parent": _bones[parent_key].global_position if parent_key != "" and _bones.has(parent_key) else null,
			"depth": layer.depth,
		})
	return out


## Ключи слоёв в порядке отрисовки.
func get_layer_keys() -> Array[String]:
	return _keys.duplicate()


func _clear_built() -> void:
	for child in get_children():
		child.queue_free()
	_bones.clear()
	_base_pos.clear()
	_layers.clear()
	_keys.clear()
	_ground_shadow = null


func _build_bones() -> void:
	for key in _keys:
		var layer: SpriteRigLayer = _layers[key]
		var bone := Node2D.new()
		bone.name = layer.node_name if layer.node_name != "" else key.capitalize()
		bone.z_as_relative = false
		bone.z_index = layer.z_index

		var parent_bone: Node2D = self
		if layer.parent != "":
			if _bones.has(layer.parent):
				parent_bone = _bones[layer.parent]
				bone.position = layer.pivot - (_layers[layer.parent] as SpriteRigLayer).pivot
			else:
				push_warning("SpriteRig: у слоя '%s' нет родителя '%s'" % [key, layer.parent])
		else:
			bone.position = Vector2.ZERO
		parent_bone.add_child(bone)

		var spr := Sprite2D.new()
		spr.name = "Sprite"
		spr.centered = false
		spr.offset = _sprite_offset(layer)
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		spr.texture = _load_layer_texture(layer)
		bone.add_child(spr)

		_bones[key] = bone
		_base_pos[key] = bone.position


func _sprite_offset(layer: SpriteRigLayer) -> Vector2:
	var has_packed := not layer.packed_texture_path.is_empty() and ResourceLoader.exists(layer.packed_texture_path)
	return (layer.content_offset if has_packed else Vector2.ZERO) - layer.pivot


## Переиспользовать существующие кости и Sprite2D при смене позы с тем же набором ключей.
func reuse_pose(pose: SpriteRigDef) -> void:
	rig_def = pose
	_canvas_size = Vector2(rig_def.canvas_size)
	_feet_pivot = rig_def.feet_pivot
	var old_keys := _keys.duplicate()
	var old_bones := _bones.duplicate()
	_layers.clear()
	_keys.clear()
	_bones.clear()
	_base_pos.clear()
	for layer in _topo_order():
		_layers[layer.key] = layer
		_keys.append(layer.key)
	for key in _keys:
		var layer: SpriteRigLayer = _layers[key]
		var parent_bone: Node2D = self
		if layer.parent != "" and _bones.has(layer.parent):
			parent_bone = _bones[layer.parent]
		var bone: Node2D = old_bones.get(key)
		if is_instance_valid(bone):
			old_bones.erase(key)
			if bone.get_parent() != parent_bone:
				bone.reparent(parent_bone, false)
			bone.visible = true
		else:
			bone = Node2D.new()
			bone.name = layer.node_name if layer.node_name != "" else key.capitalize()
			bone.z_as_relative = false
			parent_bone.add_child(bone)
			var new_spr := Sprite2D.new()
			new_spr.name = "Sprite"
			new_spr.centered = false
			new_spr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			bone.add_child(new_spr)
		bone.z_index = layer.z_index
		bone.rotation = 0.0
		bone.scale = Vector2.ONE
		if layer.parent != "" and _layers.has(layer.parent):
			bone.position = layer.pivot - (_layers[layer.parent] as SpriteRigLayer).pivot
		else:
			bone.position = Vector2.ZERO
		var spr := bone.get_node("Sprite") as Sprite2D
		spr.offset = _sprite_offset(layer)
		spr.texture = _load_layer_texture(layer)
		_bones[key] = bone
		_base_pos[key] = bone.position
	for leftover_key in old_bones:
		var old_bone: Node2D = old_bones[leftover_key]
		if is_instance_valid(old_bone):
			old_bone.get_parent().remove_child(old_bone)
			old_bone.queue_free()
	_apply_pose(0.0)


func _load_layer_texture(layer: SpriteRigLayer) -> Texture2D:
	var diff_path := layer.effective_texture_path()
	var diffuse: Texture2D = load(diff_path) if diff_path != "" else null
	var norm_path := layer.effective_normal_path()
	if use_normal_maps and norm_path != "" and ResourceLoader.exists(norm_path):
		var canvas_tex := CanvasTexture.new()
		canvas_tex.diffuse_texture = diffuse
		canvas_tex.normal_texture = load(norm_path)
		canvas_tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		return canvas_tex
	return diffuse


func _build_ground_shadow() -> void:
	if not ground_shadow or rig_def == null:
		return
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	grad.colors = PackedColorArray([
		Color(0.0, 0.0, 0.0, 0.6),
		Color(0.659, 0.333, 0.969, 0.16),
		Color(0.0, 0.0, 0.0, 0.0),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 256
	tex.height = 256
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)

	_ground_shadow = Sprite2D.new()
	_ground_shadow.name = "GroundShadow"
	_ground_shadow.texture = tex
	_ground_shadow.z_as_relative = false
	_ground_shadow.z_index = -1
	_ground_shadow.position = rig_def.ground_pivot - _feet_pivot
	_ground_shadow.scale = Vector2(285.0 / 128.0, 34.0 / 128.0)
	add_child(_ground_shadow)


func _process(delta: float) -> void:
	_apply_pose(delta)


func _apply_pose(delta: float) -> void:
	if rig_def == null or _bones.is_empty():
		return
	if playing and delta > 0.0:
		_time += delta * breath_speed

	# Взгляд: курсор/камера, если активны, иначе лёгкая авто-орбита.
	if pointer_active:
		_target_look = pointer_look
	elif auto_orbit:
		_target_look = Vector2(sin(_time * 0.55) * 0.45, cos(_time * 0.42) * 0.3)
	else:
		_target_look = Vector2.ZERO
	if delta > 0.0:
		_look = _look.lerp(_target_look, 1.0 - pow(0.001, delta))
	else:
		_look = _target_look

	var blink_scale := _update_blink(delta) if playing and delta > 0.0 else 1.0

	var freq := 0.28
	var phase := _time * freq
	var b := _breath_wave(phase)
	var b_follow := _breath_wave(phase - 0.08)
	var b_hair := _breath_wave(phase - 0.13)

	var d := breath_depth
	var s := sway_amount
	# Глубина: volume_3d * depth_scale. 0 — слои не разъезжаются и холст не наклоняется.
	var v := (volume_3d * depth_scale) if mode_3d else 0.0

	var wave := (b - 0.5) * 2.0
	var wave_f := (b_follow - 0.5) * 2.0
	var wave_h := (b_hair - 0.5) * 2.0

	# Стандартные кости. Параллакс-смещение каждого слоя — layer.parallax * _look * v.
	_apply_bone("legs",
		Vector2.ZERO, 0.0, Vector2(1.0, 1.0 + b * 0.0035 * d))

	_apply_bone("torso",
		Vector2(0.0, -b * 13.0 * d),
		deg_to_rad(-wave * 0.55 * d),
		Vector2((1.0 + b * 0.013 * d) * (1.0 - absf(_look.x) * 0.012 * v), 1.0 + b * 0.018 * d))

	_apply_bone("arm_left",
		Vector2(-b_follow * 2.5 * d, -b_follow * 3.0 * d),
		deg_to_rad(wave_f * 1.15 * s))
	_apply_bone("arm_right",
		Vector2(b_follow * 3.5 * d, -b_follow * 2.0 * d),
		deg_to_rad(-wave_f * 1.6 * s))

	_apply_bone("head",
		Vector2(0.0, -b_follow * 2.5 * d),
		deg_to_rad(-wave_f * 1.1 * d + _look.x * 1.8 * v),
		Vector2(1.0 - absf(_look.x) * 0.01 * v, 1.0))

	_apply_bone("eyes",
		Vector2(sin(_time * 0.7) * 1.2, cos(_time * 0.5) * 0.8),
		0.0,
		Vector2(1.0, blink_scale))
	_apply_bone("brows",
		Vector2(0.0, -b * 2.2 * d + (1.0 - blink_scale) * 3.5))
	_apply_bone("nose",
		Vector2(sin(_time * 0.7) * 0.4, -b * 0.6 * d))
	_apply_bone("mouth",
		Vector2(0.0, b * 1.4 * d),
		0.0,
		Vector2(1.0 + b * 0.015 * d, 1.0 + b * 0.075 * d))
	_apply_bone("hair",
		Vector2(0.0, -b_hair * 1.5 * s),
		deg_to_rad(wave_h * 0.95 * s),
		Vector2(1.0 + b_hair * 0.005 * s, 1.0 + b_hair * 0.008 * s))

	# Нестандартные слои: только параллакс.
	for key in _keys:
		if key in ["legs", "torso", "arm_left", "arm_right", "head", "eyes", "brows", "nose", "mouth", "hair"]:
			continue
		var layer: SpriteRigLayer = _layers[key]
		_set_bone(key, layer.parallax * _look * v)

	# Тень на земле: плывёт вбок от взгляда и сужается на вдохе.
	if _ground_shadow != null:
		_ground_shadow.position = rig_def.ground_pivot - _feet_pivot + Vector2(-_look.x * 24.0 * v, 0.0)
		_ground_shadow.scale = Vector2((285.0 - b * 12.0 * d) / 128.0, 34.0 / 128.0)

	# В редакторе не трогаем transform узла: позиция/масштаб/поворот правятся гизмо как обычно.
	if Engine.is_editor_hint():
		_base_xform = transform
		return

	# 3D-наклон всего холста (аффинная аппроксимация CSS rotateX/rotateY).
	if v > 0.0 and canvas_tilt:
		var rx := deg_to_rad(-_look.y * 4.5 * v)
		var ry := deg_to_rad(_look.x * 6.5 * v)
		var tilt := Transform2D(Vector2(cos(ry), sin(ry) * sin(rx)), Vector2(0.0, cos(rx)), Vector2.ZERO)
		var center := _canvas_size * 0.5 - _feet_pivot
		transform = _base_xform * Transform2D(0.0, center) * tilt * Transform2D(0.0, -center)
	else:
		transform = _base_xform


## Применяет дыхание + параллакс слоя к стандартной кости (если слой есть в риге).
func _apply_bone(key: String, anim_offset: Vector2, rot: float = 0.0, scl: Vector2 = Vector2.ONE) -> void:
	if not _bones.has(key):
		return
	var layer: SpriteRigLayer = _layers[key]
	var v := (volume_3d * depth_scale) if mode_3d else 0.0
	_set_bone(key, anim_offset + layer.parallax * _look * v, rot, scl)


func _set_bone(key: String, offset: Vector2, rot: float = 0.0, scl: Vector2 = Vector2.ONE) -> void:
	var bone: Node2D = _bones[key]
	bone.position = (_base_pos[key] as Vector2) + offset
	bone.rotation = rot
	bone.scale = scl


# Асимметричная кривая дыхания: вдох чуть быстрее, выдох мягче и длиннее.
func _breath_wave(phase: float) -> float:
	var p := fposmod(phase, 1.0)
	if p < 0.42:
		var t := p / 0.42
		return 0.5 - 0.5 * cos(PI * t)
	var t := (p - 0.42) / 0.58
	return 0.5 + 0.5 * cos(PI * pow(t, 0.88))


func _update_blink(delta: float) -> float:
	if _blink_phase > 0.0:
		_blink_phase += delta * 6.5
		if _blink_phase >= 1.0:
			if _double_blink:
				_double_blink = false
				_blink_phase = 0.01
			else:
				_blink_phase = 0.0
				_blink_timer = randf_range(2.6, 5.4)
	else:
		_blink_timer -= delta * blink_rate
		if _blink_timer <= 0.0:
			_blink_phase = 0.01
			_double_blink = randf() < 0.25

	if _blink_phase <= 0.0:
		return 1.0
	return 1.0 - sin(_blink_phase * PI) * 0.93
