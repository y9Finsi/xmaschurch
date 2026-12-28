@tool
extends SpriteRig
## Real painted bones, with the original planted shoe and gentle greeting timing.
## A clasp is anchored along both cuffs. The shoulder pivot stays with the
## blouse while each authored sleeve reaches its own end of the same clasp.

# On the actual opaque wrist seams of the 880 × 2096 front, not crop centers.
const LEFT_CUFF := Vector2(316.0, 799.0)
const RIGHT_CUFF := Vector2(570.0, 800.0)
# Both marks sit inside the supplied opaque shoulder overlap in the
# original front. Keep the outside seam at the actual blouse pose.
const RIGHT_SHOULDER_A := Vector2(677.0, 448.0)
const RIGHT_SHOULDER_B := Vector2(705.0, 530.0)
const ACTING := preload("res://scenes/characters/painted_motion.gd")

var greeting_interval := 12.0
var _clock := 0.0
var _manual_at := -1000.0
var _auto_again_at := 0.0


func play_greeting() -> void:
	if not playing:
		return
	_manual_at = _clock
	_auto_again_at = _clock + 2.8


func _apply_pose(delta: float) -> void:
	if not _bones.has("upper"):
		return
	if playing:
		_clock += delta * breath_speed
	var breath := ACTING.breath(_clock,4.23,1.58)*breath_depth
	var lead := ACTING.breath(_clock,4.23,1.58,.26)*breath_depth
	var lean := ACTING.weight(_clock,.61)*sway_amount
	var gesture_t := _clock - _manual_at
	if gesture_t >= 2.7:
		gesture_t = fposmod(_clock - _auto_again_at, maxf(8.6, greeting_interval)) - 5.9 if greeting_interval > 0.0 and _clock >= _auto_again_at else -1.0
	var nod := ACTING.accent(gesture_t,.12,.58,1.67)
	var adjust := ACTING.accent(gesture_t,.46,1.02,2.52)
	var settle := ACTING.settle(maxf(0.,gesture_t-1.02),4.6)*adjust
	_set_zone("upper", Vector2(lean*5.2 + adjust*2.6,-8.6*breath + 2.8*nod),
		lean*.012 + nod*.007 - settle*.002,Vector2(1.+breath*.019,1.+breath*.011))
	# The neck and blouse share the original cut. Send the greeting through
	# the shoulder assembly, not through an unsupported gap at the collar.
	_set_zone("head", Vector2.ZERO, 0.0)
	var linked := Vector2(7.0*adjust+1.5*lean,-14.9*adjust+2.7*lead+2.8*settle)
	_set_zone("hands",linked,deg_to_rad(.24*lean+.62*adjust))
	_pin_cuff("arm_left",LEFT_CUFF)
	_pin_right_shoulder()
	_set_zone("hem",Vector2(lean*1.7,lead*.9),lean*.0038)


func _set_zone(key: String, movement: Vector2, angle: float, extent := Vector2.ONE) -> void:
	var joint := _bones.get(key) as Node2D
	if joint == null:
		return
	var layer := _layers.get(key) as SpriteRigLayer
	var look := pointer_look if pointer_active else Vector2.ZERO
	var drift := look * layer.parallax * depth_scale if layer and key == "upper" else Vector2.ZERO
	joint.position = (_base_pos[key] as Vector2) + movement + drift
	joint.rotation = angle
	joint.scale = extent

func _pin_cuff(key: String, mark: Vector2) -> void:
	var sleeve := _bones.get(key) as Node2D
	var clasp := _bones.get("hands") as Node2D
	if not sleeve or not clasp:
		return
	var shoulder: Vector2 = _base_pos[key]
	var cuff_a := mark + Vector2(0.,-55.)
	var cuff_b := mark + Vector2(0.,55.)
	var sleeve_pivot := rig_def.get_layer(key).pivot
	var hands_pivot := rig_def.get_layer("hands").pivot
	var cuff_at_a := clasp.transform * (cuff_a-hands_pivot)
	var cuff_at_b := clasp.transform * (cuff_b-hands_pivot)
	# Match two real opaque points along the cuff and the planted shoulder.
	# This keeps the seam itself aligned even while the clasp changes angle.
	var from_basis := Transform2D(cuff_a-sleeve_pivot,cuff_b-sleeve_pivot,Vector2.ZERO)
	var to_basis := Transform2D(cuff_at_a-shoulder,cuff_at_b-shoulder,shoulder)
	sleeve.transform = to_basis * from_basis.affine_inverse()

func _pin_right_shoulder() -> void:
	var sleeve := _bones.get("arm_right") as Node2D
	var clasp := _bones.get("hands") as Node2D
	if not sleeve or not clasp:
		return
	var home: Vector2 = _base_pos["arm_right"]
	var pivot := rig_def.get_layer("arm_right").pivot
	var hands_pivot := rig_def.get_layer("hands").pivot
	var root_a := RIGHT_SHOULDER_A - pivot
	var root_b := RIGHT_SHOULDER_B - pivot
	var wrist := RIGHT_CUFF - pivot
	var contact := clasp.transform * (RIGHT_CUFF - hands_pivot)
	var authored := Transform2D(root_b-root_a,wrist-root_a,root_a)
	var attached := Transform2D(root_b-root_a,contact-(home+root_a),home+root_a)
	sleeve.transform = attached * authored.affine_inverse()
