@tool
extends MeshInstance3D
## Batch the repeated trim into one static surface per finish.

const COLUMN_TRIM := preload("res://assets/materials/temple_structure/trim.tres")
const PARISH_GLASS := preload("res://assets/materials/chapel_glass.tres")
const FINISH := preload("res://scenes/church/church_finish_catalog.gd")
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const BRONZE_FINISH := preload("res://assets/materials/finish_library/patinated_bronze.tres")
const IRON_FINISH := preload("res://assets/materials/finish_library/forged_iron.tres")
const LOCAL_FILL := preload("res://scenes/church/opaque_fixture_finish.gd")
const STONE := Color("918d8c")
const SHALE := Color("514e50")
const BRONZE := Color("ad7538")
const IRON := Color("372c34")
const SNOW := Color("d6e6f5")
const CHANDELIER := preload("res://assets/final_church_assets/iron_chandelier.glb")
const LAMP_IRON := preload("res://assets/textures/finish_library/iron.png")
const LAMP_IRON_N := preload("res://assets/textures/final_world/rusty_iron_n.png")
const LAMP_GLASS := preload("res://assets/textures/parish_detail_2026/lantern_glass_color.png")
const LAMP_GLASS_N := preload("res://assets/textures/parish_detail_2026/lantern_glass_normal.png")
const LAMP_GLASS_ORM := preload("res://assets/textures/parish_detail_2026/lantern_glass_orm.png")
const LAMP_SNOW := preload("res://assets/textures/pbr_refboard/snow_powder_color_roughness.png")
const LAMP_SNOW_N := preload("res://assets/textures/normal_pilot/snow_powder_n.png")
const SNOW_LANTERN := preload("res://assets/final_church_assets/snow_bracket_lantern.glb")
const SIDE_SCONCE := preload("res://assets/models/parish_fixture_2026/industrial_wall_sconce/industrial_wall_sconce_1k.gltf")
var _solid: Array[SurfaceTool] = []

func _ready() -> void:
	_solid.clear()
	for finish: Material in [FINISH.mineral(), BRONZE_FINISH, IRON_FINISH, FINISH.frost(), COLUMN_TRIM]:
		var batch := SurfaceTool.new()
		batch.begin(Mesh.PRIMITIVE_TRIANGLES)
		batch.set_material(finish)
		_solid.append(batch)
	_facade()
	for z in [2.0, -5.0]:
		_box(Vector3(0, 9.61, z), Vector3(.036, 3.72, .036), IRON)
	_window(Vector3(-10,2.9,0.1),1.8,3.4,true)
	_window(Vector3(12,1.85,3),2,1.5,false)
	for z in [0,-6]:
		_window(Vector3(15,1.85,z),2,1.5,true)
	var combined := ArrayMesh.new()
	for i in _solid.size():
		var batch := _solid[i]
		if i == 4:
			batch.generate_tangents()
		batch.index()
		batch.commit(combined)
	mesh = combined
	_solid.clear()
	_install_chandeliers()
	_install_lanterns()
	_install_glass_frames()


# Each modular glass mesh has a different local rectangle. Use the actual
# glass-surface corners rather than a whole imported wall's atlas bounds.
func _install_glass_frames() -> void:
	for pane: MeshInstance3D in get_parent().find_children("*", "MeshInstance3D", true, false):
		if not pane.mesh:
			continue
		for slot in pane.mesh.get_surface_count():
			if pane.get_active_material(slot) != PARISH_GLASS:
				continue
			var points: PackedVector3Array = pane.mesh.surface_get_arrays(slot)[Mesh.ARRAY_VERTEX]
			var low := Vector2(INF, INF)
			var high := -low
			for point in points:
				var p := Vector2(point.x, point.y)
				low = low.min(p)
				high = high.max(p)
			if high.x-low.x>.05 and high.y-low.y>.05:
				pane.set_instance_shader_parameter("glass_frame",Vector4(low.x,low.y,high.x,high.y))


func _install_lanterns() -> void:
	# The old 0.5 m bracket terminated well behind the real spot/omni emitter.
	# Its extended wrought profile physically joins the pier to that emitter.
	for x: float in [-2.95, 2.95]:
		var lantern := SNOW_LANTERN.instantiate() as Node3D
		lantern.name = "West portal lantern" if x < 0 else "East portal lantern"
		add_child(lantern)
		lantern.position = Vector3(x, 2.60, 12.45)
		lantern.scale = Vector3(1.0, 1.0, 1.60)
		_dress_portal_lantern(lantern)
	# A real scanned brass/iron side sconce with backplate; it replaces the
	# former painted low-poly glow box. The mount sits on the existing wall.
	var hall := SIDE_SCONCE.instantiate() as Node3D
	hall.name = "Side entry lantern"
	add_child(hall)
	hall.position = Vector3(8.60, 1.97, 3.13)
	hall.scale = Vector3.ONE * 1.70
	for view: MeshInstance3D in hall.find_children("*", "MeshInstance3D", true, false):
		for slot in view.mesh.get_surface_count() if view.mesh else 0:
			var src := view.get_active_material(slot) as BaseMaterial3D
			if not src:
				continue
			var material := src.duplicate() as BaseMaterial3D
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			material.metallic_specular = .30
			if "bulb" in src.resource_name.to_lower():
				material.emission_enabled = true
				material.emission = Color("#d49c60")
				material.emission_energy_multiplier = .38
			else:
				material.albedo_color = Color("#d9d4cd")
				material.roughness = .92
			view.set_surface_override_material(slot, material)


# The publisher's bracket model has no mesh UVs. Use local stock triplanar
# PBR maps, not a random unwrap on its curved housing. Preserve amber's
# original emission and all external Spot/OmniLight nodes and phase logic.
func _dress_portal_lantern(lantern: Node3D) -> void:
	for view: MeshInstance3D in lantern.find_children("*", "MeshInstance3D", true, false):
		if not view.mesh:continue
		for slot in view.mesh.get_surface_count():
			var source := view.get_active_material(slot) as BaseMaterial3D
			if not source:continue
			var material := source.duplicate() as StandardMaterial3D
			material.uv1_triplanar = true
			material.uv1_world_triplanar = false
			material.uv1_triplanar_sharpness = 3.8
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			material.normal_enabled = true
			match str(source.resource_name).to_lower():
				"iron":
					material.resource_name = "Portal forged iron / real rusty iron PBR"
					material.albedo_texture = LAMP_IRON
					material.albedo_color = Color("#aeb4b6")
					material.normal_texture = LAMP_IRON_N
					material.normal_scale = .29
					material.roughness_texture = LAMP_IRON
					material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
					material.roughness = .92
					material.metallic = .35
					material.metallic_specular = .25
					material.uv1_scale = Vector3.ONE*1.35
				"amber":
					material.resource_name = "Portal amber glass / antique lantern grain PBR"
					material.albedo_texture = LAMP_GLASS
					material.normal_texture = LAMP_GLASS_N
					material.normal_scale = .20
					material.roughness_texture = LAMP_GLASS_ORM
					material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
					material.roughness = .58
					material.uv1_scale = Vector3.ONE*.62
					# Keep emission color, energy, alpha and light contribution
					# exactly as the original amber glass mesh; no new light.
				"snow":
					material.resource_name = "Portal snow cap / parish powder"
					material.albedo_texture = LAMP_SNOW
					material.normal_texture = LAMP_SNOW_N
					material.normal_scale = .15
					material.roughness_texture = LAMP_SNOW
					material.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
					material.roughness = .96
					material.uv1_scale = Vector3.ONE*.80
				_:continue
			view.set_surface_override_material(slot,material)


## Keep the existing Day 0 flame control and lights while using imported geometry.
func _install_chandeliers() -> void:
	var flames := Node3D.new()
	flames.name = "CrownFlames"
	add_child(flames)
	for z: float in [2.0, -5.0]:
		var crown := CHANDELIER.instantiate() as Node3D
		crown.name = "Entrance crown" if z > 0.0 else "Sanctuary crown"
		add_child(crown)
		crown.position = Vector3(0, 5.28, z)
		crown.scale = Vector3(1.13, 1.05, 1.13)
		for part: MeshInstance3D in crown.find_children("*", "MeshInstance3D", true, false):
			var source := part.get_active_material(0) as BaseMaterial3D
			if not source:
				continue
			var mat := source.duplicate() as BaseMaterial3D
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			mat.roughness = .85
			mat.metallic_specular = .22
			if part.name == "CandleFlames":
				mat.emission_enabled = true
				mat.emission = Color("fba043")
				mat.emission_energy_multiplier = 1.65
				part.reparent(flames)
			part.set_surface_override_material(0, mat)
		# The flame meshes were reparented to their Day 0 controller and
		# retain their original emission; only real metal stays in the crown.
		LOCAL_FILL.apply_local(crown,LOCAL_FILL.CHANDELIER)


# Imported NarthexPost and Narthex arches share this exact trim atlas.
# On the reference post U runs vertically from 1 at the foot to 0 at 6m,
# V occupies the upper .0015-.3735 strip of the UV atlas. New shaft faces
# project only that strip, never the atlas' unrelated stone shapes.
func _column_uv(at: Vector3, normal: Vector3) -> Vector2:
	var chart_axis := at.z if absf(normal.x)>absf(normal.z) else at.x
	if absf(normal.y)>.80:
		return Vector2(fposmod(at.x,6.)/6., .055+fposmod(at.z,3.1)*.095)
	return Vector2(1.-fposmod(at.y,6.)/6.,.055+fposmod(chart_axis,3.1)*.095)


func _box(center: Vector3, size: Vector3, tint: Color, basis3 := Basis.IDENTITY, pillar := false) -> void:
	var slot := 0
	if tint == BRONZE:
		slot = 1
	elif tint == IRON:
		slot = 2
	elif tint == SNOW:
		slot = 3
	if pillar:
		slot = 4
	var surface := _solid[slot]
	var shortest := minf(size.x,minf(size.y,size.z))
	# Softened exposed corners on the hand-laid stone only. Don't round
	# window mullions, functional gaps, snow sheets or support rods.
	if slot in [0,4] and shortest >= .18:
		var softened := FORM.bevel_box(size, minf(.013, shortest*.065))
		var arrays := softened.surface_get_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		for i in points.size():
			surface.set_normal(basis3 * normals[i])
			surface.set_color(tint)
			var at := center + basis3 * points[i]
			if pillar:
				surface.set_uv(_column_uv(at,basis3*normals[i]))
			surface.add_vertex(at)
		return
	for axis in 3:
		var normal := Vector3.ZERO
		normal[axis] = 1
		var u := Vector3.ZERO
		u[(axis+1)%3] = 1
		var v := normal.cross(u)
		for side in [-1.0,1.0]:
			var n: Vector3 = normal*side
			var t: Vector3 = u*side
			surface.set_normal(basis3*n)
			surface.set_color(tint)
			for corner in [n-t-v,n-t+v,n+t+v,n-t-v,n+t+v,n+t-v]:
				var at: Vector3 = center+basis3*(corner*size*0.5)
				if pillar:
					surface.set_uv(_column_uv(at,basis3*n))
				surface.add_vertex(at)

func _beam(a: Vector3, b: Vector3, width: float, depth: float, tint: Color) -> void:
	var direction := (b-a).normalized()
	var up := Vector3.BACK if absf(direction.y)>0.99 else Vector3.UP
	_box((a+b)*0.5,Vector3(depth,width,a.distance_to(b)+0.008),tint,Basis.looking_at(direction,up))

func _facade() -> void:
	for s in [-1,1]:
		for x in [3,6]:
			var height := 18.0 if x == 3 else 6.0
			for y in [0.35,height-0.22]:
				_box(Vector3(x*s,y,12),Vector3(1.22,0.38,1.22),SHALE)
				_box(Vector3(x*s,y+0.215,12),Vector3(1.28,0.085,1.28),SNOW)
		for z in [-6,0]:
			# Clustered shafts carry each bay of the vault.
			for offset in [-0.18,0.0,0.18]:
				_box(Vector3(s*5.78,3,z+offset),Vector3(0.34,6,0.16),STONE,Basis.IDENTITY,true)
			for y in [0.32,5.72]:
				_box(Vector3(s*5.75,y,z),Vector3(0.55,0.42,0.75),SHALE)
				_box(Vector3(s*5.75,y+0.23,z),Vector3(0.62,0.1,0.82),STONE,Basis.IDENTITY,true)
		for z in [-12.22,6.18]:
			_beam(Vector3(0,18,z),Vector3(6.25*s,11.75,z),0.22,0.29,SHALE)
			_beam(Vector3(0,18.12,z),Vector3(6.25*s,11.87,z),0.07,0.32,SNOW)
		_beam(Vector3(3*s,9,12.18),Vector3(6.3*s,5.7,12.18),0.19,0.29,SHALE)
		_beam(Vector3(3*s,9.12,12.18),Vector3(6.3*s,5.82,12.18),0.075,0.31,SNOW)
		_box(Vector3(s*6,6,9),Vector3(0.43,0.3,6.55),SHALE)
		_box(Vector3(s*6,6.16,9),Vector3(0.5,0.07,6.6),SNOW)
		_box(Vector3(s*6,12.57,-3),Vector3(0.74,0.09,18.45),SNOW)
		_box(Vector3(s*5.79,5.98,-3),Vector3(0.28,0.18,18),SHALE)
	for y in [6.0,12.0,17.85]:
		_box(Vector3(0,y,12.18),Vector3(7.05,0.31,0.58),SHALE)
		_box(Vector3(0,y+0.18,12.18),Vector3(7.14,0.09,0.66),SNOW)
		_box(Vector3(0,y-0.12,12.47),Vector3(6.98,0.043,0.04),BRONZE)
	for z in [-9.2,3.2]:
		_beam(Vector3(6,5.6,z),Vector3(15.3,3.53,z),0.22,0.3,SHALE)
		_beam(Vector3(6,5.74,z),Vector3(15.3,3.67,z),0.07,0.33,SNOW)
	for z in [-3.2,3.2]:
		_beam(Vector3(-6,9,z),Vector3(-10.3,5.775,z),0.22,0.3,SHALE)
		_beam(Vector3(-6,9.14,z),Vector3(-10.3,5.915,z),0.07,0.33,SNOW)
	for z in [-9,3]:
		_box(Vector3(15,1.8,z),Vector3(0.54,3.6,0.54),SHALE)
	_box(Vector3(15,3.6,-3),Vector3(0.54,0.3,12.65),SHALE)
	_box(Vector3(-10,6,0),Vector3(0.54,0.3,6.65),SHALE)
	_box(Vector3(0,18,-3),Vector3(0.21,0.16,18.5),SHALE)

func _window(c: Vector3, w: float, h: float, side: bool) -> void:
	var frame := Basis(Vector3.UP,PI/2) if side else Basis.IDENTITY
	for sign_x in [-1,1]:
		_box(c+frame.x*sign_x*w*0.5,Vector3(0.14,h,0.48),STONE,frame,true)
		_box(c+frame.y*sign_x*h*0.5,Vector3(w+0.4,0.16,0.54),STONE,frame,true)
	_box(c,Vector3(0.085,h,0.2),STONE,frame,true)
	_box(c,Vector3(w,0.09,0.18),STONE,frame,true)
	_box(c+Vector3.UP*(h/2+0.1),Vector3(w+0.44,0.06,0.6),SNOW,frame)

