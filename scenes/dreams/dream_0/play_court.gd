
@tool
extends Node3D
## Original welded-steel playground silhouette based on period references.
## Four anchored uprights, open hoops and fixed rungs, not a bright toy.
const LAYOUT := preload("res://scenes/dreams/dream_0/v8_site_layout.gd")
const FINISH := preload("res://scenes/dreams/dream_0/handcrafted_finish.gdshader")
const IRON := preload("res://assets/textures/finish_library/iron.png")
const IRON_NORMAL := preload("res://assets/textures/final_world/rusty_iron_n.png")
const SNOW := preload("res://assets/materials/grounds/snow.tres")
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const PAINT := Color("#586368")
const OXIDE := Color("#554840")
const RED := Color("#705654")
const WEATHERED := preload("res://scenes/dreams/dream_0/playground_weathered.gdshader")
const TRACK := preload("res://scenes/dreams/dream_0/playground_snow_track.gdshader")
const PALETTE := preload("res://assets/world_rework_art/dream_0/playground_cc0/palette.png")
const SWING := preload("res://assets/world_rework_art/dream_0/playground_cc0/swing_B_large.glb")
const SLIDE := preload("res://assets/world_rework_art/dream_0/playground_cc0/slide_A.glb")
const SEESAW := preload("res://assets/world_rework_art/dream_0/playground_cc0/seesaw_small.glb")
const TIRE := preload("res://assets/world_rework_art/dream_0/playground_cc0/tire_blue.glb")
var _seats: Array[Node3D] = []
var _sway_phase := 0.0
var rods: Array[Transform3D] = []
var colors: Array[Color] = []

func _ready() -> void:
	_build_rocket()
	_build_playground()
	var roundabout:=preload("res://scenes/dreams/dream_0/court_roundabout.gd").new();roundabout.name="CourtyardRoundabout";roundabout.position=Vector3(25.3,.015,51.8);add_child(roundabout)
	set_process(not Engine.is_editor_hint())


func _build_rocket() -> void:
	var frame := Node3D.new()
	frame.name = "RocketClimber"
	frame.position = Vector3(23.70,-.045,54.20)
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


func _build_playground() -> void:
	var worn := ShaderMaterial.new()
	worn.shader = WEATHERED
	worn.set_shader_parameter(&"palette_map", PALETTE)
	worn.set_shader_parameter(&"iron_pbr", IRON)
	worn.set_shader_parameter(&"iron_normal", IRON_NORMAL)
	var swing := _place(SWING,"DoubleSwing",LAYOUT.SWING,-.07,.56,worn)
	for node in swing.find_children("*","MeshInstance3D",true,false):
		var part := node as MeshInstance3D
		if "seat" in str(part.name).to_lower():
			part.scale.y *= .82
			_seats.append(part)
		else:
			part.create_trimesh_collision()
	# The two seats move only a little in the wind; conservative rest envelopes
	# remain solid without the former invisible wall spanning the whole swing.
	for dx: float in [-.56,.56]:
		_collision(swing,Vector3(dx/.56,.45/.56,0),Vector3(.88,.26,.54)/.56)
	var slide := _place(SLIDE,"SteelSlide",Vector3(26.0,.008,55.85),.10,.56,worn)
	_add_static_mesh_shapes(slide)
	var seesaw := _place(SEESAW,"LowSeesaw",Vector3(22.85,.008,58.4),PI*.5-.09,.67,worn)
	_add_static_mesh_shapes(seesaw)
	var rubber := worn.duplicate() as ShaderMaterial
	rubber.set_shader_parameter(&"rubber",true)
	for i in 3:
		var at: Vector3 = [Vector3(25.15,-.13,61.05),Vector3(26.05,-.13,61.35),Vector3(26.9,-.13,60.9)][i]
		var tire := _place(TIRE,"FrostedTyre%d"%i,at,.45+.37*i,1.08,rubber)
		_add_static_mesh_shapes(tire)
	# No rectangular patch material at the edge of the snow. Only a narrow,
	# irregularly softened footprint from the open fence end to the equipment.
	var foot := MeshInstance3D.new()
	foot.name = "CompactedWalks"
	var plane := PlaneMesh.new()
	plane.size = Vector2(8.7,13.3)
	foot.mesh = plane
	foot.position = Vector3(23.1,.009,54.0)
	foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var snow := ShaderMaterial.new()
	snow.shader = TRACK
	snow.set_shader_parameter(&"powder_map",preload("res://assets/textures/pbr_refboard/snow_powder_color_roughness.png"))
	snow.set_shader_parameter(&"powder_normal",preload("res://assets/textures/normal_pilot/snow_powder_n.png"))
	foot.material_override = snow
	add_child(foot)


func _place(source: PackedScene, key: String, at: Vector3, yaw: float, factor: float, finish: Material) -> Node3D:
	var item := source.instantiate() as Node3D
	item.name = key
	item.position = at
	item.rotation.y = yaw
	item.scale = Vector3.ONE*factor
	add_child(item)
	for node in item.find_children("*","MeshInstance3D",true,false):
		var piece := node as MeshInstance3D
		if "seat" in str(piece.name).to_lower():
			var seat:=finish.duplicate() as ShaderMaterial
			seat.set_shader_parameter(&"timber_seat",true)
			seat.set_shader_parameter(&"seat_wood",preload("res://assets/textures/panelka_pack/wood_color.png"))
			piece.material_override=seat
		else:
			piece.material_override = finish
	return item


func _add_static_mesh_shapes(item:Node3D) -> void:
	for node in item.find_children("*","MeshInstance3D",true,false):
		(node as MeshInstance3D).create_trimesh_collision()


func _process(delta: float) -> void:
	if not is_visible_in_tree():return
	_sway_phase += delta
	for i in _seats.size():
		if is_instance_valid(_seats[i]):
			_seats[i].rotation.x = .023*sin(_sway_phase*.71+i*1.9)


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

