
@tool
extends Node3D
## Original welded-steel playground silhouette based on period references.
## Four anchored uprights, open hoops and fixed rungs, not a bright toy.
const FINISH := preload("res://scenes/dreams/dream_1/handcrafted_finish.gdshader")
const IRON := preload("res://assets/textures/finish_library/iron.png")
const IRON_NORMAL := preload("res://assets/textures/final_world/rusty_iron_n.png")
const SNOW := preload("res://assets/materials/grounds/snow.tres")
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const PAINT := Color("#586368")
const OXIDE := Color("#554840")
const RED := Color("#705654")
var rods: Array[Transform3D] = []
var colors: Array[Color] = []

func _ready() -> void:
	var frame := Node3D.new()
	frame.name = "RocketClimber"
	frame.position = Vector3(24.90,-.045,54.47)
	frame.rotation.y = -.27
	add_child(frame)
	var radius := .53
	for i in 4:
		var theta := PI*.25 + i*PI*.5
		var foot := _circle(theta,radius+.095,.025)
		var eave := _circle(theta,radius,1.83)
		_tube(foot,eave,.052,PAINT.lerp(OXIDE,.18+i*.10))
		_tube(eave,Vector3(0,2.58,0),.043,PAINT.lerp(RED,.24+i*.075))
		var cap := MeshInstance3D.new()
		cap.mesh = FORM.bevel_box(Vector3(.195,.115,.176),.018)
		cap.material_override = SNOW
		cap.position = foot + Vector3.DOWN*.011
		frame.add_child(cap)
		_collision(frame,Vector3(foot.x,.94,foot.z),Vector3(.087,1.9,.083))
	for y: float in [.43,.96,1.42,1.83]:
		for i in 12:
			# The lower ring is split where the climbing rungs start.
			if y < .5 and (i == 2 or i == 3):
				continue
			var theta := TAU * i / 12.0
			var angle2 := TAU * (i+1) / 12.0
			var swatch := RED if y == 1.83 else PAINT.lerp(OXIDE,.20+ .056*(i%4))
			_tube(_circle(theta,radius,y),_circle(angle2,radius,y),.036,swatch)
	# One real ladder with offset welds and lower tread.
	for x: float in [-.204,.204]:
		_tube(Vector3(x,.025,.629),Vector3(x,1.81,.487),.046,PAINT)
	for j in 6:
		var y := .26+j*.253
		var z := .626-.076*y
		_tube(Vector3(-.212,y,z),Vector3(.212,y,z),.034,PAINT.lerp(OXIDE,.32+.09*(j%3)))
	_tube(Vector3(0,2.50,0),Vector3(0,2.69,0),.048,OXIDE)
	var deck := MeshInstance3D.new()
	deck.name = "PressedSteelDeck"
	var plate := CylinderMesh.new()
	plate.top_radius = .458
	plate.bottom_radius = .458
	plate.height = .022
	plate.radial_segments = 10
	plate.rings = 0
	deck.mesh = plate
	deck.position.y = .663
	deck.material_override = _material(RED,false)
	frame.add_child(deck)
	_collision(frame,Vector3(0,.653,0),Vector3(.78,.08,.78))
	_batch(frame)
	rods.clear()
	colors.clear()


func _circle(a: float,r: float,y: float) -> Vector3:
	return Vector3(cos(a)*r,y,sin(a)*r)


func _tube(a: Vector3,b: Vector3,width: float,tint: Color) -> void:
	var basis := Basis(Quaternion(Vector3.UP,a.direction_to(b)))
	rods.append(Transform3D(basis*Basis.from_scale(Vector3(width,a.distance_to(b)+.003,width)),(a+b)*.5))
	colors.append(tint.srgb_to_linear())


func _batch(frame: Node3D) -> void:
	var group := MultiMeshInstance3D.new()
	group.name = "PaintedSteel"
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	var tube := CylinderMesh.new()
	tube.top_radius = .5
	tube.bottom_radius = .5
	tube.height = 1.0
	tube.radial_segments = 7
	tube.rings = 0
	batch.mesh = tube
	batch.instance_count = rods.size()
	for i in rods.size():
		batch.set_instance_transform(i,rods[i])
		batch.set_instance_color(i,colors[i])
	group.multimesh = batch
	group.material_override = _material(Color.WHITE,true)
	frame.add_child(group)


func _material(tint: Color,use_instance: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = FINISH
	m.set_shader_parameter(&"finish_tex",IRON)
	m.set_shader_parameter(&"relief_tex",IRON_NORMAL)
	m.set_shader_parameter(&"base_tone",tint)
	m.set_shader_parameter(&"tiling",Vector2(2.6,3.1))
	m.set_shader_parameter(&"grain",.83)
	m.set_shader_parameter(&"matte",.91)
	m.set_shader_parameter(&"relief",.18)
	m.set_shader_parameter(&"metal",.13)
	m.set_shader_parameter(&"use_instance_tint",use_instance)
	return m


func _collision(parent: Node3D, position: Vector3, size: Vector3) -> void:
	var wall := StaticBody3D.new()
	wall.position = position
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	wall.add_child(collider)
	parent.add_child(wall)

