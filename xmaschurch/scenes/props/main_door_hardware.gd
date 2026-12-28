@tool
extends RefCounted
## Common hand-made, render-only latches: same finish language, not the
## same hardware in every room. Child meshes never own collision or input.
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const IRON := preload("res://assets/materials/finish_library/forged_iron.tres")
const BRONZE := preload("res://assets/materials/finish_library/patinated_bronze.tres")
const BODY := preload("res://assets/shaders/main_door_psx.gdshader")
const PARISH_BODY := preload("res://assets/materials/temple_structure/parish_door.gdshader")
const PARISH_WOOD := preload("res://assets/textures/parish_detail_2026/parish_oak_color_rough.png")
const PARISH_WOOD_N := preload("res://assets/textures/parish_detail_2026/parish_oak_normal.png")
const PARISH_IRON := preload("res://assets/textures/finish_library/iron.png")
const PARISH_IRON_N := preload("res://assets/textures/final_world/rusty_iron_n.png")
const PARISH_ATLASES := {
	"Door_A": [preload("res://assets/textures/parish_detail_2026/door_a_parish.png"),preload("res://assets/LoafbrrAssets/GothicLikeStructures/textures/Door_A/Door_A_ORM_1k.png")],
	"Door_B": [preload("res://assets/textures/parish_detail_2026/door_b_parish.png"),preload("res://assets/LoafbrrAssets/GothicLikeStructures/textures/Door_B/Door_B_ORM_1k.png")],
	"Door_C": [preload("res://assets/textures/parish_detail_2026/door_c_parish.png"),preload("res://assets/LoafbrrAssets/GothicLikeStructures/textures/Door_C/Door_C_ORM_1k.png")],
	"Door_D": [preload("res://assets/textures/parish_detail_2026/door_d_parish.png"),preload("res://assets/LoafbrrAssets/GothicLikeStructures/textures/Door_D/Door_D_ORM_1k.png")]
}
const OAK := preload("res://assets/textures/doors/medieval_oak.png")
const OAK_N := preload("res://assets/textures/doors/medieval_oak_n.png")
static var _hardware: Dictionary = {}
static var _iron_edge: ShaderMaterial
static var _iron_base: ShaderMaterial
static var _bronze_edge: ShaderMaterial


static func _iron(tint: Color, strength: float) -> ShaderMaterial:
	var finish := IRON.duplicate() as ShaderMaterial
	finish.set_shader_parameter(&"tint", tint)
	finish.set_shader_parameter(&"relief_strength",strength)
	finish.set_shader_parameter(&"roughness_floor",.86)
	finish.set_shader_parameter(&"finish_metallic",.28)
	finish.set_shader_parameter(&"repeats_per_metre",Vector2(6.5,6.5))
	return finish


static func iron() -> ShaderMaterial:
	if not _iron_base:
		_iron_base = _iron(Color("#847a72"),.14)
	return _iron_base


static func _handle_finish(brass: bool) -> Material:
	if brass:
		if not _bronze_edge:
			_bronze_edge = BRONZE.duplicate() as ShaderMaterial
			_bronze_edge.set_shader_parameter(&"tint",Color("#ad8c59"))
			_bronze_edge.set_shader_parameter(&"roughness_floor",.81)
			_bronze_edge.set_shader_parameter(&"repeats_per_metre",Vector2(8.4,8.4))
			_bronze_edge.set_shader_parameter(&"finish_specular",.20)
		return _bronze_edge
	if not _iron_edge:
		_iron_edge = _iron(Color("#b6ada2"),.12)
	return _iron_edge


static func coat(leaf: MeshInstance3D, profile: int, frame := false, remove_old := false) -> void:
	if not is_instance_valid(leaf) or not leaf.mesh:
		return
	var palette := [Color("#af8e70"),Color("#928776"),Color("#a48d70"),
		Color("#777066"),Color("#6d7779"),Color("#786954"),Color("#72705e"),Color("#8e755a")]
	for i in leaf.mesh.get_surface_count():
		var src := leaf.get_active_material(i) as BaseMaterial3D
		if not src or not src.albedo_texture:
			continue
		# The shared bath/storage profiles stay unchanged. Only the five GLS
		# temple door styles use the UV-rebuilt atlas and new wood/iron shader.
		var family_name := src.albedo_texture.resource_path.get_base_dir().get_file()
		if profile <= 4 and PARISH_ATLASES.has(family_name):
			var pair: Array = PARISH_ATLASES[family_name]
			var parish_mat := ShaderMaterial.new()
			parish_mat.shader = PARISH_BODY
			parish_mat.resource_name = "Parish door %s / aged wood & iron" % family_name
			parish_mat.set_shader_parameter(&"finish_atlas",pair[0])
			parish_mat.set_shader_parameter(&"base_orm",pair[1])
			parish_mat.set_shader_parameter(&"use_base_relief",src.normal_enabled and src.normal_texture != null)
			if src.normal_enabled and src.normal_texture:
				parish_mat.set_shader_parameter(&"base_relief",src.normal_texture)
			parish_mat.set_shader_parameter(&"wood_scan",PARISH_WOOD)
			parish_mat.set_shader_parameter(&"wood_relief",PARISH_WOOD_N)
			parish_mat.set_shader_parameter(&"iron_scan",PARISH_IRON)
			parish_mat.set_shader_parameter(&"iron_relief",PARISH_IRON_N)
			parish_mat.set_shader_parameter(&"family",profile)
			parish_mat.set_shader_parameter(&"is_frame",frame)
			parish_mat.set_shader_parameter(&"old_pull",remove_old)
			leaf.set_surface_override_material(i,parish_mat)
			continue
		var mat := ShaderMaterial.new()
		mat.shader = BODY
		mat.resource_name = "PSX capped timber • %d" % profile
		mat.set_shader_parameter(&"base_atlas",src.albedo_texture)
		var registered := src.normal_enabled and src.normal_texture != null
		mat.set_shader_parameter(&"use_base_relief", registered)
		if registered:
			mat.set_shader_parameter(&"base_relief", src.normal_texture)
		mat.set_shader_parameter(&"grain_atlas",OAK)
		mat.set_shader_parameter(&"grain_relief",OAK_N)
		mat.set_shader_parameter(&"board_tone",palette[profile])
		mat.set_shader_parameter(&"family",profile)
		mat.set_shader_parameter(&"is_frame",frame)
		mat.set_shader_parameter(&"old_pull",remove_old)
		leaf.set_surface_override_material(i,mat)


static func dress_gls(door: Node3D, leaves: Array[Dictionary], profile: int) -> void:
	if door is MeshInstance3D:
		coat(door,profile,true)
	for spec: Dictionary in leaves:
		var leaf := spec["node"] as MeshInstance3D
		if not leaf or not leaf.mesh:
			continue
		var single := leaf.name == &"Door_A"
		coat(leaf,profile,false,single)
		var bounds := leaf.get_aabb()
		var points := _handle_point(leaf, profile, bounds)
		var x := points.x
		var y := points.y
		var brass := profile in [3,4]
		for side: float in [-1.0,1.0]:
			var face := face_at(leaf, Vector2(x+(0.057 if x<0.0 else -.057),y), side)
			var at := Vector3(x,y,face)
			if profile == 0 and side < 0.0:
				var old := leaf.get_node_or_null("Ручка") as MeshInstance3D
				if old:
					old.mesh = hardware(0,false)
					old.position = at
					old.rotation.y = PI
					old.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			else:
				add_handle(leaf,"Кольцо наружное" if profile == 0 else ("Ручка лицевая" if side>0.0 else "Ручка оборотная"),
					at,side, 0 if profile <= 1 else 1, brass)
			# No overlays across the narrow leaves' shaped panels. Only the
			# large arched stock takes the long external strap with rivets.
			if profile == 0 and side > 0.0:
				for height: float in [.60,2.33]:
					var mid_x := bounds.get_center().x + (-.114 if x>0.0 else .114)
					var mount_z := face_at(leaf,Vector2(mid_x,height),side)
					var strap := MeshInstance3D.new()
					strap.name = "Кованая наружная полоса"
					strap.mesh = hardware(3,false)
					strap.position = Vector3(mid_x,height,mount_z)
					strap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					leaf.add_child(strap)
		for existing in leaf.get_children():
			if existing is MeshInstance3D and existing.name.ends_with("_Knob"):
				existing.hide()
		var bar := leaf.get_node_or_null("Засов") as MeshInstance3D
		if bar:
			bar.material_override = iron()
			var face := face_at(leaf,Vector2(bar.position.x,bar.position.y),-1.0)
			bar.position.z = face-.028


static func _handle_point(leaf: MeshInstance3D, profile: int, fallback: AABB) -> Vector2:
	if profile == 0:
		var stored := leaf.get_node_or_null("Ручка") as MeshInstance3D
		if stored:
			return Vector2(stored.position.x,stored.position.y)
	if profile == 1:
		for candidate in leaf.get_children():
			if candidate is MeshInstance3D and candidate.name.ends_with("_Knob"):
				return Vector2(candidate.position.x,candidate.position.y)
	if leaf.name == &"Door_A":
		return Vector2(-.8802,1.1184)
	return Vector2(fallback.get_center().x, fallback.position.y+1.05)


static func face_at(leaf: MeshInstance3D, xy: Vector2, side: float) -> float:
	var z := 1.0
	var begin := Vector3(xy.x,xy.y,z*side)
	var end := Vector3(xy.x,xy.y,-z*side)
	var closest := -100.0
	for slot in leaf.mesh.get_surface_count():
		var data: Array = leaf.mesh.surface_get_arrays(slot)
		var verts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX] if data[Mesh.ARRAY_INDEX] else PackedInt32Array()
		for at in range(0,verts.size() if indices.is_empty() else indices.size(),3):
			var a := verts[at if indices.is_empty() else indices[at]]
			var b := verts[at+1 if indices.is_empty() else indices[at+1]]
			var c := verts[at+2 if indices.is_empty() else indices[at+2]]
			var point: Variant = Geometry3D.segment_intersects_triangle(begin, end, a,b,c)
			if point is Vector3:
				closest = maxf(closest,point.z*side)
	if closest > -99.0:
		return closest*side
	# No new geometry is placed on an empty panel void just because a
	# broad handle happens to overlap it. Preserve the measured stock.
	var box := leaf.get_aabb()
	return lerpf(box.position.z,box.end.z,.77 if side>0.0 else .23)


static func add_handle(host: Node3D,label: String, at: Vector3, side: float, design: int, brass: bool) -> MeshInstance3D:
	var view := MeshInstance3D.new()
	view.name=label
	view.mesh=hardware(design,brass)
	view.position=at
	view.rotation.y=0.0 if side>0.0 else PI
	view.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(view)
	return view


static func hardware(design: int, brass: bool) -> ArrayMesh:
	var key := Vector2i(design,int(brass))
	if _hardware.has(key):
		return _hardware[key]
	var open := SurfaceTool.new()
	open.begin(Mesh.PRIMITIVE_TRIANGLES)
	open.set_material(_handle_finish(brass))
	var plate := SurfaceTool.new()
	plate.begin(Mesh.PRIMITIVE_TRIANGLES)
	plate.set_material(iron())
	match design:
		0:
			_badge(plate,Vector3(0,.028,.0),Vector2(.115,.146),.016,0.82)
			_pill(open,Vector3(0,.022,.005),Vector3(0,.022,.049),.024,.018)
			_ring(open, Vector3(0,-.039,.055),Vector2(.064,.076),.014)
			for dy: float in [-.019,.075]:
				_stud(open,Vector3(0,dy,.012),.012)
		1:
			_badge(plate,Vector3.ZERO,Vector2(.071,.223),.015,.84)
			for yy: float in [-.063,.063]:
				_pill(open, Vector3(0,yy,.005),Vector3(0,yy,.047),.018,.015)
			_pill(open,Vector3(0,-.071,.049),Vector3(0,.071,.049),.014,.013)
			for yy: float in [-.093,.093]:
				_stud(open,Vector3(0,yy,.013),.009)
		2:
			_badge(plate,Vector3.ZERO,Vector2(.056,.084),.011,0.82)
			_pill(open,Vector3.ZERO,Vector3(0,0,.035),.019,.022)
			_stud(open,Vector3(0,.027,.012),.006)
		3:
			_badge(plate,Vector3(0,0,.009),Vector2(1.66,.064),.019,.43)
			for dx: float in [-.734,-.39,.36,.726]:
				_stud(open,Vector3(dx,0,.025),.013)
	var mesh := ArrayMesh.new()
	plate.generate_tangents()
	plate.commit(mesh)
	open.generate_tangents()
	open.commit(mesh)
	_hardware[key]=mesh
	return mesh


static func _badge(st: SurfaceTool, center: Vector3, size: Vector2, depth: float, bevel: float) -> void:
	var hx := size.x*.5
	var hy := size.y*.5
	var cut := minf(hx,hy)*bevel*.46
	var outline: PackedVector2Array = [Vector2(-hx+cut,-hy),Vector2(hx-cut,-hy),Vector2(hx,-hy+cut),Vector2(hx,hy-cut),
		Vector2(hx-cut,hy),Vector2(-hx+cut,hy),Vector2(-hx,hy-cut),Vector2(-hx,-hy+cut)]
	for i in 8:
		var j := (i+1)%8
		var a := center+Vector3(outline[i].x,outline[i].y,-.006)
		var b := center+Vector3(outline[j].x,outline[j].y,-.006)
		var ua := a.lerp(center,.13)+Vector3.BACK*depth
		var ub := b.lerp(center,.13)+Vector3.BACK*depth
		var n := (Vector3(outline[i].x+outline[j].x, outline[i].y+outline[j].y, .018)).normalized()
		FORM.quad(st,a,b,ub,ua,n)
		FORM.triangle(st,center+Vector3.BACK*(depth-.00522),ua,ub,Vector3.BACK,Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN)


static func _pill(st: SurfaceTool, a: Vector3, b: Vector3, r0: float, r1: float) -> void:
	var axis := a.direction_to(b)
	var x := axis.cross(Vector3.RIGHT).normalized()
	var y := axis.cross(x)
	for i in 8:
		var t := TAU * i / 8.0
		var u := TAU * (i+1) / 8.0
		var v0 := cos(t)*x+sin(t)*y
		var v1 := cos(u)*x+sin(u)*y
		FORM.quad(st,a+v0*r0,a+v1*r0,b+v1*r1,b+v0*r1,(v0+v1).normalized())
		FORM.triangle(st,b,b+v0*r1,b+v1*r1,axis,Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN)
		FORM.triangle(st,a,a+v0*r0,a+v1*r0,-axis,Vector2.ZERO,Vector2.RIGHT,Vector2.DOWN)


static func _stud(st: SurfaceTool, p: Vector3, radius: float) -> void:
	_pill(st,p-Vector3.BACK*.006,p+Vector3.BACK*radius*.55,radius,radius*.62)


static func _ring(st: SurfaceTool, mid: Vector3, radii: Vector2, cross: float) -> void:
	for i in 12:
		for j in 6:
			var ai := TAU*i/12.0
			var bi := TAU*(i+1)/12.0
			var aj := TAU*j/6.0
			var bj := TAU*(j+1)/6.0
			var outward := Vector3(cos((ai+bi)*.5)*cos((aj+bj)*.5),sin((ai+bi)*.5)*cos((aj+bj)*.5),sin((aj+bj)*.5))
			FORM.quad(st,_ring_point(mid,radii,cross,ai,aj),_ring_point(mid,radii,cross,bi,aj),
				_ring_point(mid,radii,cross,bi,bj),_ring_point(mid,radii,cross,ai,bj),outward)


static func _ring_point(mid: Vector3,radii: Vector2,cross: float,t: float,p: float) -> Vector3:
	var minor := cross*(1.0+.09*cos(5.0*t+.4))
	return mid+Vector3(cos(t)*(radii.x+minor*cos(p)),sin(t)*(radii.y+minor*cos(p)),minor*sin(p)+.008*sin(t))

