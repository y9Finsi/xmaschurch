@tool
class_name SpriteRig3D
extends Node3D

## 2.5D-риг в 3D-мире: рендерит SpriteRig в SubViewport (прозрачный фон) и выводит
## на билборд-квад с полноценным PBR-материалом: albedo = живой рендер рига,
## normal map = композитная карта нормалей персонажа (rig_def.composite_normal).
## Реагирует на свет сцены, умеет параллакс от камеры и настройки глубины.
## Origin узла = стопы персонажа. @tool: превью и размер видны прямо в редакторе.

@export var rig_def: SpriteRigDef:
	set(v):
		rig_def = v
		_rebuild_if_ready()

@export_group("Size")
## Высота персонажа в метрах (по высоте холста). Меняй прямо в инспекторе/скрипте.
@export_range(0.2, 6.0, 0.01) var world_height: float = 1.75:
	set(v):
		world_height = v
		_apply_world_size()
## Во сколько раз персонаж шире/уже относительно пропорций холста.
@export_range(0.5, 2.0, 0.01) var width_scale: float = 1.0:
	set(v):
		width_scale = v
		_apply_world_size()

@export_group("World")
@export_enum("Fixed Y", "Full", "Off") var billboard_mode: int = 0:
	set(v):
		billboard_mode = v
		_apply_material()

@export_group("Lighting")
## false — unshaded (свет сцены не влияет).
@export var lit: bool = true:
	set(v):
		lit = v
		_apply_material()
@export_range(0.0, 2.0, 0.05) var normal_strength: float = 1.0:
	set(v):
		normal_strength = v
		_apply_material()
## Самоподсветка albedo (0..1): чтобы персонаж не проваливался в чёрное в тёмных сценах.
@export_range(0.0, 1.0, 0.05) var self_illumination: float = 0.35:
	set(v):
		self_illumination = v
		_apply_material()

@export_group("Depth Settings")
## Множитель глубины слоёв рига (2.5D-параллакс внутри квада). 0 — слои не разъезжаются.
@export_range(0.0, 2.0, 0.05) var parallax_depth: float = 1.0:
	set(v):
		parallax_depth = v
		if _rig != null:
			_rig.depth_scale = v
## Смотреть на камеру: сдвиг слоёв и взгляд персонажа зависят от положения камеры.
@export var camera_parallax: bool = true
## Дистанция (в метрах) от центра персонажа до камеры, на которой взгляд достигает ±1.
@export_range(0.5, 10.0, 0.1) var parallax_distance: float = 3.0

@export_group("Render")
## Разрешение SubViewport относительно холста рига (0.25 = 336x746 для 1344x2985).
@export_range(0.1, 0.5, 0.05) var render_scale: float = 0.25:
	set(v):
		render_scale = v
		_rebuild_if_ready()
@export var render_priority: int = 0:
	set(v):
		render_priority = v
		_apply_material()
@export var ground_shadow: bool = false:
	set(v):
		ground_shadow = v
		if _rig != null:
			_rig.ground_shadow = v
			_rig.rebuild()

@export_group("Animation")
@export_range(0.4, 2.6, 0.05) var breath_speed: float = 1.0:
	set(v):
		breath_speed = v
		if _rig != null:
			_rig.breath_speed = v
@export_range(0.2, 2.0, 0.05) var breath_depth: float = 1.0:
	set(v):
		breath_depth = v
		if _rig != null:
			_rig.breath_depth = v
@export_range(0.0, 2.0, 0.05) var sway_amount: float = 1.0:
	set(v):
		sway_amount = v
		if _rig != null:
			_rig.sway_amount = v
@export var playing: bool = true:
	set(v):
		playing = v
		if _rig != null:
			_rig.playing = v

var _viewport: SubViewport
var _rig: SpriteRig
var _mesh: MeshInstance3D
var _material: StandardMaterial3D
var _external_look_active: bool = false
var _external_look: Vector2 = Vector2.ZERO


func _ready() -> void:
	rebuild()


func _process(_delta: float) -> void:
	if _rig == null:
		return
	if Engine.is_editor_hint():
		# В редакторе камеры сцены нет — слои стоят ровно, превью просто дышит.
		_rig.pointer_active = false
		return
	if _external_look_active:
		_rig.pointer_active = true
		_rig.pointer_look = _external_look
		return
	if not camera_parallax:
		_rig.pointer_active = false
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_rig.pointer_active = false
		return
	# Положение камеры в локальных координатах персонажа относительно центра квада.
	var local := global_transform.affine_inverse() * cam.global_position
	var rel := local - _mesh.position
	_rig.pointer_active = true
	_rig.pointer_look = Vector2(
		clampf(rel.x / parallax_distance, -1.0, 1.0),
		clampf(-rel.y / parallax_distance, -1.0, 1.0))


## Ручное управление взглядом (например, смотреть на игрока). Отключает camera_parallax до clear_look().
func set_look(look: Vector2) -> void:
	_external_look_active = true
	_external_look = look


func clear_look() -> void:
	_external_look_active = false


## Быстро задать размер в метрах (алиас для world_height).
func set_world_height(height: float) -> void:
	world_height = height


## Пересобрать ноду из rig_def (после смены ресурса/настроек в рантайме).
func rebuild() -> void:
	_clear_built()
	if rig_def == null:
		push_warning("SpriteRig3D: rig_def не задан")
		return

	var canvas := Vector2(rig_def.canvas_size)
	var feet := rig_def.feet_pivot

	# 1. SubViewport с 2D-ригом.
	var vp_size := Vector2i(maxi(2, roundi(canvas.x * render_scale)), maxi(2, roundi(canvas.y * render_scale)))
	_viewport = SubViewport.new()
	_viewport.name = "RigViewport"
	_viewport.size = vp_size
	_viewport.transparent_bg = true
	_viewport.disable_3d = true
	_viewport.gui_disable_input = true
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_viewport)

	_rig = _create_rig()
	_rig.name = "Rig"
	_rig.rig_def = rig_def
	_rig.mode_3d = true
	_rig.canvas_tilt = false
	_rig.auto_orbit = false
	_rig.ground_shadow = ground_shadow
	_rig.breath_speed = breath_speed
	_rig.breath_depth = breath_depth
	_rig.sway_amount = sway_amount
	_rig.depth_scale = parallax_depth
	_rig.playing = playing
	_viewport.add_child(_rig)
	var center_local := canvas * 0.5 - feet
	_rig.set_rig_transform(Vector2(vp_size) * 0.5 - center_local * render_scale, render_scale)

	# 2. Квад-билборд. Низ квада = линия стоп (feet_pivot).
	var quad := QuadMesh.new()
	_mesh = MeshInstance3D.new()
	_mesh.name = "Quad"
	_mesh.mesh = quad
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)

	# 3. Материал: живой рендер + карта нормалей.
	_material = StandardMaterial3D.new()
	_material.albedo_texture = _viewport.get_texture()
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mesh.material_override = _material

	_apply_world_size()
	_apply_material()


func _clear_built() -> void:
	for child in get_children():
		child.queue_free()
	_viewport = null
	_rig = null
	_mesh = null
	_material = null


func _rebuild_if_ready() -> void:
	if _mesh != null and is_instance_valid(_mesh):
		rebuild()


## Размер в мире: высота/ширина квада и его положение относительно стоп.
func _apply_world_size() -> void:
	if _mesh == null or _material == null or rig_def == null:
		return
	var canvas := Vector2(rig_def.canvas_size)
	var feet := rig_def.feet_pivot
	var width := world_height * (canvas.x / canvas.y) * width_scale
	var quad := _mesh.mesh as QuadMesh
	if quad != null:
		quad.size = Vector2(width, world_height)
	# В 3D +Y — вверх (в холсте y растёт вниз), поэтому центр квада поднят на высоту стоп.
	_mesh.position = Vector3(
		(canvas.x * 0.5 - feet.x) / canvas.x * width,
		(feet.y / canvas.y - 0.5) * world_height,
		0.0)
	_mesh.extra_cull_margin = maxf(width, world_height) * 0.5


func _apply_material() -> void:
	if _material == null or _viewport == null or rig_def == null:
		return
	_material.render_priority = render_priority
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL if lit else BaseMaterial3D.SHADING_MODE_UNSHADED

	# Карта нормалей.
	var has_normal := lit and rig_def.composite_normal != "" and ResourceLoader.exists(rig_def.composite_normal)
	_material.normal_enabled = has_normal
	if has_normal:
		_material.normal_texture = load(rig_def.composite_normal)
		_material.normal_scale = normal_strength

	# Самоподсветка albedo, чтобы персонаж читался в тёмных сценах.
	var has_emission := lit and self_illumination > 0.0
	_material.emission_enabled = has_emission
	if has_emission:
		_material.emission = Color(1, 1, 1)
		_material.emission_energy_multiplier = self_illumination
		_material.emission_texture = _viewport.get_texture()
		_material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY

	match billboard_mode:
		0:
			_material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		1:
			_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_:
			_material.billboard_mode = BaseMaterial3D.BILLBOARD_DISABLED
	_material.billboard_keep_scale = true


## Внутренний 2D-риг (для прямого доступа к параметрам дыхания/взгляда).
func get_rig() -> SpriteRig:
	return _rig


## Персонажи с собственными жестами могут расширить базовую анимацию SpriteRig.
func _create_rig() -> SpriteRig:
	return SpriteRig.new()
