@tool
class_name CharacterSprite
extends Sprite3D

## Мировой персонаж-спрайт для 3D-сцен: текстуры/эмоции, позы, высота в метрах,
## наклон, билборд к камере, процедурная анимация (дыхание / дрожь / парение)
## и маршрут по кривой Path3D.
## Наследует Sprite3D — виден и редактируется в редакторе как обычный спрайт:
## позиция/поворот/масштаб гизмо, текстура, эмоция, поза и анимация в инспекторе.
##
## height = 0 — не трогать регион/размер, выставленные в сцене (для готовых Sprite3D).
## height > 0 — авто-обрезка по непрозрачной области и подгонка под высоту в метрах (стопы в origin).

@export_group("Визуал")
## Идентификатор роли/персонажа (id прихожанина, "angel", "demon", ...) — для сценарных групп.
const Profile = preload("res://addons/sprite_rig/live/profile.gd")
@export var motion_profile: Profile = preload("res://addons/sprite_rig/live/paper.tres")
@export_tool_button("Создать свой профиль") var copy_profile = _copy_live_profile

func _copy_live_profile() -> void:
	motion_profile = motion_profile.duplicate(false) if motion_profile else Profile.new()
	notify_property_list_changed()

var _sheet := preload("res://addons/sprite_rig/live/sheet.gd").new()
@export var actor_id: String = ""
## Базовая текстура (как у Sprite3D). Эмоции подменяют её поверх.
@export var base_texture: Texture2D:
	set(v):
		base_texture = v
		_apply_look()
## Набор эмоций: ключ (neutral / sad / angry / scared / hopeful / smile / ...) -> текстура.
@export var expressions: Dictionary = {}:
	set(v):
		expressions = v
		_apply_look()
## Текущая эмоция. none или нет в expressions — базовая текстура.
@export_enum("none", "neutral", "sad", "angry", "scared", "hopeful", "smile") var emotion: String = "none":
	set(v):
		emotion = "none" if v.is_empty() else v
		_apply_look()
## Высота персонажа в метрах. 0 — оставить как выставлено у Sprite3D.
@export_range(0.0, 4.0, 0.01) var height: float = 0.0:
	set(v):
		height = v
		_apply_look()
## Какая часть силуэта видна (доля высоты сверху; 1.0 — весь). 0.55 — сидящий за скамьёй.
@export_range(0.1, 1.0, 0.01) var visible_part: float = 1.0:
	set(v):
		visible_part = v
		_apply_look()

## Use the base texture's pixel scale and origin for every variant.
## Opt-in: the PNGs must be authored against its canvas and foot line.
@export var pin_pose_canvas := false:
	set(v):
		pin_pose_canvas = v
		_apply_look()

@export_group("Позы")
## Пресеты поз: имя -> {emotion, animation, animation_speed, animation_amount,
## lean_deg, pitch_deg, face_camera, height}. Заполняется из CharacterDef или вручную.
@export var poses: Dictionary = {}
## Выбранная поза из poses (применяется сразу при смене).
@export var pose: String = "":
	set(v):
		pose = v
		apply_pose(v)

@export_group("Наклон и билборд")
## true — спрайт сам поворачивается к камере (с учётом lean/pitch); false — нативный billboard Sprite3D.
@export var face_camera: bool = false:
	set(v):
		face_camera = v
		_sync_billboard()
## Наклон вбок (roll), градусы. Работает при face_camera = true.
@export_range(-45.0, 45.0, 0.5) var lean_deg: float = 0.0
## Наклон вперёд/назад (pitch), градусы. Работает при face_camera = true.
@export_range(-45.0, 45.0, 0.5) var pitch_deg: float = 0.0
## Нативный billboard для режима face_camera = false.
@export_enum("Fixed Y", "Full", "Off") var native_billboard: int = 0:
	set(v):
		native_billboard = v
		_native_billboard = _billboard_from_int(v)
		_sync_billboard()

@export_group("Анимация")
@export_enum("none", "breathing", "tremble", "float") var animation: String = "none"
@export_range(0.2, 3.0, 0.05) var animation_speed: float = 1.0
@export_range(0.0, 2.0, 0.05) var animation_amount: float = 1.0

@export_group("Маршрут")
## Path3D, по кривой которого персонаж ходит в рантайме (пусто — стоит на месте).
## Точки кривой редактируются в 3D-вьюпорте при выбранном Path3D.
@export var route_path: NodePath
## off — стоять; loop — по кругу; pingpong — туда-обратно; once — один раз до конца.
@export_enum("off", "loop", "pingpong", "once") var route_mode: String = "off"
@export_range(0.05, 6.0, 0.05) var route_speed: float = 1.2
@export_range(0.0, 100.0, 0.1) var route_start_offset: float = 0.0

var _native_billboard: BaseMaterial3D.BillboardMode = BaseMaterial3D.BILLBOARD_FIXED_Y
var _last_base_texture: Texture2D
var _last_base_bounds := Rect2i()
var _base_pixel_size: float = 0.01
var _base_offset: Vector2 = Vector2.ZERO
var _base_region_h: float = 1.0
var _secondary := preload("res://addons/sprite_rig/live/motion.gd").new()
var _anim_time: float = 0.0
var _look_applied: bool = false
var _applied_scale_mul: Vector2 = Vector2.ONE
var _route: Path3D
var _route_dist: float = 0.0
var _route_dir: float = 1.0
var _route_done: bool = false
var _route_snap: bool = true


func _ready() -> void:
	if base_texture == null and texture != null:
		base_texture = texture
	_native_billboard = _billboard_from_int(native_billboard)
	_sync_billboard()
	_apply_look()
	_route = get_node_or_null(route_path) as Path3D
	_route_dist = maxf(route_start_offset, 0.0)
	_route_snap = true


func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if route_mode != "off":
		_update_route(delta)
	if not is_visible_in_tree():
		return
	_anim_time += delta * animation_speed
	if animation == "none" and not face_camera:
		# A still pose must remain a living painting: advance its ink clock.
		_sheet.sync(self,motion_profile,_anim_time,Vector2.ZERO)
		return
	var wave := _anim_wave()
	var offset_delta := Vector2.ZERO
	var scale_mul := Vector2.ONE

	match animation:
		"breathing":
			# Как у Demon Girl: вдох чуть активнее выдоха, грудь поднимается, спрайт чуть вытягивается.
			scale_mul = Vector2(1.0 + wave * 0.008 * animation_amount, 1.0 + wave * 0.014 * animation_amount)
			offset_delta.y = -wave * _base_region_h * 0.008 * animation_amount
		"tremble":
			offset_delta.x = sin(_anim_time * 17.0) * 1.4 * animation_amount
			offset_delta.y = sin(_anim_time * 23.0) * 0.8 * animation_amount
			scale_mul = Vector2(1.0 + sin(_anim_time * 19.0) * 0.004 * animation_amount, 1.0)
		"float":
			offset_delta.y = -wave * _base_region_h * 0.022 * animation_amount
			scale_mul = Vector2(1.0 + wave * 0.004 * animation_amount, 1.0 + wave * 0.006 * animation_amount)

	var drift := Vector2.ZERO
	if animation != "none":
		drift = _secondary.step(Vector2(0.,wave*.005),delta)
		offset_delta += drift * _base_region_h * animation_amount
	_sheet.sync(self,motion_profile,_anim_time,drift)
	offset = _base_offset + offset_delta

	if face_camera:
		# Масштаб анимации уходит в basis (x и y), pixel_size остаётся базовым.
		_apply_facing(scale_mul)
	else:
		pixel_size = _base_pixel_size * scale_mul.y


func _anim_wave() -> float:
	match animation:
		"tremble":
			return 0.0
		"float":
			return sin(_anim_time * 1.4)
		_:
			# Асимметричная волна дыхания: вдох ~42% цикла, выдох мягче и длиннее.
			var p := fposmod(_anim_time * 0.28, 1.0)
			if p < 0.42:
				return 0.5 - 0.5 * cos(PI * (p / 0.42))
			return 0.5 + 0.5 * cos(PI * pow((p - 0.42) / 0.58, 0.88))


## Поворот спрайта к активной камере с наклоном lean/pitch и масштабом анимации.
func _apply_facing(scale_mul: Vector2) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var roll := Basis(Vector3.BACK, deg_to_rad(lean_deg))
	var pitch := Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))
	var facing: Basis
	if native_billboard == BaseMaterial3D.BILLBOARD_ENABLED:
		facing = cam.global_transform.basis.orthonormalized()
	else:
		# Fixed Y: поворот только вокруг вертикали.
		var to_cam := cam.global_position - global_position
		var yaw := atan2(to_cam.x, to_cam.z)
		_secondary.track(to_cam,height,get_process_delta_time())
		facing = Basis(Vector3.UP, lerp_angle(yaw,_secondary.facing,.34))
	# Внешний масштаб (твины ходьбы/колен/катсцен) отделяем от нашего множителя анимации.
	var base := scale
	base.x /= maxf(_applied_scale_mul.x, 0.001)
	base.y /= maxf(_applied_scale_mul.y, 0.001)
	var sc := base * Vector3(scale_mul.x, scale_mul.y, 1.0)
	global_transform = Transform3D(facing * pitch * roll * Basis.from_scale(sc), global_position)
	_applied_scale_mul = scale_mul


func _update_route(delta: float) -> void:
	if _route == null or _route.curve == null:
		_route = get_node_or_null(route_path) as Path3D
		if _route == null or _route.curve == null:
			return
	var curve := _route.curve
	var length := curve.get_baked_length()
	if length <= 0.001:
		return
	if _route_snap:
		_route_snap = false
		_route_dist = clampf(route_start_offset, 0.0, length)
	else:
		_route_dist += _route_dir * route_speed * delta
	match route_mode:
		"loop":
			_route_dist = fposmod(_route_dist, length)
		"pingpong":
			if _route_dist > length:
				_route_dist = length - (_route_dist - length)
				_route_dir = -1.0
			elif _route_dist < 0.0:
				_route_dist = -_route_dist
				_route_dir = 1.0
			_route_dist = clampf(_route_dist, 0.0, length)
		"once":
			if _route_dist >= length:
				_route_dist = length
				_route_done = true
			_route_dist = clampf(_route_dist, 0.0, length)
	if _route_done:
		return
	global_position = _route.global_transform * curve.sample_baked(_route_dist, true)


func _billboard_from_int(v: int) -> BaseMaterial3D.BillboardMode:
	return [BaseMaterial3D.BILLBOARD_FIXED_Y, BaseMaterial3D.BILLBOARD_ENABLED, BaseMaterial3D.BILLBOARD_DISABLED][clampi(v, 0, 2)]


## В редакторе всегда нативный билборд (превью перед камерой вьюпорта),
## в рантайме при face_camera = true — ручной поворот с наклоном.
func _sync_billboard() -> void:
	if not is_inside_tree():
		return
	if Engine.is_editor_hint():
		billboard = _native_billboard
		return
	billboard = BaseMaterial3D.BILLBOARD_DISABLED if face_camera else _native_billboard


## Сменить эмоцию (ключ из expressions; none/неизвестно — базовая текстура).
func set_emotion(key: String) -> void:
	emotion = key


func get_emotion_keys() -> Array:
	var keys: Array = expressions.keys()
	keys.sort()
	return keys


func get_pose_names() -> Array:
	var names: Array = poses.keys()
	names.sort()
	return names


## Применить позу-пресет из poses (эмоция, анимация, наклон, рост).
func apply_pose(pose_name: String) -> void:
	if pose_name.is_empty() or not poses.has(pose_name):
		return
	var preset: Variant = poses[pose_name]
	if not (preset is Dictionary):
		return
	var d: Dictionary = preset
	if d.has("emotion"):
		emotion = str(d["emotion"])
	if d.has("animation"):
		animation = str(d["animation"])
	if d.has("animation_speed"):
		animation_speed = float(d["animation_speed"])
	if d.has("animation_amount"):
		animation_amount = float(d["animation_amount"])
	if d.has("lean_deg"):
		lean_deg = float(d["lean_deg"])
	if d.has("pitch_deg"):
		pitch_deg = float(d["pitch_deg"])
	if d.has("face_camera"):
		face_camera = bool(d["face_camera"])
	if d.has("height"):
		height = float(d["height"])
	_apply_look()


## Быстрая настройка постановки из ConfessionData (высота, анимация, эмоции, наклон).
## data — любой ресурс с полями silhouette_texture/expressions/height/animation* (duck typing).
func configure_from_data(data: Variant, feet: Vector3 = Vector3.INF) -> void:
	if data == null:
		return
	var tex: Variant = data.get("silhouette_texture")
	if tex is Texture2D:
		base_texture = tex
	var exprs: Variant = data.get("expressions")
	if exprs is Dictionary:
		expressions = exprs
	var h: Variant = data.get("height")
	if h != null and float(h) > 0.0:
		height = float(h)
	var anim: Variant = data.get("animation")
	if anim != null and not str(anim).is_empty():
		animation = str(anim)
	var spd: Variant = data.get("animation_speed")
	if spd != null:
		animation_speed = float(spd)
	var amt: Variant = data.get("animation_amount")
	if amt != null:
		animation_amount = float(amt)
	var fc: Variant = data.get("face_camera")
	if fc != null:
		face_camera = bool(fc)
	var ln: Variant = data.get("lean_deg")
	if ln != null:
		lean_deg = float(ln)
	var pt: Variant = data.get("pitch_deg")
	if pt != null:
		pitch_deg = float(pt)
	emotion = "none"
	if feet != Vector3.INF:
		global_position = feet
	_apply_look()


func _apply_look() -> void:
	if not is_inside_tree():
		return
	var tex: Texture2D = _pick_texture()
	if tex == null:
		return
	var authored_texture := tex
	if not Engine.is_editor_hint() and base_texture and base_texture.resource_path.begins_with("res://assets/characters/parishioners/"):
		tex = preload("res://scenes/characters/parish_cast.gd").bind_card(self,tex)
	if texture != tex:
		texture = tex
	if height > 0.0 and pin_pose_canvas and base_texture != null and tex == authored_texture:
		if _last_base_texture != base_texture:
			_last_base_texture = base_texture
			_last_base_bounds = base_texture.get_image().get_used_rect()
		var base := _last_base_bounds
		var h := float(maxi(base.size.y, 1))
		var shown := mini(tex.get_height(), base.position.y + roundi(h * visible_part))
		var foot_line := base.end.y if is_equal_approx(visible_part, 1.0) else shown
		region_enabled = true
		region_rect = Rect2(0, 0, tex.get_width(), shown)
		pixel_size = height / h
		offset = Vector2(tex.get_width() * 0.5 - base.get_center().x, foot_line - shown * 0.5)
		centered = true
	elif height > 0.0:
		var img: Image = tex.get_image()
		if img != null:
			var rect := img.get_used_rect()
			if rect.size.y > 0:
				var full_h := float(rect.size.y)
				var shown_h := maxf(roundf(full_h * clampf(visible_part, 0.1, 1.0)), 1.0)
				region_enabled = true
				region_rect = Rect2(rect.position, Vector2(rect.size.x, shown_h))
				# Масштаб всегда считается по полной высоте силуэта, чтобы
				# «сидящий» (visible_part < 1) не менял рост относительно стоящего.
				pixel_size = height / full_h
				offset = Vector2(0, shown_h * 0.5)
				centered = true
	_base_pixel_size = pixel_size
	_base_offset = offset
	_base_region_h = maxf(region_rect.size.y, 1.0) if region_enabled else float(maxi(tex.get_height(), 1))


func _pick_texture() -> Texture2D:
	if not emotion.is_empty() and emotion != "none" and expressions.has(emotion):
		var t: Variant = expressions[emotion]
		if t is Texture2D:
			return t
	if base_texture != null:
		return base_texture
	return texture
