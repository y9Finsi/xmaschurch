class_name LiveCutout
extends Node
## Small secondary motion for cutouts with a scripted route, fade or pose sequence.
## Never writes the parent's transform, billboard, collision, tint or texture.
const Motion := preload("res://addons/sprite_rig/live/motion.gd")
const Profile = preload("res://addons/sprite_rig/live/profile.gd")
@export var motion_profile: Profile = preload("res://addons/sprite_rig/live/paper.tres")
var _sheet := preload("res://addons/sprite_rig/live/sheet.gd").new()
var _motion := Motion.new()
var _rest := Vector2.ZERO
var _last := Vector2.ZERO
var _strength := 1.0

static func attach(sprite: Sprite3D, strength := 1.0, profile: Profile = null) -> void:
	if not sprite or sprite is CharacterSprite or sprite.has_node("LiveCutout") or Engine.is_editor_hint():
		return
	var node := new()
	node.name = "LiveCutout"
	node._strength = strength
	if profile:
		node.motion_profile = profile.duplicate(false)
	sprite.add_child(node)

func _ready() -> void:
	var sprite := get_parent() as Sprite3D
	if not sprite:
		set_process(false)
		push_warning("LiveCutout needs a Sprite3D parent")
		return
	_rest = sprite.offset
	sprite.visibility_changed.connect(_visibility)
	_visibility()

func _visibility() -> void:
	var sprite := get_parent() as Sprite3D
	set_process(sprite.is_visible_in_tree())
	if not sprite.is_visible_in_tree():
		sprite.offset = _rest
		_last = Vector2.ZERO

func _process(delta: float) -> void:
	var sprite := get_parent() as Sprite3D
	if not sprite.texture:
		return
	if not sprite.offset.is_equal_approx(_rest + _last):
		_rest = sprite.offset
	var cam := sprite.get_viewport().get_camera_3d()
	if not cam:
		return
	var distance := cam.global_position.distance_to(sprite.global_position)
	_motion.phase += delta
	var goal := Vector2(sin(_motion.phase*1.25),sin(_motion.phase*2.15))
	var drift := _motion.step(goal * .002,delta)
	_last = (goal * .0016 + drift) * sprite.texture.get_height() * _strength * (1.-smoothstep(6.,14.,distance))
	sprite.offset = _rest + _last
	_sheet.sync(sprite,motion_profile,_motion.phase,drift)
