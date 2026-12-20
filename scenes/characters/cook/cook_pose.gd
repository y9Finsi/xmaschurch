@tool
extends SpriteRig
## The visible layer is one exact painted sheet. Five resource-defined bones
## deform it as a continuous surface, so there are no cut seams at the collar or cuffs.
const CANVAS_SHADER := preload("res://scenes/characters/cook/cook_canvas.gdshader")
const MOTION := preload("res://assets/textures/characters/cook/cook_motion_rgba.png")
const ZONES: Array[String] = ["upper", "head", "hands", "hem"]

var greeting_interval := 12.0
var _clock := 0.0
var _manual_at := -1000.0
var _auto_again_at := 0.0
var _canvas_material: ShaderMaterial
var _surface_material: ShaderMaterial
var _rests: Dictionary = {}


func rebuild() -> void:
	_canvas_material = null
	_rests.clear()
	super.rebuild()


func bind_surface(material: ShaderMaterial) -> void:
	_surface_material = material
	if _surface_material:
		_prepare(_surface_material)
	_refresh_deformation()


func play_greeting() -> void:
	if not playing:
		return
	_manual_at = _clock
	_auto_again_at = _clock + 2.8


func _apply_pose(delta: float) -> void:
	if not _bones.has("painting"):
		return
	if _canvas_material == null:
		_canvas_material = ShaderMaterial.new()
		_canvas_material.shader = CANVAS_SHADER
		_prepare(_canvas_material)
		(_bones.painting.get_node("Sprite") as Sprite2D).material = _canvas_material
		for k in ZONES:
			_rests[k] = _canvas_space(_bones[k])
	if playing:
		_clock += delta * breath_speed
	var breath := sin(TAU * _clock / 4.65) * breath_depth
	var lean := sin(TAU * _clock / 8.27) * sway_amount
	var gesture_t := _clock - _manual_at
	if gesture_t >= 2.7:
		gesture_t = fposmod(_clock - _auto_again_at, maxf(8.6, greeting_interval)) - 5.9 			if greeting_interval > 0.0 and _clock >= _auto_again_at else -1.0
	var nod := _pulse(gesture_t, 0.25, 2.2)
	var adjust := _pulse(gesture_t, 0.78, 2.65)

	# Same calibrated movement as the approved proof. Both hands and the cuffs
	# share one bone; the eyes, lenses and hair remain on the same head.
	_set_zone("upper", Vector2(lean*2.0, -5.5*breath), lean*.003,
		Vector2(1.0+breath*.010, 1.0+breath*.0035))
	_set_zone("head", Vector2(1.7*lean+3.0*nod, 12.0*nod), deg_to_rad(.38*lean + 1.9*nod),
		Vector2(1.0+.007*nod, 1.0-.020*nod))
	_set_zone("hands", Vector2(13.0*adjust, -17.5*adjust + 2.2*breath), deg_to_rad(1.7*adjust + .23*lean))
	_set_zone("hem", Vector2(lean*2.4, breath*.9), lean*.0045)
	_refresh_deformation()


func _set_zone(key: String, movement: Vector2, angle: float, extent := Vector2.ONE) -> void:
	var joint: Node2D = _bones[key]
	joint.position = (_base_pos[key] as Vector2) + movement
	joint.rotation = angle
	joint.scale = extent


func _prepare(material: ShaderMaterial) -> void:
	material.set_shader_parameter("motion_map", MOTION)
	material.set_shader_parameter("art_canvas", Vector2(rig_def.canvas_size))


func _canvas_space(bone: Node2D) -> Transform2D:
	return Transform2D(0.0, _feet_pivot) * global_transform.affine_inverse() * bone.global_transform


func _refresh_deformation() -> void:
	if _canvas_material == null:
		return
	for k in ZONES:
		var rest: Transform2D = _rests[k]
		var live := _canvas_space(_bones[k])
		var inverse := rest * live.affine_inverse()
		var row_x := Vector3(inverse.x.x, inverse.y.x, inverse.origin.x)
		var row_y := Vector3(inverse.x.y, inverse.y.y, inverse.origin.y)
		_write_rows(_canvas_material, k, row_x, row_y)
		if _surface_material:
			_write_rows(_surface_material, k, row_x, row_y)


func _write_rows(material: ShaderMaterial, key: String, x: Vector3, y: Vector3) -> void:
	material.set_shader_parameter(key + "_x", x)
	material.set_shader_parameter(key + "_y", y)


func _pulse(now: float, begin: float, end: float) -> float:
	var fraction := clampf((now - begin) / (end - begin), 0.0, 1.0)
	return pow(sin(fraction * PI), 2.0)
