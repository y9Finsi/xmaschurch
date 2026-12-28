@tool
extends Node3D

## Прихожанин идёт по центральному проходу, затем к игроку.
signal arrived_at_door

const PARISH_CAST := preload("res://scenes/characters/parish_cast.gd")

@export var sprite_path: NodePath = ^"Silhouette"
@export var door_point_path: NodePath = ^"DoorPoint"
@export var altar_point_path: NodePath = ^"AltarPoint"
@export var walk_speed: float = 2.3
@export var bob_height: float = 0.035


var _sprite: Sprite3D
var _door_point: Node3D
var _altar_point: Node3D
## Мировые точки маршрута, снятые один раз в _ready: маркеры — дети Parishioner,
## и при движении родителя их global_position уезжает вместе с ним.
var _door_pos: Vector3 = Vector3.ZERO
var _altar_pos: Vector3 = Vector3.ZERO
var _target: Node3D
var _returning := false
var _stride := 0.0
var _step: AudioStreamPlayer3D


func _ready() -> void:
	_resolve_nodes()
	if Engine.is_editor_hint():
		_apply_editor_preview({}, false)
		return
	visible = false
	if _sprite is CharacterSprite:
		_sprite.actor_id = "day0_silhouette"
		_sprite.motion_profile = preload("res://scenes/characters/profiles/day0_silhouette.tres").duplicate(false)
	_step = AudioStreamPlayer3D.new()
	_step.stream = preload("res://assets/audio/foley_b/step_stone_02.ogg")
	_step.volume_db = -17
	add_child(_step)


func _resolve_nodes() -> void:
	_sprite = get_node_or_null(sprite_path) as Sprite3D
	_door_point = get_node_or_null(door_point_path) as Node3D
	_altar_point = get_node_or_null(altar_point_path) as Node3D
	if _door_point:
		_door_pos = _door_point.global_position
	if _altar_point:
		_altar_pos = _altar_point.global_position


## Превью состояния из StageDirector: силуэт виден только на Дне 0, когда прихожанин ждёт у алтаря.
func on_stage_preview(snap: Dictionary, active: bool) -> void:
	if not Engine.is_editor_hint():
		return
	_apply_editor_preview(snap, active)


func _apply_editor_preview(snap: Dictionary, active: bool) -> void:
	if _sprite == null:
		_sprite = get_node_or_null(sprite_path) as Sprite3D
	if _altar_point == null:
		_altar_point = get_node_or_null(altar_point_path) as Node3D
	var show_it: bool = active \
			and int(snap.get("day", -1)) == 0 \
			and int(snap.get("day0_stage", -1)) == StageKit.DAY0_PARISHIONER_WAITING
	if not show_it:
		visible = false
		return
	if _altar_point != null:
		global_position = _altar_point.global_position
	if _sprite != null:
		_sprite.modulate = Color(0.72, 0.74, 0.86, 0.92)
	visible = true


func place_at_door() -> void:
	if _door_point:
		global_position = _door_pos
	if _sprite:
		PARISH_CAST.face_travel(_sprite, Vector3.ZERO)
		_sprite.modulate.a = 0.0
	visible = true


func fade_in(duration: float = 0.5) -> void:
	if _sprite == null:
		return
	var tw := create_tween()
	tw.tween_property(_sprite, "modulate:a", 1.0, maxf(duration, 0.01)).set_trans(Tween.TRANS_SINE)
	await tw.finished


func fade_out(duration: float = 0.5) -> void:
	if _sprite == null:
		visible = false
		return
	var tw := create_tween()
	tw.tween_property(_sprite, "modulate:a", 0.0, maxf(duration, 0.01)).set_trans(Tween.TRANS_SINE)
	await tw.finished
	visible = false


func approach(player: Node3D) -> void:
	_target = player


func stop_approach() -> void:
	_target = null
	if _sprite:
		PARISH_CAST.face_travel(_sprite, Vector3.ZERO)
	global_position.y = _door_pos.y


func walk_to_door() -> void:
	_returning = true


func leave() -> void:
	var exit_walk := create_tween()
	var destination := _door_pos + Vector3.BACK * 1.7
	if _sprite:
		PARISH_CAST.face_travel(_sprite, destination - global_position)
	exit_walk.tween_property(self, "global_position", destination, .8)
	await fade_out(.85)


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or not visible:
		return
	_update_near_fade()
	if not _target and not _returning:
		return
	var goal := _door_pos if _returning else _target.global_position
	goal.y = _door_pos.y
	var feet := global_position
	feet.y = goal.y
	var distance := feet.distance_to(goal)
	if _returning and distance < .05:
		_returning = false
		global_position = goal
		arrived_at_door.emit()
		return
	if _target and distance <= 1.95:
		return
	if absf(goal.z - feet.z) > 3.5:
		goal.x = _door_pos.x
	var next := feet.move_toward(goal, walk_speed * delta)
	if _sprite:
		PARISH_CAST.face_travel(_sprite, goal - feet)
	_stride += delta * 6.2
	if _stride >= PI:
		_stride -= PI
		_step.pitch_scale = randf_range(.92, 1.02)
		_step.play()
	next.y += sin(_stride) * bob_height
	global_position = next


## Растворяет силуэт, когда он проходит вплотную к камере игрока.
func _update_near_fade() -> void:
	if _sprite == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_sprite.transparency = 0.0
		return
	var dist := cam.global_position.distance_to(global_position + Vector3(0.0, 1.0, 0.0))
	_sprite.transparency = clampf((1.8 - dist) / 1.2, 0.0, 0.92)
