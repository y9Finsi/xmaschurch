extends Node3D
## Local -Z points outside. Zero is the center of the existing bedroom glazing.

const WIDTH := 1.84
const HEIGHT := WIDTH * 1040.0 / 1200.0
const PAINT := preload("res://scenes/yard/window_bust/portrait.gdshader")
const FROST := preload("res://scenes/yard/window_bust/condensation.gdshader")
const SHOULDERS := preload("res://assets/characters/demon_girl/window_bust/shoulders.png")
const HANDS := preload("res://assets/characters/demon_girl/window_bust/braced_palms.png")
const NEUTRAL := preload("res://assets/characters/demon_girl/window_bust/head_stare.png")
const WIDE := preload("res://assets/characters/demon_girl/window_bust/head_widen.png")
const GRIN := preload("res://assets/characters/demon_girl/window_bust/head_grin.png")
const PRINTS := preload("res://assets/characters/demon_girl/window_bust/cold_impressions.png")

@onready var _body: Node3D = $OutsideActor
@onready var _neck: Node3D = $OutsideActor/NeckPivot
@onready var left_eye: Marker3D = $OutsideActor/NeckPivot/LeftEye
@onready var right_eye: Marker3D = $OutsideActor/NeckPivot/RightEye
@onready var _mouth: Marker3D = $OutsideActor/NeckPivot/Mouth

var _age := 0.0
var _leaving := false
var _face_material: ShaderMaterial
var _marks: ShaderMaterial
var _puffs: Array[MeshInstance3D] = []


func _ready() -> void:
	_plate(_body, "Shoulders", Vector3(0,0,-.168), _paint(SHOULDERS, .48))
	# Register the painted yaw/roll around the actual neck, not the image center.
	_face_material = _paint(NEUTRAL, .48)
	_face_material.set_shader_parameter("face", true)
	_face_material.set_shader_parameter("widening", WIDE)
	_face_material.set_shader_parameter("grin", GRIN)
	_plate(_neck, "FaceAndHair", Vector3(-_neck.position.x,-_neck.position.y,0), _face_material)
	var hands := _plate(_body, "HandsAtOutsideGlass", Vector3.ZERO, _paint(HANDS, .55))
	hands.mesh = _braced_arm_mesh()
	_marks = ShaderMaterial.new()
	_marks.shader = FROST
	_marks.render_priority = 2
	_marks.set_shader_parameter("contacts", PRINTS)
	_plate(self, "PressureOnGlass", Vector3(0,0,-.014), _marks)
	for i in 2:
		var air := ShaderMaterial.new()
		air.shader = FROST
		air.render_priority = 1
		air.set_shader_parameter("breath", true)
		var puff := _plate(self, "ColdBreath", Vector3.ZERO, air, Vector2(.33, .22))
		puff.hide()
		_puffs.append(puff)
	play_at(0.0)


func play_at(beat_seconds: float) -> void:
	_age = beat_seconds
	# A swift lean into the aperture, then a slower, uninterrupted head roll;
	# hands stay locked to the glass throughout the stare.
	var arrival := 1.0 - smoothstep(0.0, .22, _age)
	var leaving := smoothstep(2.04, 2.35, _age)
	_body.position = Vector3(0.014 * arrival, -.31 * arrival - .57 * leaving, -.11 * arrival - .12 * leaving)
	_neck.rotation.z = -.205 * smoothstep(.26, 1.72, _age)
	_face_material.set_shader_parameter("expression", smoothstep(.13,.59,_age) + smoothstep(.66,1.36,_age))
	_marks.set_shader_parameter("intensity", .29 * smoothstep(.15, .35, _age))
	for i in _puffs.size():
		var puff := _puffs[i]
		var start := .49 if i == 0 else 1.43
		var age := (_age - start) / .41
		puff.visible = age > 0.0 and age < 1.0
		if not puff.visible:
			continue
		var at := to_local(_mouth.global_position)
		puff.position = Vector3(at.x + .14 + age * .052, at.y - .155 - age * .025, -.019)
		(puff.material_override as ShaderMaterial).set_shader_parameter("age", age)
		(puff.material_override as ShaderMaterial).set_shader_parameter("intensity",
			.31 * sin(PI * age) * (1.0 if i == 0 else .78))


func leave_impressions() -> void:
	if _leaving:
		return
	_leaving = true
	_body.hide()
	for puff in _puffs:
		puff.hide()
	var intensity := .69 * smoothstep(.10, .25, _age)
	_marks.set_shader_parameter("intensity", intensity)
	var fading := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	fading.tween_property(_marks, "shader_parameter/intensity", 0.0, 2.25).set_delay(1.45)
	fading.tween_callback(queue_free)


func _paint(art: Texture2D, base_rebound: float) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	preload("res://scenes/characters/profiles/window.tres").bind_paper(paint)
	paint.set_shader_parameter("plate", art)
	paint.set_shader_parameter("rebound", base_rebound)
	return paint


func _plate(parent: Node3D, label: String, at: Vector3, finish: ShaderMaterial,
		size := Vector2(WIDTH, HEIGHT)) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.name = label
	var quad := QuadMesh.new()
	quad.size = size
	node.mesh = quad
	node.material_override = finish
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = at
	parent.add_child(node)
	return node


func _braced_arm_mesh() -> ArrayMesh:
	# Pad and finger tips sit 9 mm outside the glass face. The painted
	# forearms recede toward the shoulders instead of hovering in one plane.
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEPS := 32
	for row in STEPS:
		var v := float(row) / STEPS
		var next := float(row+1) / STEPS
		for uv in [Vector2(0,v),Vector2(1,v),Vector2(0,next),Vector2(1,v),Vector2(1,next),Vector2(0,next)]:
			builder.set_uv(uv)
			builder.set_normal(Vector3.BACK)
			var depth := lerpf(-.0215, -.164, smoothstep(.54, .76, uv.y))
			builder.add_vertex(Vector3((uv.x-.5)*WIDTH, (.5-uv.y)*HEIGHT, depth))
	return builder.commit()
