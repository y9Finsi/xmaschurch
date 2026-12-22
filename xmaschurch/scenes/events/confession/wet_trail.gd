extends Node3D

## Мокрый след от алтаря к двери (День 0, после исповеди).
## Цепочка тёмных «лужиц» на полу; проявляется по мере ухода прихожанина.

@export var start_point_path: NodePath = ^"Start"
@export var end_point_path: NodePath = ^"End"
@export var blob_count: int = 26
@export var lateral_jitter: float = 0.22
@export var base_size: Vector2 = Vector2(0.54, 0.82)
@export var wet_alpha: float = 0.62
@export var rng_seed: int = 7

var _blobs: Array[MeshInstance3D] = []
var _built: bool = false
var _progress: float = 0.0
var _tween: Tween


func _ready() -> void:
	_build()


func _build() -> void:
	if _built:
		return
	_built = true
	var start_node := get_node_or_null(start_point_path) as Node3D
	var end_node := get_node_or_null(end_point_path) as Node3D
	var a := start_node.global_position if start_node else Vector3(0.0, 0.02, -8.0)
	var b := end_node.global_position if end_node else Vector3(0.0, 0.02, 11.8)
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.07, 0.10, 0.16, wet_alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.05
	mat.metallic_specular = 1.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var quad := QuadMesh.new()
	quad.size = base_size
	for i in range(blob_count):
		var k := float(i) / float(maxi(blob_count - 1, 1))
		var pos := a.lerp(b, k)
		pos.x += rng.randf_range(-lateral_jitter, lateral_jitter)
		pos.z += rng.randf_range(-0.25, 0.25)
		pos.y = a.y + 0.004 + float(i) * 0.0006
		var mi := MeshInstance3D.new()
		mi.name = "Wet_%02d" % i
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.rotation = Vector3(-PI * 0.5, 0.0, rng.randf_range(-0.6, 0.6))
		mi.scale = Vector3(rng.randf_range(0.75, 1.25), rng.randf_range(0.65, 1.15), 1.0)
		mi.position = pos
		mi.visible = false
		add_child(mi)
		_blobs.append(mi)


func reveal_all_instant() -> void:
	_kill_tween()
	_set_progress(1.0)


func reveal_progressive(duration: float) -> void:
	_kill_tween()
	_set_progress(0.0)
	if duration <= 0.01:
		_set_progress(1.0)
		return
	_tween = create_tween()
	_tween.tween_method(_set_progress, 0.0, 1.0, duration)


func hide_all() -> void:
	_kill_tween()
	_set_progress(0.0)


func _kill_tween() -> void:
	if _tween and _tween.is_valid():
		_tween.kill()
	_tween = null


func _set_progress(p: float) -> void:
	_progress = clampf(p, 0.0, 1.0)
	var n := _blobs.size()
	if n == 0:
		return
	for i in range(n):
		var local := clampf((_progress * float(n) - float(i)) / 2.0, 0.0, 1.0)
		var b := _blobs[i]
		b.visible = local > 0.001
		b.transparency = 1.0 - local
