@tool
extends Node3D
## Art-only finish and small reversible details. No collision or gameplay callbacks.
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const LOCAL_FILL := preload("res://scenes/church/opaque_fixture_finish.gd")
const FINISH := preload("res://scenes/living_wing/rectory_finish.gd")
const BRONZE := preload("res://assets/materials/finish_library/patinated_bronze.tres")
const LINEN_DIFFUSE := preload("res://assets/textures/finish_library/paper.png")
const IRON := preload("res://assets/materials/finish_library/forged_iron.tres")

@export_enum("Bed", "Workwall", "Bell") var prop := 0


func _ready() -> void:
	match prop:
		0: _bed()
		1: _workwall()
		2: _bell()


func _deposit(label: String, at: Vector3, size: Vector3,
		edge: float, finish: Material) -> void:
	var mesh := MeshInstance3D.new()
	mesh.name = label
	mesh.position = at
	mesh.mesh = FORM.bevel_box(size,edge)
	mesh.material_override = finish
	add_child(mesh)


func _bed() -> void:
	# A smaller used throw at an angle. Outline stays inside the existing iron frame.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx := 14
	var nz := 12
	for i in nx:
		for j in nz:
			var u := Vector2(i/float(nx),j/float(nz))
			var v := Vector2((i+1)/float(nx),(j+1)/float(nz))
			var b := Vector2(v.x,u.y)
			var d := Vector2(u.x,v.y)
			FORM.triangle(st,_throw_pt(u),_throw_pt(b),_throw_pt(v),Vector3.UP,u,b,v)
			FORM.triangle(st,_throw_pt(u),_throw_pt(v),_throw_pt(d),Vector3.UP,u,v,d)
	st.index()
	st.generate_normals()
	st.generate_tangents()
	var blanket := MeshInstance3D.new()
	blanket.name = "Сложенное полотнище"
	blanket.mesh = st.commit()
	var material := StandardMaterial3D.new()
	material.albedo_texture = _wool_pattern()
	material.roughness = .96
	material.metallic_specular = .12
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	blanket.material_override = FINISH.registered_micro(material, FINISH.HEAVY_WEAVE, .20, true)
	add_child(blanket)
	for child in find_children("IronFrame","MeshInstance3D",true,false):
		var m := child as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var src := m.get_active_material(i) as BaseMaterial3D
			if not src:
				continue
			var finish := src.duplicate() as BaseMaterial3D
			finish.roughness = maxf(.79,src.roughness)
			finish.metallic_specular = .21
			m.set_surface_override_material(i,finish)


func _throw_pt(uv: Vector2) -> Vector3:
	var u := uv.x
	var v := uv.y
	var x := -.477+u*.94 + .018*sin(PI*v)*sin(PI*u)
	var z := .51 + .32*v + .12*u + .018*sin(u*14.4)*(1.0-v)
	var y := .510 + .023*sin(u*9.4+v*4.8) + .008*cos(v*16.4)
	var edge := maxf(.0, (absf(u-.5)-.429)/.071)
	# Edge rolls over the far side without enlarging the bed footprint.
	y -= edge*edge*(.155 if u>.5 else .104)
	return Vector3(x,y,z)


func _wool_pattern() -> ImageTexture:
	var img := Image.create(64,64,true,Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var base := Color(.311,.296,.229)
			if y in [2,3,4,8,55,59,60,61] or x in [2,3,4,8,55,59,60,61]:
				base = Color(.52,.464,.322)
			elif x>11 and x<53 and y>11 and y<53 and (x+y)%16 in [0,1,2]:
				base = Color(.345,.325,.247)
			# A low-contrast directional thread rather than repeating
			# a single speckle all over the small throw.
			var warp := .007 if (x+2*y)%5 == 0 else -.002
			var noise := warp + (float((x*91+y*67+x*y*7)%17)-8.0)*.0041
			img.set_pixel(x,y,Color(base.r+noise,base.g+noise,base.b+noise))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _workwall() -> void:
	# This GLB also contains the retired tablecloth and tile strip.
	for obsolete in ["DiningCloth","WashableBacksplash"]:
		var part := get_node_or_null(obsolete)
		if part:
			part.queue_free()
	var board := get_node_or_null("BreadBoard") as Node3D
	if board:
		board.position.y = .01
	for item in find_children("Fridge*","MeshInstance3D",true,false):
		var m := item as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var src := m.get_active_material(i) as BaseMaterial3D
			if not src:
				continue
			var finish := src.duplicate() as BaseMaterial3D
			finish.roughness = maxf(.69,src.roughness)
			finish.metallic_specular = .22
			if m.name in ["FridgeDoors","FridgeTopEnamel"]:
				finish.albedo_color *= Color(1.04,1.00,.93)
			if m.name in ["FridgeDoorTrim","FridgeGaskets"]:
				finish.albedo_color *= Color(.70,.77,.81)
			m.set_surface_override_material(i,finish)
	var shade := StandardMaterial3D.new()
	shade.albedo_color = Color("#aa9f8b")
	shade.albedo_texture = LINEN_DIFFUSE
	shade.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	shade.roughness = .92
	shade.metallic_specular = .14
	_deposit("Оттиск эмали",Vector3(13.943,1.512,1.851),Vector3(.015,.047,.135),.006,shade)
	_deposit("Тёмный шов дверцы",Vector3(13.947,1.175,2.050),Vector3(.010,.020,.637),.003,IRON)
	for z in [1.798,2.302]:
		_deposit("Накладка крепления",Vector3(13.939,1.551,z),Vector3(.014,.026,.031),.005,BRONZE)


func _bell() -> void:
	# The body was already textured. Only the remaining monochrome grip
	# needs a new material; do not replace bronze on the rest of the model.
	LOCAL_FILL.apply_local(self,LOCAL_FILL.BELL)
	for child in find_children("*","MeshInstance3D",true,false):
		var m := child as MeshInstance3D
		for i in m.mesh.get_surface_count():
			var src := m.get_active_material(i) as BaseMaterial3D
			if src and src.resource_name in ["chrome","red"]:
				m.set_surface_override_material(i,BRONZE)
