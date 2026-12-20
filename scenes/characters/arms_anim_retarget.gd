extends Node

## Ретаргет анимаций Universal Animation Library (UAL1, Quaternius, CC0) на
## скелет PSX-рук (arms_rig.glb).
##
## Оба рига в rest-позе T-позы (руки в стороны), в одной системе координат
## (X — влево, Y — вверх, Z — вперёд), кость направлена по локальной оси Y.
## Поэтому перенос делается «по глобальному приращению»:
##   delta(t)      = G_ual(t) * inv(G_ual_rest)
##   G_psx_target  = delta(t) * G_ref
##   local_psx     = inv(G_parent_target) * G_psx_target
## где G_ref для плеча/предплечья/кисти — каноническая T-поза (в rest PSX
## руки опущены в A-позу), а для пальцев — их собственный rest.
##
## Узел держит скрытый инстанс UAL-рига, сам двигает его AnimationPlayer
## (manual callback) и каждый кадр выставляет позы костей PSX-скелета.
## Пока ретаргет активен, собственный AnimationPlayer PSX-рук должен быть
## остановлен, иначе он перезапишет позы.

const UAL_SCENE := "res://assets/models/ual/ual_anims.glb"

const BONE_MAP := {
	"shoulder.R": "clavicle_r", "upper_arm.R": "upperarm_r", "forearm.R": "lowerarm_r", "hand.R": "hand_r",
	"shoulder.L": "clavicle_l", "upper_arm.L": "upperarm_l", "forearm.L": "lowerarm_l", "hand.L": "hand_l",
}
const FINGER_BASE := ["f_index", "f_middle", "f_ring", "f_pinky", "thumb"]
const FINGER_UAL := ["index", "middle", "ring", "pinky", "thumb"]
const T_POSE_BONES := ["upper_arm.R", "forearm.R", "hand.R", "upper_arm.L", "forearm.L", "hand.L"]

var _ual_skel: Skeleton3D
var _ual_anim: AnimationPlayer
var _psx_skel: Skeleton3D
var _entries: Array = []          # [{psx:int, ual:int, ref:Quaternion, parent:int, parent_idx:int}]
var _ready_ok := false
var _playing := ""
var _active := false


func setup(psx_skeleton: Skeleton3D) -> bool:
	_psx_skel = psx_skeleton
	if _psx_skel == null:
		return false
	var packed := load(UAL_SCENE) as PackedScene
	if packed == null:
		push_warning("ArmsAnimRetarget: не загрузился %s" % UAL_SCENE)
		return false
	var ual_root := packed.instantiate()
	ual_root.name = "UalRig"
	ual_root.visible = false
	add_child(ual_root)
	_ual_skel = ual_root.find_child("Skeleton3D", true, false) as Skeleton3D
	_ual_anim = ual_root.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if _ual_skel == null or _ual_anim == null:
		push_warning("ArmsAnimRetarget: в UAL-сцене нет Skeleton3D/AnimationPlayer")
		return false
	_ual_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for n in _ual_anim.get_animation_list():
		if _ual_anim.has_animation(n):
			var a := _ual_anim.get_animation(n)
			if a:
				a.loop_mode = Animation.LOOP_LINEAR if String(n).ends_with("_Loop") else Animation.LOOP_NONE
	_build_entries()
	_ready_ok = _entries.size() > 0
	return _ready_ok


func _build_entries() -> void:
	_entries.clear()
	# порядок: сначала родители, потом дети — обход PSX-скелета по иерархии
	var map := BONE_MAP.duplicate()
	for side in [["R", "r"], ["L", "l"]]:
		var psx_side: String = side[0]
		var ual_side: String = side[1]
		for fi in FINGER_BASE.size():
			var fb: String = FINGER_BASE[fi]
			var ub: String = FINGER_UAL[fi]
			for k in range(1, 4):
				if fb == "thumb":
					map["thumb.0%d.%s" % [k, psx_side]] = "thumb_0%d_%s" % [k, ual_side]
				else:
					map["%s.0%d.%s" % [fb, k, psx_side]] = "%s_0%d_%s" % [ub, k, ual_side]
	var visited := {}
	var order: Array = []
	for psx_name in map.keys():
		var pi: int = _psx_skel.find_bone(psx_name)
		if pi < 0:
			continue
		if _ual_skel.find_bone(map[psx_name]) < 0:
			continue
		order.append(pi)
	# сортировка: по глубине в иерархии PSX (родитель раньше ребёнка)
	order.sort_custom(func(a, b): return _depth(a) < _depth(b))
	for pi in order:
		var psx_name: String = _psx_skel.get_bone_name(pi)
		var ui: int = _ual_skel.find_bone(map[psx_name])
		var ref: Quaternion
		if psx_name in T_POSE_BONES:
			ref = _t_pose_quat(psx_name)
		else:
			ref = _psx_skel.get_bone_global_rest(pi).basis.orthonormalized().get_rotation_quaternion()
		var par: int = _psx_skel.get_bone_parent(pi)
		_entries.append({
			"psx": pi, "ual": ui, "ref": ref, "parent": par,
			"parent_mapped": map.has(_psx_skel.get_bone_name(par)) if par >= 0 else false,
		})
		visited[psx_name] = true


func _depth(bone: int) -> int:
	var d := 0
	var p := _psx_skel.get_bone_parent(bone)
	while p >= 0:
		d += 1
		p = _psx_skel.get_bone_parent(p)
	return d


## Каноническая T-поза: кость по оси Y вдоль руки (±X), Z — вперёд.
func _t_pose_quat(psx_name: String) -> Quaternion:
	var right := psx_name.ends_with(".R")
	var x := Vector3(0, 1, 0) if right else Vector3(0, -1, 0)
	var y := Vector3(-1, 0, 0) if right else Vector3(1, 0, 0)
	var z := Vector3(0, 0, 1)
	return Basis(x, y, z).orthonormalized().get_rotation_quaternion()


func has_anim(anim_name: String) -> bool:
	return _ual_anim != null and _ual_anim.has_animation(anim_name)


func play(anim_name: String, speed: float = 1.0, start_time: float = 0.0, paused: bool = false) -> bool:
	if not _ready_ok or not has_anim(anim_name):
		return false
	_active = true
	_playing = anim_name
	_ual_anim.speed_scale = speed
	_ual_anim.play(anim_name)
	_ual_anim.seek(start_time, true)
	if paused:
		_ual_anim.pause()
	apply()
	return true


func stop() -> void:
	_active = false
	_playing = ""
	if _ual_anim:
		_ual_anim.stop()
	if _psx_skel:
		# вернуть кости в rest
		for e in _entries:
			_psx_skel.set_bone_pose_rotation(e["psx"], Quaternion.IDENTITY)


func current_anim() -> String:
	return _playing


func _process(delta: float) -> void:
	if not _active or not _ready_ok:
		return
	if _ual_anim.is_playing():
		_ual_anim.advance(delta)
	apply()


## Выставляет позы PSX-скелета по текущему состоянию UAL-скелета.
func apply() -> void:
	if not _ready_ok:
		return
	var targets := {}   # psx bone idx -> Quaternion (глобальный поворот в пространстве скелета)
	for e in _entries:
		var ui: int = e["ual"]
		var now_q: Quaternion = _ual_skel.get_bone_global_pose(ui).basis.orthonormalized().get_rotation_quaternion()
		var rest_q: Quaternion = _ual_skel.get_bone_global_rest(ui).basis.orthonormalized().get_rotation_quaternion()
		var delta_q: Quaternion = now_q * rest_q.inverse()
		var target_q: Quaternion = delta_q * (e["ref"] as Quaternion)
		targets[e["psx"]] = target_q
		var par: int = e["parent"]
		var parent_q: Quaternion
		if par >= 0 and targets.has(par):
			parent_q = targets[par]
		elif par >= 0:
			parent_q = _psx_skel.get_bone_global_rest(par).basis.orthonormalized().get_rotation_quaternion()
		else:
			parent_q = Quaternion.IDENTITY
		var local_q: Quaternion = parent_q.inverse() * target_q
		_psx_skel.set_bone_pose_rotation(e["psx"], local_q.normalized())
