@tool
extends Node3D
## Optional cemetery scare, uncoupled from quest progress and collision.
## Only move between authored clear spots, and only if the whole swept volume
## (including old and new silhouettes) is outside the player's camera.
const FIGURE := preload("res://assets/final_church_assets/stone_garden_angel.glb")
const TINT := preload("res://assets/shaders/churchyard_angel.gdshader")
const ALBEDO := preload("res://assets/final_church_assets/stone_garden_angel_diffuse.png")
const ORM := preload("res://assets/final_church_assets/stone_garden_angel_orm.png")
const RELIEF := preload("res://assets/final_church_assets/stone_garden_angel_normal.png")
const OFFSETS := [Vector3.ZERO, Vector3(0,0,1.76), Vector3(.065,0,3.82)]
const LOOK_TIME := .22
const AWAY_TIME := .27
const MAX_DISTANCE := 13.5
# Actual rotated model is ~.80 m wide, ~1.16 m high. The conservative half
# width fits its corners and visual shader offsets at every orientation.
const HALF := .63
const HEIGHT := 1.32
const FRAME_SAMPLES := [
	Vector3(-HALF,-.05,-HALF),Vector3(-HALF,-.05,HALF),Vector3(HALF,-.05,-HALF),Vector3(HALF,-.05,HALF),
	Vector3(-HALF,HEIGHT,-HALF),Vector3(-HALF,HEIGHT,HALF),Vector3(HALF,HEIGHT,-HALF),Vector3(HALF,HEIGHT,HALF),
]

signal pose_changed

var visual_pose := 0
var last_change_offscreen := false
var last_change_distance := -1.0
var _stone: ShaderMaterial
var _home: Vector3
var _home_yaw: float
var _check_time := 0.0
var _looking := 0.0
var _away := 0.0
var _day := -1
var _armed := false


func _ready() -> void:
	_home = position
	_home_yaw = rotation.y
	_stone = ShaderMaterial.new()
	_stone.shader = TINT
	_stone.set_shader_parameter("stone_albedo",ALBEDO)
	_stone.set_shader_parameter("stone_orm",ORM)
	_stone.set_shader_parameter("stone_relief",RELIEF)
	var figure := FIGURE.instantiate() as Node3D
	figure.name = "Limestone attendant"
	add_child(figure)
	figure.position.y = .582
	figure.scale = Vector3.ONE * .61
	var surfaces := figure.find_children("*","MeshInstance3D",true,false)
	if figure is MeshInstance3D:
		surfaces.push_front(figure)
	for view: MeshInstance3D in surfaces:
		view.material_override = _stone
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		view.visibility_range_end = 26.0
	if Engine.is_editor_hint():
		set_physics_process(false)


func _physics_process(delta: float) -> void:
	if not GameState.has_entered_church or GameState.day < _day:
		if visual_pose != 0:
			_set_pose(0)
		_reset_attention()
	_day = GameState.day
	if not GameState.has_entered_church or visual_pose >= OFFSETS.size() - 1:
		return
	_check_time += delta
	if _check_time < .045:
		return
	var elapsed := minf(.09,_check_time)
	_check_time = 0.0
	var cam := get_viewport().get_camera_3d()
	if not cam or not cam.get_parent().is_in_group("player"):
		_away = 0.0
		return
	var distance := cam.global_position.distance_to(global_position)
	if distance > MAX_DISTANCE:
		_reset_attention()
		return
	if distance < 1.32:
		_away = 0.0
		return
	if not is_fully_offscreen(cam):
		_away = 0.0
		if _has_sight(cam):
			_looking += elapsed
			if _looking >= LOOK_TIME:
				_armed = true
		elif not _armed:
			_looking = 0.0
		return
	if not _armed:
		_looking = 0.0
		return
	var next := visual_pose + 1
	var next_global := get_parent_node_3d().to_global(_home + OFFSETS[next])
	# If the future position is visible, stay put even though the old one is
	# out of frame. Checking a swept bounding box also covers grazing frames.
	if cam.global_position.distance_to(next_global) < 1.35 or not _outside_box(cam, global_position, next_global):
		_away = 0.0
		return
	_away += elapsed
	if _away >= AWAY_TIME:
		last_change_offscreen = true
		last_change_distance = distance
		_set_pose(next)
		pose_changed.emit()
		_reset_attention()


func _reset_attention() -> void:
	_looking = 0.0
	_away = 0.0
	_armed = false


func _set_pose(next: int) -> void:
	visual_pose = next
	position = _home + OFFSETS[next]
	rotation.y = _home_yaw + [0.0,.56,1.18][next]
	_stone.set_shader_parameter("pose",float(next))
	reset_physics_interpolation()


func _has_sight(cam: Camera3D) -> bool:
	var head := global_position + Vector3.UP * .85
	if not cam.is_position_in_frustum(head):
		return false
	# Encourage a natural glance rather than requiring a precise crosshair hit.
	var screen := cam.get_viewport().get_visible_rect()
	if cam.unproject_position(head).distance_to(screen.get_center()) > screen.size.y * .42:
		return false
	var ray := PhysicsRayQueryParameters3D.create(cam.global_position,head,1)
	ray.hit_from_inside = false
	var hit := get_world_3d().direct_space_state.intersect_ray(ray)
	return hit.is_empty() or (hit.position as Vector3).distance_to(head) < .11


func is_fully_offscreen(cam: Camera3D) -> bool:
	return _outside_box(cam,global_position,global_position)


func _outside_box(cam: Camera3D, a: Vector3, b: Vector3) -> bool:
	var viewport_bounds := cam.get_viewport().get_visible_rect().grow(24.0)
	var lo := a.min(b)
	var hi := a.max(b)
	var min_v := Vector2(INF,INF)
	var max_v := Vector2(-INF,-INF)
	var behind := 0
	for offset: Vector3 in FRAME_SAMPLES:
		var point := offset + Vector3(lo.x if offset.x < 0 else hi.x,
			lo.y if offset.y < 0 else hi.y,lo.z if offset.z < 0 else hi.z)
		if cam.is_position_behind(point):
			behind += 1
			continue
		var screen := cam.unproject_position(point)
		min_v = min_v.min(screen)
		max_v = max_v.max(screen)
	if behind == FRAME_SAMPLES.size():
		return true
	if behind > 0:
		return false
	return not Rect2(min_v,max_v-min_v).intersects(viewport_bounds,true)

