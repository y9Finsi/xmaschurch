
extends RefCounted
## Fitted PSX door family: shared low-poly zinc and iron hardware, with
## different bodies for worn apartment, utility and common exterior doors.
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const PALETTE := preload("res://scenes/dreams/dream_1/handcrafted_finish.gdshader")
const ALLOY := preload("res://assets/textures/finish_library/tin.png")
const ALLOY_NORMAL := preload("res://assets/textures/final_world/tin_n.png")
const IRON := preload("res://assets/textures/finish_library/iron.png")
const IRON_NORMAL := preload("res://assets/textures/final_world/rusty_iron_n.png")
static var _fittings_cache: Dictionary = {}

static func padded_47(door_model: Node3D) -> void:
	# PODYEZD padded leaf is one atlas. Remove only the two separate stock
	# hardware components, not the embossed upholstery or its peep hole.
	var shape := door_model.get_node_or_null("POD_ApartmentDoor") as MeshInstance3D
	if shape == null and door_model is MeshInstance3D:
		shape = door_model as MeshInstance3D
	if shape and shape.mesh:
		var arrays: Array = shape.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if not index.is_empty():
			var kept := PackedInt32Array()
			for i in range(0, index.size(), 3):
				if _old_padded_fitting(verts[index[i]]) and _old_padded_fitting(verts[index[i+1]]) and _old_padded_fitting(verts[index[i+2]]):
					continue
				kept.append(index[i])
				kept.append(index[i+1])
				kept.append(index[i+2])
			if kept.size() + 32*3 == index.size():
				arrays[Mesh.ARRAY_INDEX] = kept
				var body := ArrayMesh.new()
				body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				body.surface_set_material(0,shape.get_active_material(0))
				shape.mesh = body
				lever(shape,Vector3(-.31,1.02,-.016),0.0,false,true)


static func garage_leaf(hinge: Node3D, left: bool) -> void:
	var panel: MeshInstance3D
	for child in hinge.get_children():
		# The glTF importer makes repeated leaf names unique (e.g. Leaf2).
		if child is MeshInstance3D and str(child.name).begins_with("Leaf"):
			panel = child
			break
	if not panel or not panel.mesh:
		return
	# The GLB carries unused vertices outside each actual leaf boundary.
	# Fit using the indexed stubs for the original pulls, not the broad AABB.
	var arrays: Array = panel.mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	if index.is_empty():
		return
	var remaining := PackedInt32Array()
	for i in range(0,index.size(),3):
		if _garage_fitting(panel.transform*points[index[i]],left) and _garage_fitting(panel.transform*points[index[i+1]],left) and _garage_fitting(panel.transform*points[index[i+2]],left):
			continue
		remaining.append(index[i])
		remaining.append(index[i+1])
		remaining.append(index[i+2])
	var expected := 60 if left else 94
	# A future changed/imported asset must never be cut by these coordinates.
	if remaining.size()+3*expected != index.size():
		return
	var original := panel.get_active_material(0) as BaseMaterial3D
	arrays[Mesh.ARRAY_INDEX] = remaining
	var iron := ArrayMesh.new()
	iron.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	if original:
		var old_enamel := original.duplicate() as BaseMaterial3D
		old_enamel.roughness = maxf(.82,old_enamel.roughness)
		old_enamel.metallic_specular = .22
		iron.surface_set_material(0,old_enamel)
	panel.mesh = iron
	bow(hinge,Vector3(1.412 if left else -1.412,1.108,.006),0.0,true)


static func _garage_fitting(v: Vector3,left: bool) -> bool:
	return absf(v.x) > 1.325 and absf(v.x) < 1.638 and v.y > 1.047 and v.y < (1.176 if left else 1.493) and v.z > .004 and v.z < .068


static func _old_padded_fitting(v: Vector3) -> bool:
	return v.x >= -.341 and v.x <= -.276 and v.y >= .917 and v.y <= 1.122 and v.z >= -.054 and v.z <= .032


static func leaf(node: MeshInstance3D, depth: float = .008) -> void:
	var box := node.mesh as BoxMesh
	if not box:
		return
	var finish := node.get_active_material(0)
	node.mesh = FORM.bevel_box(box.size,depth)
	node.material_override = finish


static func lever(parent: Node3D, at: Vector3, yaw: float, mirror: bool, bronze: bool = false) -> void:
	var rig := _rig(parent,at,yaw)
	var key := "lever_%s_%s" % [str(mirror),str(bronze)]
	if _mount_cached(rig,key):
		return
	# Matching die-cast backplate, hub, shallow neck, longer flared grip.
	# Different door tints remain meaningful; hardware not gold or glossy.
	var steel := _alloy(Color("#7d7770"), true)
	var burnish := _alloy(Color("#aaa493") if bronze else Color("#98968b"),false)
	var slot := _alloy(Color("#443f36"),true)
	_box(rig,"Backplate",Vector3(0,-.042,.008),Vector3(.064,.169,.016),.010,steel)
	for y in [-.108,.029]:
		_rod(rig,"Flush screw",Vector3(0,y,.014),Vector3(0,y,.019),.004,.004,burnish,8)
		_box(rig,"Screw slot",Vector3(0,y,.0197),Vector3(.006,.0016,.0011),.0004,slot,.26)
	_rod(rig,"Spindle collar",Vector3(0,0,.012),Vector3(0,0,.033),.019,.016,steel)
	_rod(rig,"Lever neck",Vector3(0,0,.028),Vector3(0,0,.063),.014,.012,burnish)
	var side := -1.0 if mirror else 1.0
	_rod(rig,"Lever stem",Vector3(0,0,.061),Vector3(.034*side,-.002,.068),.013,.012,burnish)
	_rod(rig,"Worn lever grip",Vector3(.034*side,-.002,.068),Vector3(.102*side,-.012,.061),.012,.0095,burnish)
	_rod(rig,"Turned lever end",Vector3(.102*side,-.012,.061),Vector3(.118*side,-.015,.056),.0095,.0067,burnish)
	_rod(rig,"Lock barrel",Vector3(0,-.072,.014),Vector3(0,-.072,.023),.011,.010,steel)
	_box(rig,"Recessed keyway",Vector3(0,-.072,.0235),Vector3(.003,.011,.0014),.0007,slot)
	_bake(rig,key)


static func bow(parent: Node3D, at: Vector3, yaw: float, garage: bool = false) -> void:
	var rig := _rig(parent,at,yaw)
	var key := "bow_%s" % str(garage)
	if _mount_cached(rig,key):
		return
	var frame := _alloy(Color("#484946") if garage else Color("#646559"),true)
	var held := _alloy(Color("#67675c") if garage else Color("#8b8c80"),false)
	var span := .082 if garage else .141
	var projection := .058 if garage else .075
	var radius := .012 if garage else .014
	for y: float in [-span,span]:
		_box(rig,"Pull mounting foot",Vector3(0,y,.005),Vector3(.045,.052,.010),.007,frame)
		_rod(rig,"Fastener",Vector3(0,y-.015,.011),Vector3(0,y-.015,.014),.0037,.003,held,6)
		_rod(rig,"Pull return",Vector3(0,y,.008),Vector3(0,y,.035),radius+.002,radius,frame)
		_rod(rig,"Pull elbow",Vector3(0,y,.034),Vector3(0,y*.85,projection),radius,radius,held)
	_rod(rig,"Rolled pull",Vector3(0,-span*.85,projection),Vector3(0,span*.85,projection),radius,radius,held)
	if garage:
		_box(rig,"Forged latch plate",Vector3(.051,-.085,.012),Vector3(.118,.041,.022),.005,frame)
		_rod(rig,"Latch barrel",Vector3(.02,-.086,.03),Vector3(.091,-.086,.03),.018,.016,held)
	_bake(rig,key)


static func _mount_cached(rig: Node3D, key: String) -> bool:
	if key not in _fittings_cache:
		return false
	var part := MeshInstance3D.new()
	part.name = "CastAssembly"
	part.mesh = _fittings_cache[key]
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.add_child(part)
	return true


static func _bake(rig: Node3D,key: String) -> void:
	# All screws and stem bevels render as 2–3 material surfaces per door,
	# rather than ten independent mesh submissions. No export/import needed.
	var surfaces: Dictionary = {}
	for part: MeshInstance3D in rig.get_children():
		var mat := part.material_override
		if mat not in surfaces:
			var merged := SurfaceTool.new()
			merged.begin(Mesh.PRIMITIVE_TRIANGLES)
			surfaces[mat] = merged
		var builder: SurfaceTool = surfaces[mat]
		builder.append_from(part.mesh,0,part.transform)
		part.free()
	var result := ArrayMesh.new()
	for mat: Material in surfaces:
		var builder: SurfaceTool = surfaces[mat]
		builder.set_material(mat)
		builder.commit(result)
	_fittings_cache[key] = result
	_mount_cached(rig,key)


static func _rig(parent: Node3D, position: Vector3, yaw: float) -> Node3D:
	var rig := Node3D.new()
	rig.name = "DoorFittings"
	rig.position = position
	rig.rotation.y = yaw
	parent.add_child(rig,true)
	return rig


static func _alloy(tone: Color, cast: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PALETTE
	m.set_shader_parameter(&"finish_tex", IRON if cast else ALLOY)
	m.set_shader_parameter(&"relief_tex", IRON_NORMAL if cast else ALLOY_NORMAL)
	m.set_shader_parameter(&"base_tone",tone)
	m.set_shader_parameter(&"tiling", Vector2(2.2,2.2))
	m.set_shader_parameter(&"grain", .7 if cast else .58)
	m.set_shader_parameter(&"relief", .117 if cast else .075)
	m.set_shader_parameter(&"matte", .87 if cast else .73)
	m.set_shader_parameter(&"spec", .21 if cast else .29)
	m.set_shader_parameter(&"metal", .14 if cast else .23)
	return m


static func _box(parent: Node3D, label: String, at: Vector3, size: Vector3, bevel: float, m: Material, angle: float = 0.0) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.position = at
	part.rotation.z = angle
	part.mesh = FORM.bevel_box(size,bevel)
	part.material_override = m
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part,true)


static func _rod(parent: Node3D, label: String, a: Vector3, b: Vector3, ra: float, rb: float, m: Material, facets: int = 8) -> void:
	var part := MeshInstance3D.new()
	part.name = label
	part.position = (a+b)*.5
	part.quaternion = Quaternion(Vector3.UP, a.direction_to(b))
	var cast := CylinderMesh.new()
	cast.radial_segments = facets
	cast.rings = 0
	cast.height = a.distance_to(b)+.001
	cast.bottom_radius = ra
	cast.top_radius = rb
	part.mesh = cast
	part.material_override = m
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(part,true)

