extends Node3D

## Первое лицо холодного старта: корпус и ноги Superhero_Male, руки WRAD
## и анимации Universal Animation Library (UAL1, Quaternius, CC0).
##
## Узел висит на ColdStartCamera. Внутри — корень тела (top_level, чтобы не
## наследовать наклон камеры) с моделью героя; каждый кадр тело ставится так,
## чтобы его глаза совпали с камерой, а взгляд по горизонтали — с yaw камеры.
## Анимации (Idle / Walk / Push / Pistol_Reload ...) гоняет UalRigDriver,
## который переносит позы UAL-скелета на скелет героя.
##
## Режимы:
##   PRONE   — герой на снегу, опираясь руками: готовая анимация UAL
##             Fixing_Kneeling (зацикленный отрезок «на колене, руки на
##             снегу»), камера у головы смотрит вниз; подъём — продолжение
##             той же анимации (он выпрямляется в полный рост);
##   INSPECT — поднимает руки и смотрит на них: тело выныривает снизу, руки
##             с кольцом перед лицом (Pistol_Reload), пар изо рта;
##   WALK    — идёт по следам к храму (Walk), тело следует за камерой;
##   PUSH    — упирается двумя руками в дверь (Push), ладони на полотне.
##
## API для cold_start_cutscene.gd:
##   show_prone(), rise_from_prone(), hide_hands(dur),
##   show_inspect(), start_walk(), stop_walk(), show_push(), hide_push(dur),
##   set_tremble(k)

enum Mode { HIDDEN, PRONE, INSPECT, WALK, PUSH }

const AIR_MESHES := preload("res://scenes/environment/atmosphere_reset/air_meshes.gd")

const HERO_SCENE := "res://assets/models/hero/Superhero_Male_FirstPerson.gltf"
const UalRigDriver := preload("res://scenes/characters/ual_rig_driver.gd")
const WradScene := preload("res://scenes/characters/wrad/wrad_arms.tscn")
const BodyCutout := preload("res://scenes/characters/wrad/intro_body_cutout.gd")

const ANIM_PRONE := "Fixing_Kneeling"
const ANIM_RISE := "Fixing_Kneeling"
const ANIM_INSPECT := "Pistol_Reload"
const ANIM_WALK := "Walk"
const ANIM_PUSH := "Push"
const ANIM_IDLE := "Idle"

const SLIDE_HIDDEN := 0.55
const PUSH_START_DELAY := 0.30
## Отрезок Fixing_Kneeling «на колене, руки на снегу» (зацикливается).
const PRONE_T0 := 1.30
const PRONE_T1 := 4.10
const PRONE_SPEED := 0.9
## Отрезок Fixing_Kneeling «выпрямляется в полный рост».
const RISE_T0 := 4.10
const RISE_T1 := 5.20
const RISE_SPEED := 0.8
## Фаза Pistol_Reload, где обе кисти подняты перед лицом (кольцо видно).
const INSPECT_LOOP_T0 := 0.85
const INSPECT_LOOP_T1 := 1.60
const INSPECT_SPEED := 0.8
## Сдвиги тела относительно камеры (x вправо, y вверх, z назад-вперёд:
## отрицательный z — тело ближе к цели), подобранные под кадр первого лица.
const INSPECT_SHIFT := Vector3(-0.10, 0.0, -0.12)
const INSPECT_YAW_DEG := 8.0
const PUSH_SHIFT := Vector3(0.0, -0.12, -0.22)
## Положение камеры относительно кости Head в системе координат тела
## (x — влево, y — вверх, z — вперёд). Камера вынесена вперёд перед лицом,
## чтобы руки оказывались на комфортном для первого лица расстоянии.
const EYE_DEFAULT := Vector3(0.0, 0.05, 0.11)
const EYE_PRONE := Vector3(0.0, 0.05, 0.11)
var _eye_offset := EYE_DEFAULT
var _body_shift := Vector3(0.0, 0.0, 0.0)
var _body_yaw := 0.0
var _third := false
var _third_yaw := 0.0
var _third_dist := 1.9

var _body_root: Node3D
var _hero: Node3D
var _skel: Skeleton3D
var _driver: Node
var _wrad: Node3D
var _wrad_ring: MeshInstance3D
var _head_idx: int = -1
var _breath: CPUParticles3D
var _hand_light: OmniLight3D
var _tremble: float = 1.0
var _t: float = 0.0
var _tween: Tween
var _mode: int = Mode.HIDDEN
var _body_shown: bool = false
var _slide: float = 0.0
var _pending_anim: String = ANIM_PUSH


func _ready() -> void:
	process_priority = 10
	_build()


func _build() -> void:
	_body_root = Node3D.new()
	_body_root.name = "HeroBodyRoot"
	_body_root.top_level = true
	_body_root.visible = false
	add_child(_body_root)

	var packed := load(HERO_SCENE) as PackedScene
	if packed:
		_hero = packed.instantiate() as Node3D
		_hero.name = "HeroModel"
		_body_root.add_child(_hero)
		_skel = _hero.find_child("Skeleton3D", true, false) as Skeleton3D
		if _skel:
			_head_idx = _skel.find_bone("Head")
			for mi in _hero.find_children("*", "MeshInstance3D", true, false):
				(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_driver = UalRigDriver.new()
			_driver.name = "UalRigDriver"
			add_child(_driver)
			_driver.setup(_skel)
			# голова в первом лице не видна (камера перед лицом), но при взгляде
			# вниз она перекрывала бы обзор — схлопываем кость Head
			if _head_idx >= 0:
				_skel.set_bone_pose_scale(_head_idx, Vector3(0.001, 0.001, 0.001))
			_replace_arm_surfaces()
			_attach_ring()

	# тусклый холодный свет у камеры, чтобы руки/тело читались в темноте
	_hand_light = OmniLight3D.new()
	_hand_light.name = "HandLight"
	_hand_light.position = Vector3(0.0, 0.18, -0.05)
	_hand_light.light_color = Color(0.72, 0.80, 1.0)
	_hand_light.light_energy = 0.85
	_hand_light.omni_range = 2.4
	_hand_light.omni_attenuation = 1.0
	_hand_light.shadow_enabled = false
	_hand_light.visible = false
	add_child(_hand_light)

	_breath = _build_breath()
	add_child(_breath)


func _replace_arm_surfaces() -> void:
	var replacement := WradScene.instantiate()
	_body_root.add_child(replacement)
	if not replacement.is_bound():
		replacement.queue_free()
		return
	for node in _hero.find_children("*", "MeshInstance3D", true, false):
		var body := node as MeshInstance3D
		if body.skin and body.mesh and body.mesh.get_aabb().size.x > 1.0:
			var trimmed := BodyCutout.without_arms(body, _skel)
			if trimmed:
				body.mesh = trimmed
				_wrad = replacement
				_wrad.set_sleeve_tint(Color("#44434b"))
				_wrad.show_side(&"r", true)
				_wrad.show_side(&"l", true)
				return
	replacement.queue_free()


## Подлинное сюжетное кольцо; крепление приводится к метрам WRAD, чтобы
## исходный торус не уменьшился вместе с масштабом импортной модели.
func _attach_ring() -> void:
	if _skel == null or _skel.find_bone("ring_01_r") < 0:
		return
	var torus := TorusMesh.new()
	torus.inner_radius = 0.0105
	torus.outer_radius = 0.0145
	torus.rings = 16
	torus.ring_segments = 8
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.90, 0.74, 0.34)
	mat.metallic = 0.85
	mat.roughness = 0.28
	mat.emission_enabled = true
	mat.emission = Color(0.36, 0.27, 0.09)
	mat.emission_energy_multiplier = 0.6
	torus.material = mat
	var mi := MeshInstance3D.new()
	mi.name = "WeddingRing"
	mi.mesh = torus
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if is_instance_valid(_wrad):
		_wrad_ring = mi
		_wrad.add_child(mi)
		mi.top_level = true
		mi.hide()
	else:
		var ba := BoneAttachment3D.new()
		ba.name = "RingAttachment"
		ba.bone_name = "ring_01_r"
		_skel.add_child(ba)
		ba.add_child(mi)
		mi.position = Vector3(0.0, 0.016, 0.0)


func _follow_wrad() -> void:
	if not is_instance_valid(_wrad):
		return
	_wrad.retarget_world(_skel)
	if is_instance_valid(_wrad_ring):
		var finger: Transform3D = _wrad.bone_world(&"finger_ring1.r")
		_wrad_ring.global_transform = finger.translated_local(Vector3(-.004, .014, 0.))
		_wrad_ring.show()


func _build_breath() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = "BreathPuffs"
	p.position = Vector3(0.02, -0.22, -0.30)
	p.amount = 8
	p.lifetime = 1.1
	p.randomness = 0.4
	p.local_coords = false
	p.direction = Vector3(0.04, 0.85, -0.52)
	p.spread = 14.0
	p.initial_velocity_min = 0.16
	p.initial_velocity_max = 0.30
	p.gravity = Vector3(0.0, 0.06, 0.0)
	p.scale_amount_min = 0.045
	p.scale_amount_max = 0.095
	p.mesh = AIR_MESHES.puff(Color(.78, .80, .86), .38, .029)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.22, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.75), Color(1, 1, 1, 0.0)])
	p.color_ramp = ramp
	p.emitting = false
	return p


func _set_body_shown(shown: bool) -> void:
	_body_shown = shown
	_body_root.visible = shown
	_hand_light.visible = shown


## На снегу, опираясь руками: готовая анимация Fixing_Kneeling (отрезок «на
## колене, руки на снегу» по кругу), камера у головы смотрит вниз.
func show_prone() -> void:
	_mode = Mode.PRONE
	_kill_tween()
	_eye_offset = EYE_PRONE
	_slide = 0.0
	_body_shift = Vector3.ZERO
	_body_yaw = 0.0
	_set_body_shown(true)
	_breath.position = Vector3(0.03, -0.34, -0.46)
	_breath.emitting = true
	if _driver:
		_driver.play_segment(ANIM_PRONE, PRONE_T0, PRONE_T1, PRONE_SPEED, true)


## Подъём: продолжение той же Fixing_Kneeling — он выпрямляется в полный рост
## (готовая анимация, без правок позы).
func rise_from_prone() -> void:
	if _mode != Mode.PRONE:
		return
	_kill_tween()
	if _driver:
		_driver.play_segment(ANIM_RISE, RISE_T0, RISE_T1, RISE_SPEED, false)


## Встал: готовая Idle (дыхание), тело остаётся привязанным к камере.
func stand_idle() -> void:
	_mode = Mode.HIDDEN
	_kill_tween()
	if _driver:
		_driver.play(ANIM_IDLE, 1.0)


## Смотрит на руки: тело поднимается из-под низа кадра, руки с кольцом перед лицом.
func show_inspect() -> void:
	_mode = Mode.INSPECT
	_kill_tween()
	_eye_offset = EYE_DEFAULT
	_set_body_shown(true)
	_slide = SLIDE_HIDDEN
	_body_shift = INSPECT_SHIFT
	_body_yaw = deg_to_rad(INSPECT_YAW_DEG)
	if _driver:
		_driver.play_segment(ANIM_INSPECT, INSPECT_LOOP_T0, INSPECT_LOOP_T1, INSPECT_SPEED, true)
	_breath.position = Vector3(0.02, -0.22, -0.30)
	_breath.emitting = true
	_tween = create_tween()
	_tween.tween_property(self, "_slide", 0.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func hide_hands(duration: float = 0.45) -> void:
	_mode = Mode.HIDDEN
	_kill_tween()
	_breath.emitting = false
	if _body_shown:
		_slide_out(duration)


## Идёт к храму: тело шагает вслед за камерой.
func start_walk() -> void:
	_mode = Mode.WALK
	_kill_tween()
	_eye_offset = EYE_DEFAULT
	_slide = 0.0
	_body_shift = Vector3.ZERO
	_body_yaw = 0.0
	_set_body_shown(true)
	_breath.emitting = false
	_play(ANIM_WALK, 1.55)


func stop_walk() -> void:
	if _mode == Mode.WALK:
		_play(ANIM_IDLE, 1.0)


## Толчок двери: обе ладони выносятся вперёд (Push), касание синхронно со скрипом.
func show_push() -> void:
	_mode = Mode.PUSH
	_kill_tween()
	_breath.emitting = false
	_eye_offset = EYE_DEFAULT
	_slide = 0.0
	_body_shift = PUSH_SHIFT
	_body_yaw = 0.0
	_set_body_shown(true)
	_pending_anim = ANIM_PUSH
	if _driver:
		_driver.stop()
		_driver.play(ANIM_PUSH, 1.0, 0.0, true)
	_tween = create_tween()
	_tween.tween_interval(PUSH_START_DELAY)
	_tween.tween_callback(_resume_push_anim)


func _resume_push_anim() -> void:
	if _mode != Mode.PUSH or _driver == null:
		return
	_driver.play(ANIM_PUSH, 1.0, 0.0, false)


func hide_push(duration: float = 0.5) -> void:
	_mode = Mode.HIDDEN
	_kill_tween()
	if _body_shown:
		_slide_out(duration)


func _slide_out(duration: float) -> void:
	_tween = create_tween()
	_tween.tween_property(self, "_slide", SLIDE_HIDDEN, maxf(duration, 0.01)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_tween.tween_callback(_hide_now)


func _hide_now() -> void:
	if _mode == Mode.HIDDEN:
		_set_body_shown(false)
		_slide = 0.0


func set_tremble(amount: float) -> void:
	_tremble = amount


func _play(anim_name: String, speed: float = 1.0) -> void:
	if _driver:
		_driver.play(anim_name, speed)


func _kill_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null


# ---------------------------------------------------------------- отладка

## Отладка: показать тело в произвольной UAL-анимации, замороженной на time.
func debug_ual(anim_name: String, time: float, slide: float = 0.0, speed: float = 1.0, mirror: bool = false) -> String:
	_third = false
	_mode = Mode.PUSH
	_kill_tween()
	_eye_offset = EYE_DEFAULT
	_breath.emitting = false
	_slide = slide
	_set_body_shown(true)
	if _driver == null:
		return "no driver"
	if not _driver.has_anim(anim_name):
		return "no ual anim '%s'" % anim_name
	var ok: bool = _driver.play(anim_name, speed, time, true, mirror)
	return "ok=%s %s t=%.2f len=%.2f mirror=%s" % [str(ok), anim_name, time, _driver.anim_length(anim_name), str(mirror)]


func debug_eye(x: float, y: float, z: float) -> String:
	_third = false
	_eye_offset = Vector3(x, y, z)
	return "eye=(%.2f,%.2f,%.2f)" % [x, y, z]


func debug_third(anim_name: String, time: float, mirror: bool = false, yaw_deg: float = 0.0, dist: float = 1.9) -> String:
	_third = true
	_third_yaw = yaw_deg
	_third_dist = dist
	_mode = Mode.PUSH
	_kill_tween()
	_breath.emitting = false
	_slide = 0.0
	_set_body_shown(true)
	if _driver == null:
		return "no driver"
	if not _driver.has_anim(anim_name):
		return "no anim"
	var ok: bool = _driver.play(anim_name, 1.0, time, true, mirror)
	return "third ok=%s %s t=%.2f" % [str(ok), anim_name, time]


func debug_shift(x: float, y: float, z: float, yaw_deg: float = 0.0) -> String:
	_third = false
	_body_shift = Vector3(x, y, z)
	_body_yaw = deg_to_rad(yaw_deg)
	return "shift=(%.2f,%.2f,%.2f) yaw=%.1f" % [x, y, z, yaw_deg]


func debug_parts() -> String:
	if _hero == null:
		return "no hero"
	var out := ""
	for mi in _hero.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var p := m.get_parent()
		out += "%s[parent=%s skin=%s] " % [m.name, p.name if p else "-", str(m.skin != null)]
	return out


func debug_loop(anim_name: String, speed: float = 1.0) -> String:
	_mode = Mode.PUSH
	_kill_tween()
	_slide = 0.0
	_set_body_shown(true)
	if _driver == null:
		return "no driver"
	var ok: bool = _driver.play(anim_name, speed)
	return "ok=%s %s" % [str(ok), anim_name]


func debug_dump() -> String:
	var s := "hero=%s skel=%s driver=%s" % [str(_hero != null), str(_skel != null), str(_driver != null)]
	if _driver:
		s += " | anims: %s" % str(_driver._ual_anim.get_animation_list())
	return s


## Отладка: список костей скелета героя (имя, родитель, rest-позиция).
func debug_bones() -> String:
	if _skel == null:
		return "no skel"
	var out := ""
	for i in _skel.get_bone_count():
		var p := _skel.get_bone_parent(i)
		var gp: Vector3 = _skel.get_bone_global_rest(i).origin
		out += "%d:%s<%s (%.3f,%.3f,%.3f); " % [i, _skel.get_bone_name(i), _skel.get_bone_name(p) if p >= 0 else "-", gp.x, gp.y, gp.z]
	return out


## Отладка: сравнить позы UAL-скелета и скелета героя (в их собственных
## пространствах скелетов): позиции ключевых костей.
func debug_rig() -> String:
	if _driver == null or _skel == null:
		return "no driver"
	var us: Skeleton3D = _driver._ual_skel
	var out := ""
	for bn in ["upperarm_r", "lowerarm_r", "hand_r", "Head"]:
		var ci := _skel.find_bone(bn)
		var ui := us.find_bone(bn)
		var cp: Vector3 = _skel.get_bone_global_pose(ci).origin
		var cr: Vector3 = _skel.get_bone_global_rest(ci).origin
		var up: Vector3 = us.get_bone_global_pose(ui).origin
		var ur: Vector3 = us.get_bone_global_rest(ui).origin
		out += "%s: char pose=(%.2f,%.2f,%.2f) rest=(%.2f,%.2f,%.2f) | ual pose=(%.2f,%.2f,%.2f) rest=(%.2f,%.2f,%.2f) || " % [bn, cp.x, cp.y, cp.z, cr.x, cr.y, cr.z, up.x, up.y, up.z, ur.x, ur.y, ur.z]
	return out


## Отладка: мировые позиции ключевых костей и камеры (проверка контакта со
## снегом: y руки/ног должны быть на уровне земли).
func debug_world() -> String:
	var cam := get_parent() as Camera3D
	if cam == null or _skel == null:
		return "no cam/skel"
	var out := "cam=(%.3f,%.3f,%.3f) " % [cam.global_position.x, cam.global_position.y, cam.global_position.z]
	for bn in ["hand_r", "middle_02_r", "hand_l", "foot_l", "foot_r", "ball_l", "Head", "pelvis", "spine_03"]:
		var bi := _skel.find_bone(bn)
		if bi < 0:
			continue
		var w: Vector3 = _skel.global_transform * _skel.get_bone_global_pose(bi).origin
		out += "%s=(%.3f,%.3f,%.3f) " % [bn, w.x, w.y, w.z]
	return out


## Отладка: позиции кистей и головы в системе координат камеры
## (x вправо, y вверх, z назад; камера смотрит в -Z).
func debug_cam_pos() -> String:
	var cam := get_parent() as Camera3D
	if cam == null or _skel == null:
		return "no cam/skel"
	var inv := cam.global_transform.affine_inverse()
	var out := ""
	for bn in ["hand_r", "hand_l", "f_middle_03_r", "f_middle_03_l", "Head", "pelvis"]:
		var bi := _skel.find_bone(bn)
		if bi < 0:
			continue
		var w: Vector3 = _skel.global_transform * _skel.get_bone_global_pose(bi).origin
		var p: Vector3 = inv * w
		out += "%s=(%.2f,%.2f,%.2f) " % [bn, p.x, p.y, p.z]
	return out


## Отладка: прогон UAL-анимации с шагом step (позиции кистей в системе камеры).
func debug_scan(anim_name: String, step: float = 0.25) -> String:
	if _driver == null or _skel == null:
		return "no driver"
	if not _driver.has_anim(anim_name):
		return "no anim"
	var cam := get_parent() as Camera3D
	_mode = Mode.PUSH
	_kill_tween()
	_slide = 0.0
	_set_body_shown(true)
	var hr := _skel.find_bone("hand_r")
	var hl := _skel.find_bone("hand_l")
	var len: float = _driver.anim_length(anim_name)
	var out := ""
	var t := 0.0
	while t <= len + 0.001:
		_driver.play(anim_name, 1.0, t, true)
		_update_body()
		var inv := cam.global_transform.affine_inverse()
		var pr: Vector3 = inv * (_skel.global_transform * _skel.get_bone_global_pose(hr).origin)
		var pl: Vector3 = inv * (_skel.global_transform * _skel.get_bone_global_pose(hl).origin)
		out += "%.2f|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f;" % [t, pr.x, pr.y, pr.z, pl.x, pl.y, pl.z]
		t += step
	_driver.stop()
	_set_body_shown(false)
	return out


# ---------------------------------------------------------------- кадр

func _process(delta: float) -> void:
	_t += delta
	if _body_root == null or _skel == null:
		return
	if not _body_root.visible:
		return
	if _third:
		_update_body_third()
	else:
		_update_body()
	_follow_wrad()


## Отладка: тело стоит перед камерой (вид со стороны), чтобы оценить позу.
func _update_body_third() -> void:
	var cam := get_parent() as Camera3D
	if cam == null:
		return
	var fwd := -cam.global_basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		fwd = Vector3(0, 0, -1)
	fwd = fwd.normalized()
	var pos := cam.global_position + fwd * _third_dist
	pos.y = cam.global_position.y - 1.40
	_body_root.global_position = pos
	_body_root.global_rotation = Vector3(0.0, cam.global_rotation.y + PI + deg_to_rad(_third_yaw), 0.0)


## Ставит тело так, чтобы глаза героя совпали с камерой, а сам он смотрел
## туда же по горизонтали. Вызывается после того, как драйвер обновил позы.
func _update_body() -> void:
	var cam := get_parent() as Camera3D
	if cam == null or _head_idx < 0:
		return
	var yaw := cam.global_rotation.y
	var shake := Vector3(
		sin(_t * 37.0) * 0.0025 * _tremble,
		0.0,
		sin(_t * 41.0) * 0.0035 * _tremble
	)
	_body_root.global_rotation = Vector3(shake.x, yaw + PI + _body_yaw + shake.z, 0.0)
	var head_world: Vector3 = _skel.global_transform * _skel.get_bone_global_pose(_head_idx).origin
	var eye_world: Vector3 = head_world + _body_root.global_basis * _eye_offset
	var target: Vector3 = cam.global_position + cam.global_basis * _body_shift + Vector3(0.0, -_slide, 0.0)
	_body_root.global_position += target - eye_world
