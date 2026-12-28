extends Node3D
## Original nine-storey Brezhnevka interior and facade by awesomeness3242 (CC BY).
## Two smooth collision ramps under the authored steps keep continuous FPS locomotion.
const COLLISION := preload("res://assets/world_rework_art/dream_0/brezhnevka_entry/brezhnevka_collision.glb")
const CONCRETE := preload("res://assets/materials/panelka_pack/porch_poured.tres")
const SNOW := preload("res://assets/materials/grounds/snow.tres")
const STEEL := preload("res://assets/materials/finish_library/forged_iron.tres")
const FONT := preload("res://assets/ui/fonts/Inter.ttf")

func _ready() -> void:
	var shape_source := COLLISION.instantiate()
	var body := StaticBody3D.new()
	body.name = "AuthorShellCollision"
	add_child(body)
	for node in shape_source.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null: continue
		var col := CollisionShape3D.new()
		col.shape = mi.mesh.create_trimesh_shape()
		col.transform = mi.transform
		body.add_child(col)
	shape_source.free()
	_ramp(-3.35, Vector2(3.21,.17),Vector2(4.99,1.694))
	_ramp(-1.85, Vector2(3.21,2.95),Vector2(4.99,1.694))
	# Low entry threshold joins the authored front opening to the snowy courtyard.
	_ramp(0,Vector2(-1.08,.015),Vector2(.05,.17),1.46)
	# Cap nonplayable third-storey flight so player cannot wander into unfinished floors.
	_box(Vector3(-3.35,3.98,3.35),Vector3(1.43,2.0,.07),false)
	for bar:int in range(7):
		_part(Vector3(-4.00+float(bar)*.21,3.98,3.35),Vector3(.034,2.0,.034),STEEL)
	_part(Vector3(-3.35,4.90,3.35),Vector3(1.43,.045,.045),STEEL)
	_box(Vector3(-.84,1.25,-.12),Vector3(.32,2.2,.23),true)
	_box(Vector3(.90,1.25,-.12),Vector3(.44,2.2,.23),true)
	_entry_joinery()
	_occupied_rooms()
	_interior_practicals()

func _ramp(x:float,a:Vector2,b:Vector2,width := 1.37) -> void:
	var from := Vector3(x,a.y,a.x)
	var to := Vector3(x,b.y,b.x)
	var middle := (from+to)*.5
	var body := StaticBody3D.new()
	add_child(body)
	body.position = middle-Vector3.UP*.028
	body.rotation.x = -atan2(b.y-a.y,b.x-a.x)
	var c:=CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size=Vector3(width,.055,(to-from).length()+.035)
	c.shape=shape
	body.add_child(c)

func _box(at:Vector3,size:Vector3,draw:bool) -> void:
	var body := StaticBody3D.new()
	body.position=at;add_child(body)
	var c:=CollisionShape3D.new()
	var shape:=BoxShape3D.new();shape.size=size;c.shape=shape;body.add_child(c)
	if draw:
		var mesh:=BoxMesh.new();mesh.size=size;mesh.material=CONCRETE
		var node:=MeshInstance3D.new();node.mesh=mesh
		body.add_child(node)

func _part(at:Vector3,size:Vector3,material:Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh=mesh
	instance.position=at
	add_child(instance)
	return instance

func _entry_joinery() -> void:
	# Two shallow concrete treads, a real cantilevered precast canopy, steel
	# diagonal supports and drifted snow give the actual entrance depth.
	_part(Vector3(0,.039,-.76),Vector3(2.35,.078,.60),CONCRETE)
	_part(Vector3(0,.075,-.32),Vector3(2.35,.15,.46),CONCRETE)
	_part(Vector3(0,2.68,-.60),Vector3(2.75,.18,1.42),CONCRETE)
	_part(Vector3(0,2.805,-.60),Vector3(2.67,.07,1.36),SNOW)
	for x:float in [-1.17,1.17]:
		var bar:=_part(Vector3(x,2.32,-.35),Vector3(.09,.90,.09),STEEL)
		bar.rotation.x = .79
		_part(Vector3(x,2.29,.048),Vector3(.19,.28,.13),STEEL)
		_part(Vector3(x*.92,.17,-.50),Vector3(.25,.07,.70),SNOW)
	_part(Vector3(0,2.49,-.48),Vector3(.55,.14,.26),STEEL)
	var lens:=StandardMaterial3D.new()
	lens.albedo_color=Color("#e5c181")
	lens.emission_enabled=true;lens.emission=Color("#eac18a");lens.emission_energy_multiplier=.72
	_part(Vector3(0,2.412,-.48),Vector3(.43,.025,.18),lens)
	_part(Vector3(0,2.36,-.069),Vector3(.88,.19,.035),STEEL)
	var plate:=Label3D.new();plate.text="ПОДЪЕЗД № 2";plate.font=FONT
	plate.position=Vector3(0,2.36,-.092);plate.rotation.y=PI
	plate.font_size=32;plate.pixel_size=.0022;plate.outline_size=0;plate.modulate=Color("#d0cec0")
	plate.shaded=true;add_child(plate)

func _occupied_rooms() -> void:
	# The author facade has true recessed window openings; add only occupied
	# room interior cards behind seven existing openings, leaving frames intact.
	for q:Vector3 in [Vector3(5.00,4.76,.46),Vector3(6.97,10.22,.46),Vector3(-5.12,7.53,.46),Vector3(-7.20,13.07,.46),Vector3(9.80,15.85,.46),Vector3(4.98,18.64,.46),Vector3(-5.13,21.42,.46)]:
		var warm:=StandardMaterial3D.new();warm.albedo_color=Color("#ac8868")
		warm.emission_enabled=true;warm.emission=Color("#f9bd77");warm.emission_energy_multiplier=.17 if int(q.y)%2==0 else .30
		_part(q,Vector3(1.05,.78,.045),warm)
		var curtain:=StandardMaterial3D.new()
		curtain.albedo_color=Color("#82715b");curtain.emission_enabled=true;curtain.emission=Color("#bc9170");curtain.emission_energy_multiplier=.07
		_part(q+Vector3(.32,0,-.045),Vector3(.22,.80,.045),curtain)

func _interior_practicals() -> void:
	var lens:=StandardMaterial3D.new()
	lens.albedo_color=Color("#dfc6a0");lens.emission_enabled=true;lens.emission=Color("#d5b584");lens.emission_energy_multiplier=.75
	# Authentic ceiling-mounted rectangular stair landing lamps.
	for q:Vector3 in [Vector3(-1.85,5.51,2.03),Vector3(-.25,2.63,3.20)]:
		_part(q,Vector3(.43,.11,.20),STEEL)
		_part(q-Vector3.UP*.066,Vector3(.36,.025,.15),lens)
	# Wall-mounted fixture above the far switchback landing; the bracket ends
	# inside the existing authored rear wall rather than floating in the air.
	_part(Vector3(-2.70,3.76,6.64),Vector3(.29,.26,.12),STEEL)
	_part(Vector3(-2.70,3.76,6.565),Vector3(.23,.18,.035),lens)
	var face:=OmniLight3D.new();face.position=Vector3(-2.70,3.70,6.45);face.light_color=Color("#f0d7b6");face.light_energy=.45;face.omni_range=3.0
	face.shadow_enabled=true;add_child(face)
	var author:=get_node_or_null("AuthorBrezhnevka")
	if not author:return
	for node in author.find_children("*","MeshInstance3D",true,false):
		var mi:=node as MeshInstance3D
		for surface:int in mi.mesh.get_surface_count():
			var base:=mi.mesh.surface_get_material(surface) as StandardMaterial3D
			if not base:continue
			var matname:=base.resource_name.to_lower()
			var normal:Texture2D
			if "concrete" in matname:normal=preload("res://assets/textures/refboard_world/dream_cast_concrete_n.png")
			elif "plaster" in matname:normal=preload("res://assets/textures/final_world/rectory_plaster_n.png")
			if normal:
				var skin:=base.duplicate() as StandardMaterial3D
				skin.normal_enabled=true;skin.normal_texture=normal;skin.normal_scale=.18
				mi.set_surface_override_material(surface,skin)
