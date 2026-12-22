extends Node

## Драйвер скелета героя анимациями Universal Animation Library (UAL1, Quaternius, CC0).
##
## UAL — это полноценный человеческий скелет (65 костей, Unreal-имена) и набор
## базовых анимаций (Idle, Walk, Push, Crouch, Pistol_Reload и т.д.). Модель
## героя (Universal Base Characters) имеет тот же набор костей, но slightly
## другую rest-позу, поэтому позы переносятся «по глобальному приращению»:
##   delta(t)      = G_ual(t) * inv(G_ual_rest)
##   G_target(t)   = delta(t) * G_char_rest
##   local_target  = inv(G_parent_target) * G_target
## Смещения костей (pelvis в приседаниях и т.п.) переносятся как дельта
## локальной позиции относительно rest.
##
## Узел держит скрытый инстанс UAL-рига, сам двигает его AnimationPlayer
## (manual callback) и каждый кадр выставляет позы костей целевого скелета.

const UAL_SCENE := "res://assets/models/ual/ual_anims.glb"
const LOOP_ANIMS := [
	"Idle", "Idle_Talking", "Idle_Torch", "Crouch_Fwd", "Crouch_Idle", "Walk", "Walk_Formal",
	"Jog_Fwd", "Sprint", "Push", "Sitting_Idle", "Sitting_Talking", "Pistol_Idle",
	"Spell_Simple_Idle", "Swim_Fwd", "Swim_Idle", "Sword_Idle", "Driving", "Jump", "Dance",
]

var _ual_skel: Skeleton3D
var _ual_anim: AnimationPlayer
var _tgt: Skeleton3D
var _entries: Array = []      # [{t, s, ref, parent, tpos, spos}]
var _ready_ok := false
var _active := false
var _playing := ""
var _time_scale := 1.0
var _segments: Dictionary = {}   # ключ -> имя анимации-сегмента в UAL-плеере
var _mirrors: Dictionary = {}    # имя анимации -> зеркальная копия (левая/правая)


func setup(target_skeleton: Skeleton3D) -> bool:
	_tgt = target_skeleton
	if _tgt == null:
		return false
	var packed := load(UAL_SCENE) as PackedScene
	if packed == null:
		push_warning("UalRigDriver: не загрузился %s" % UAL_SCENE)
		return false
	var ual_root := packed.instantiate()
	ual_root.name = "UalRig"
	ual_root.visible = false
	add_child(ual_root)
	_ual_skel = ual_root.find_child("Skeleton3D", true, false) as Skeleton3D
	_ual_anim = ual_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _ual_skel == null or _ual_anim == null:
		push_warning("UalRigDriver: в UAL-сцене нет Skeleton3D/AnimationPlayer")
		return false
	_ual_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for n in _ual_anim.get_animation_list():
		if _ual_anim.has_animation(n):
			var a := _ual_anim.get_animation(n)
			if a:
				a.loop_mode = Animation.LOOP_LINEAR if (String(n) in LOOP_ANIMS) else Animation.LOOP_NONE
	_build_entries()
	_ready_ok = _entries.size() > 0
	return _ready_ok


func _build_entries() -> void:
	_entries.clear()
	var order: Array = []
	for ti in _tgt.get_bone_count():
		var nm: String = _tgt.get_bone_name(ti)
		var si: int = _ual_skel.find_bone(nm)
		if si >= 0:
			order.append(ti)
	order.sort_custom(func(a, b): return _depth(a) < _depth(b))
	for ti in order:
		var nm: String = _tgt.get_bone_name(ti)
		var si: int = _ual_skel.find_bone(nm)
		_entries.append({
			"t": ti,
			"s": si,
			"ref": _tgt.get_bone_global_rest(ti).basis.orthonormalized().get_rotation_quaternion(),
			"parent": _tgt.get_bone_parent(ti),
			"tpos": _tgt.get_bone_rest(ti).origin,
			"spos": _ual_skel.get_bone_rest(si).origin,
		})


func _depth(bone: int) -> int:
	var d := 0
	var p := _tgt.get_bone_parent(bone)
	while p >= 0:
		d += 1
		p = _tgt.get_bone_parent(p)
	return d


func has_anim(anim_name: String) -> bool:
	return _ual_anim != null and _ual_anim.has_animation(anim_name)


func anim_length(anim_name: String) -> float:
	if not has_anim(anim_name):
		return 0.0
	return _ual_anim.get_animation(anim_name).length


func play(anim_name: String, speed: float = 1.0, start_time: float = 0.0, paused: bool = false, mirror: bool = false) -> bool:
	if not _ready_ok or not has_anim(anim_name):
		return false
	var use_name := anim_name
	if mirror:
		use_name = _get_mirrored(anim_name)
		if use_name == "":
			use_name = anim_name
	_active = true
	_playing = anim_name
	_time_scale = speed
	_ual_anim.speed_scale = speed
	_ual_anim.play(use_name)
	_ual_anim.seek(start_time, true)
	if paused:
		_ual_anim.pause()
	apply()
	return true


## Зеркальная копия анимации: левые и правые кости меняются местами, повороты
## и позиции отражаются относительно плоскости YZ (x -> -x). Нужна, чтобы
## правой рукой делать то, что в библиотеке делает левая (например, поднять
## правую кисть с кольцом перед лицом).
func _get_mirrored(anim_name: String) -> String:
	if _mirrors.has(anim_name):
		return _mirrors[anim_name]
	var src: Animation = _ual_anim.get_animation(anim_name)
	if src == null:
		return ""
	var mname := "mir_" + String(anim_name)
	var m := Animation.new()
	m.length = src.length
	m.loop_mode = src.loop_mode
	for ti in src.get_track_count():
		var path := src.track_get_path(ti)
		var bone := String(path.get_concatenated_subnames())
		var new_bone := bone
		if bone.ends_with("_l"):
			new_bone = bone.substr(0, bone.length() - 2) + "_r"
		elif bone.ends_with("_r"):
			new_bone = bone.substr(0, bone.length() - 2) + "_l"
		var new_path := path.get_concatenated_names() + ":" + new_bone
		var ttype := src.track_get_type(ti)
		var nt := m.add_track(ttype)
		m.track_set_path(nt, NodePath(new_path))
		m.track_set_interpolation_type(nt, src.track_get_interpolation_type(ti))
		for k in src.track_get_key_count(ti):
			var t := src.track_get_key_time(ti, k)
			var v: Variant = src.track_get_key_value(ti, k)
			if ttype == Animation.TYPE_ROTATION_3D and v is Quaternion:
				var q: Quaternion = v
				v = Quaternion(q.x, -q.y, -q.z, q.w)
			elif ttype == Animation.TYPE_POSITION_3D and v is Vector3:
				var p: Vector3 = v
				v = Vector3(-p.x, p.y, p.z)
			m.track_insert_key(nt, t, v)
	if _ual_anim.has_animation(mname):
		_ual_anim.remove_animation(mname)
	var lib: AnimationLibrary = _ual_anim.get_animation_library("")
	if lib:
		lib.add_animation(mname, m)
	_mirrors[anim_name] = mname
	return mname


## Проиграть отрезок [t0, t1] анимации как отдельную (зацикленную) анимацию.
## Нужно, чтобы держать в кадре только удачную фазу движения (например,
## Pistol_Reload, где обе руки подняты перед лицом).
func play_segment(anim_name: String, t0: float, t1: float, speed: float = 1.0, loop: bool = true, start_time: float = 0.0, paused: bool = false) -> bool:
	if not _ready_ok or not has_anim(anim_name):
		return false
	var key := "%s_%d_%d" % [anim_name, int(round(t0 * 100.0)), int(round(t1 * 100.0))]
	var seg_name: String = _segments.get(key, "")
	if seg_name == "" or not _ual_anim.has_animation(seg_name):
		seg_name = _build_segment(anim_name, t0, t1, loop, key)
		if seg_name == "":
			return false
		_segments[key] = seg_name
	return play(seg_name, speed, start_time, paused)


func _build_segment(anim_name: String, t0: float, t1: float, loop: bool, key: String) -> String:
	var src: Animation = _ual_anim.get_animation(anim_name)
	if src == null:
		return ""
	var seg := Animation.new()
	seg.length = maxf(t1 - t0, 0.05)
	seg.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
	for ti in src.get_track_count():
		var path := src.track_get_path(ti)
		var ttype := src.track_get_type(ti)
		var nt := seg.add_track(ttype)
		seg.track_set_path(nt, path)
		seg.track_set_interpolation_type(nt, src.track_get_interpolation_type(ti))
		if src.track_get_key_count(ti) == 0:
			continue
		var v0: Variant = _interp_track(src, ti, t0)
		seg.track_insert_key(nt, 0.0, v0)
		for k in src.track_get_key_count(ti):
			var kt := src.track_get_key_time(ti, k)
			if kt > t0 + 0.0005 and kt < t1 - 0.0005:
				seg.track_insert_key(nt, kt - t0, src.track_get_key_value(ti, k))
		var v1: Variant = _interp_track(src, ti, t1)
		seg.track_insert_key(nt, seg.length, v1)
	var lib: AnimationLibrary = _ual_anim.get_animation_library("")
	var new_name := "seg_" + key
	if _ual_anim.has_animation(new_name):
		_ual_anim.remove_animation(new_name)
	if lib:
		lib.add_animation(new_name, seg)
	else:
		var nl := AnimationLibrary.new()
		nl.add_animation(new_name, seg)
		_ual_anim.add_animation_library("", nl)
	return new_name


## Значение дорожки анимации в момент t (своя интерполяция: value_track_interpolate
## не умеет rotation_3d/position_3d).
func _interp_track(src: Animation, ti: int, t: float) -> Variant:
	var n := src.track_get_key_count(ti)
	if n == 0:
		return null
	if t <= src.track_get_key_time(ti, 0):
		return src.track_get_key_value(ti, 0)
	if t >= src.track_get_key_time(ti, n - 1):
		return src.track_get_key_value(ti, n - 1)
	var k := 0
	while k < n - 1 and src.track_get_key_time(ti, k + 1) <= t:
		k += 1
	var ta := src.track_get_key_time(ti, k)
	var tb := src.track_get_key_time(ti, k + 1)
	var f := 0.0 if tb <= ta else (t - ta) / (tb - ta)
	var va: Variant = src.track_get_key_value(ti, k)
	var vb: Variant = src.track_get_key_value(ti, k + 1)
	match src.track_get_type(ti):
		Animation.TYPE_ROTATION_3D:
			return (va as Quaternion).slerp(vb as Quaternion, f)
		Animation.TYPE_POSITION_3D, Animation.TYPE_SCALE_3D:
			return (va as Vector3).lerp(vb as Vector3, f)
		_:
			if va is float:
				return lerpf(float(va), float(vb), f)
			return va


func stop() -> void:
	_active = false
	_playing = ""
	if _ual_anim:
		_ual_anim.stop()


func current_anim() -> String:
	return _playing



func _process(delta: float) -> void:
	if not _active or not _ready_ok:
		return
	if _ual_anim.is_playing():
		_ual_anim.advance(delta)
	apply()


## Переносит текущие локальные позы UAL-скелета на целевой скелет.
func apply() -> void:
	if not _ready_ok:
		return
	var targets := {}
	for e in _entries:
		var si: int = e["s"]
		var ti: int = e["t"]
		var now_q: Quaternion = _ual_skel.get_bone_global_pose(si).basis.orthonormalized().get_rotation_quaternion()
		var rest_q: Quaternion = _ual_skel.get_bone_global_rest(si).basis.orthonormalized().get_rotation_quaternion()
		var target_q: Quaternion = now_q * rest_q.inverse() * (e["ref"] as Quaternion)
		targets[ti] = target_q
		var par: int = e["parent"]
		var parent_q: Quaternion
		if par >= 0 and targets.has(par):
			parent_q = targets[par]
		elif par >= 0:
			parent_q = _tgt.get_bone_global_rest(par).basis.orthonormalized().get_rotation_quaternion()
		else:
			parent_q = Quaternion.IDENTITY
		_tgt.set_bone_pose_rotation(ti, (parent_q.inverse() * target_q).normalized())
		var spos: Vector3 = _ual_skel.get_bone_pose_position(si)
		var dpos: Vector3 = spos - (e["spos"] as Vector3)
		_tgt.set_bone_pose_position(ti, (e["tpos"] as Vector3) + dpos)
