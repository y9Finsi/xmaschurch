@tool
extends Node3D
## A bay is 3.30 m wide. Local +Z faces the courtyard, zero is the facade.
@export var bays := 11
@export var floors := 5
@export var variant := 0
@export var distant := false
@export var window_court := false
@export var tiled_street := false
## Optional open central bay into which a real stairwell is instanced.
@export var integrated_entry := false
@export var passage := false
## Authored exterior artists' geometry, opt-in per building; the functional
## entrance and tunnel keep their exact engineered openings and colliders.
@export_enum("Handmade", "Cortino long panel", "Cortino tower") var imported_style := 0
@export_range(1, 2) var imported_sections := 1
const ENTRY_HALF_WIDTH := 1.57
const ENTRY_DEPTH := 8.22
const ENTRY_HEIGHT := 5.68
const PITCH := 2.9
const BAY := 3.3
const WALL_PHOTO := preload("res://assets/materials/panelka_pack/panel_wall.tres")
const PASSAGE_PHOTO := preload("res://assets/materials/panelka_pack/tunnel_bricks.tres")
const LONG_PANEL := preload("res://assets/world_rework_art/dream_1/cortino_panelak_1.glb")
const TALL_PANEL := preload("res://assets/world_rework_art/dream_1/cortino_panelak_2.glb")
const IMPORT_FINISH := preload("res://scenes/dreams/dream_0/panel_import_finish.gdshader")
enum Finish { PLAIN, LIT, PANELKA_WALL, PANELKA_BRICK, PANELKA_STEEL, CLOSE_CONCRETE, CLOSE_STEEL }
const MODULE_ROOT := "res://assets/world_rework_art/dream_0/yard_modules/"
static var _crop_cache: Dictionary = {}
static var _skin_cache: Dictionary = {}
static var _module_cache: Dictionary = {}
var _parts := {}
var _glass := Color("202d3c")
var _snow := Color("c8d4dc")
var _trim := Color("817c70")

func _ready() -> void:
	var width := bays * BAY
	var height := 0.72 + floors * PITCH
	var concrete := [Color("958f80"), Color("8c8d83"), Color("a39586")][variant % 3] as Color
	var imported := imported_style != 0
	if passage:
		_passage_shell(width,height,concrete,imported)
	elif integrated_entry:
		_entry_shell(width, height, concrete,imported)
	elif not imported:
		_piece(Vector3(0,height*.5,-5.03),Vector3(width,height,9.94),concrete.darkened(.48), false, Finish.PANELKA_WALL)
		_piece(Vector3(0,.33,-5),Vector3(width+.08,.74,10.12),Color("57544e"), false, Finish.PANELKA_WALL)
	if imported:
		_install_imported_architecture(width,height)
		if tiled_street:
			_build_modular_front(width,height)
	# Retain the little snow cap over the engineered central opening only;
	# ordinary blocks now have their actual author's roofs/silhouettes.
	if not imported or passage or integrated_entry:
		var top_width := BAY if imported else width
		_piece(Vector3(0,height+.13,-5),Vector3(top_width+.21,.26,10.24),Color("5b5754"))
		_piece(Vector3(0,height+.32,-5),Vector3(top_width+.27,.14,10.3),_snow)
	for b in bays:
		var x := (b - (bays-1)*.5)*BAY
		var is_entry := (integrated_entry or passage) and b == int(bays * .5)
		if imported and not is_entry:
			continue
		if not distant and not is_entry:
			_piece(Vector3(x,.4,.07),Vector3(.58,.24,.03),Color("222733"))
		for level in floors:
			var y := level*PITCH + .72
			var pattern := (b*37 + level*17 + b*level*7 + variant*23) % 31
			if passage and is_entry and level == 0:
				continue
			if integrated_entry and is_entry and level < 2:
				_entry_facade_level(level, concrete.darkened(.023*(pattern%5)))
				continue
			_piece(Vector3(x,y+1.45,-.035),Vector3(BAY-.034,2.864,.074),concrete.darkened(.023*(pattern%5)), false, Finish.PANELKA_WALL)
			var stair := b == bays/2 and bays%2 == 1
			if stair and not distant and level < (2 if variant==0 else 1):
				continue
			var balcony := not stair and level>0 and b%4 in [1,2]
			var h := y + (1.02 if stair else 1.56)
			var w := 1.31 if stair else 1.87
			var lit := pattern in [0,2,5,11,14,18,22,27] or stair
			var pane := Color("d2995c") if pattern%3 else Color("84949c")
			if lit:
				pane = pane.lightened(.12) if pattern%2 else pane.darkened(.22)
			if not distant:
				_piece(Vector3(x,h,.04),Vector3(w+.16,1.59,.08),_trim, false, Finish.CLOSE_CONCRETE if level < 2 else Finish.PLAIN)
			_piece(Vector3(x,h,.09),Vector3(w,1.43,.035),pane if lit else _glass,lit)
			_piece(Vector3(x-.17,h,.12),Vector3(.072,1.46,.05),_trim)
			if distant and not window_court:
				continue
			_piece(Vector3(x+.45,h,.12),Vector3(.058,1.46,.05),_trim)
			_piece(Vector3(x,h+.4,.12),Vector3(w,.055,.055),_trim)
			_piece(Vector3(x,h-.76,.16),Vector3(w+.21,.07,.33),_snow)
			if lit and not stair:
				_piece(Vector3(x-w*.39,h,.113),Vector3(.32,1.43,.01),Color("6d5444"))
			if balcony:
				var cladding := Color("586566") if pattern%3 else Color("886254")
				_piece(Vector3(x,y+.06,.58),Vector3(2.92,.16,1.22),concrete,false,Finish.PANELKA_WALL)
				_piece(Vector3(x,y+.62,1.14),Vector3(2.86,.98,.08),cladding,false,Finish.PANELKA_STEEL)
				_piece(Vector3(x,y+1.15,1.14),Vector3(2.92,.07,.15),_snow)
				for side in [-1,1]:
					_piece(Vector3(x+side*1.4,y+.62,.56),Vector3(.07,.98,1.1),cladding,false,Finish.PANELKA_STEEL)
				for j in 5:
					_piece(Vector3(x+(j-2)*.54,y+.62,1.19),Vector3(.036,.98,.04),_trim)
	if not distant and not imported:
		for side in [-1,1]:
			_piece(Vector3(side*(width*.5-.24),height*.5,.2),Vector3(.15,height,.15),Color("535353"), false, Finish.CLOSE_STEEL)
			for level in floors:
				_piece(Vector3(side*(width*.5+.01),.72+level*PITCH,-5),Vector3(.04,.05,10),_trim)
		if variant != 0:
			_piece(Vector3(0,1.22,.19),Vector3(1.65,2.44,.22),Color("293937"))
			_piece(Vector3(0,2.54,.86),Vector3(3,.18,1.85),concrete, false, Finish.CLOSE_CONCRETE)
			_piece(Vector3(0,2.68,.86),Vector3(3,.105,1.85),_snow)
			_piece(Vector3(0,.08,.67),Vector3(2.1,.16,1.33),concrete, false, Finish.CLOSE_CONCRETE)
			_piece(Vector3(0,2.26,.32),Vector3(.54,.13,.09),Color("f6b875"),true)
	# The original physical envelope is independent of the artist's geometry.
	if not distant and not integrated_entry and not passage:
		var body := StaticBody3D.new()
		_add_solid(body, Vector3(0,height*.5,-4.94), Vector3(width,height,10.12))
		add_child(body)
	for key in _parts:
		_batch(key)
	_parts.clear()

func _passage_shell(width: float, height: float, concrete: Color, imported := false) -> void:
	var walls := StaticBody3D.new()
	add_child(walls)
	var flank := (width-BAY)*.5
	for side in [-1.,1.]:
		var center := Vector3(side*(flank+BAY)*.5,height*.5,-5)
		var size := Vector3(flank,height,10)
		if not imported:
			_piece(center,size,concrete.darkened(.35), false, Finish.PANELKA_WALL)
		_add_solid(walls,center,size)
		_piece(Vector3(side*1.625,.72,-5),Vector3(.06,1.44,10.04),Color("375256"), false, Finish.PANELKA_BRICK)
		_piece(Vector3(side*1.59,1.48,-5),Vector3(.07,.08,10.05),_trim, false, Finish.PLAIN if distant else Finish.CLOSE_CONCRETE)
		for z in [-.2,-3.3,-6.6,-9.8]:
			_piece(Vector3(side*1.54,1.76,z),Vector3(.18,3.52,.23),_trim, false, Finish.PLAIN if distant else Finish.CLOSE_CONCRETE)
		for h in [2.85,3.12]:
			_piece(Vector3(side*1.36,h,-5),Vector3(.14,.14,10),Color("503830"))
	var lid := Vector3(0, (height+3.58)*.5,-5)
	var slab := Vector3(BAY,height-3.58,10)
	_piece(lid,slab,concrete.darkened(.55), false, Finish.PANELKA_WALL)
	_add_solid(walls,lid,slab)
	for z in [.25,-5.,-9.6]:
		_piece(Vector3(0,3.47,z),Vector3(1.26,.18,.35),Color("393732"))
		_piece(Vector3(0,3.35,z),Vector3(1.13,.07,.29),Color("ffd692"),true)
		var glow := OmniLight3D.new()
		glow.name = "TunnelLamp" if z == -5. else "EntranceLight"
		glow.position = Vector3(0,2.91,z)
		glow.light_color = Color("ffbf74")
		glow.light_energy = 2.85
		glow.omni_range = 5.7
		add_child(glow)
	# Rear facade faces the old courtyard.
	for bay in bays:
		var x := (bay-(bays-1)*.5)*BAY
		if imported and absf(x) > .1:
			continue
		for floor_index in floors:
			if floor_index == 0 and absf(x)<.1:
				continue
			var y := 2.1 + floor_index*PITCH
			var lit := (bay+floor_index*3)%5 == 0
			_piece(Vector3(x,y,-10.04),Vector3(1.6,1.42,.08),Color("eca66a") if lit else _glass,lit)
			_piece(Vector3(x,y,-10.1),Vector3(.085,1.42,.08),_trim)
			_piece(Vector3(x,y-.74,-10.15),Vector3(1.78,.09,.31),_snow)


func _entry_shell(width: float, height: float, concrete: Color, imported := false) -> void:
	# Split both the geometry and collision around the occupied center bay.
	# The foyer/stair scene supplies the cavity's floors and side walls.
	var closed := StaticBody3D.new()
	closed.name = "PanelakShell"
	var dark := concrete.darkened(.48)
	var flank := (width - 2.0 * ENTRY_HALF_WIDTH) * .5
	for side in [-1.0, 1.0]:
		var x: float = side * (ENTRY_HALF_WIDTH + flank * .5)
		if not imported:
			_piece(Vector3(x,height*.5,-5.03),Vector3(flank,height,9.94),dark, false, Finish.PANELKA_WALL)
		_add_solid(closed, Vector3(x,height*.5,-4.94), Vector3(flank,height,10.12))
		if not imported:
			_piece(Vector3(x,.33,-5),Vector3(flank+.06,.74,10.12),Color("57544e"), false, Finish.PANELKA_WALL)
	var rear := 10.0 - ENTRY_DEPTH
	_piece(Vector3(0,height*.5,-ENTRY_DEPTH-rear*.5),Vector3(ENTRY_HALF_WIDTH*2.0,height,rear),dark, false, Finish.PANELKA_WALL)
	_add_solid(closed, Vector3(0,height*.5,-ENTRY_DEPTH-rear*.5),Vector3(ENTRY_HALF_WIDTH*2.0,height,rear))
	var over := height - ENTRY_HEIGHT
	_piece(Vector3(0,ENTRY_HEIGHT+over*.5,-ENTRY_DEPTH*.5),Vector3(ENTRY_HALF_WIDTH*2.0,over,ENTRY_DEPTH),dark, false, Finish.PANELKA_WALL)
	_add_solid(closed, Vector3(0,ENTRY_HEIGHT+over*.5,-ENTRY_DEPTH*.5),Vector3(ENTRY_HALF_WIDTH*2.0,over,ENTRY_DEPTH))
	# The upper sash is in the facade; roof, side skins and the old building
	# backing never cover the walkable ground opening.
	for side in [-1.0, 1.0]:
		_add_solid(closed, Vector3(side*1.14,1.39,.025),Vector3(.86,2.78,.24))
	_add_solid(closed, Vector3(0,4.23,.025),Vector3(3.30,2.90,.20))
	add_child(closed)

func _entry_facade_level(level: int, concrete: Color) -> void:
	var edge := BAY*.5-.017
	if level == 0:
		for side in [-1.0, 1.0]:
			var pier := edge-.707
			_piece(Vector3(side*(.707+pier*.5),1.58,-.035),Vector3(pier,2.02,.074),concrete, false, Finish.PANELKA_WALL)
			_piece(Vector3(side*(.707+pier*.5),.287,-.035),Vector3(pier,.57,.074),Color("57544e"), false, Finish.PANELKA_WALL)
		_piece(Vector3(0,3.109,-.035),Vector3(edge*2.,1.012,.074),concrete, false, Finish.PANELKA_WALL)
	else:
		# The jambs match the inherited landing window at (0,4.49).
		var pier := edge-.63
		for side in [-1.0, 1.0]:
			_piece(Vector3(side*(.63+pier*.5),4.49,-.035),Vector3(pier,1.38,.074),concrete, false, Finish.PANELKA_WALL)
		_piece(Vector3(0,3.709,-.035),Vector3(edge*2.,.16,.074),concrete, false, Finish.PANELKA_WALL)
		_piece(Vector3(0,5.84,-.035),Vector3(edge*2.,1.306,.074),concrete, false, Finish.PANELKA_WALL)

func _install_imported_architecture(width: float, height: float) -> void:
	if integrated_entry or passage:
		# Fit two actual wings around exactly the authored central bay. Short
		# wings crop the photo mesh longitudinally rather than squashing every
		# balcony/window; their cut face closes against the retained core.
		var wing := (width - BAY) * .5
		for side: int in [-1, 1]:
			_import_panel(Vector3(side * (BAY + wing) * .5, height * .5, -5.0),
				Vector3(wing, height, 9.94), side, "RealWestWing" if side < 0 else "RealEastWing")
		return
	var sections := imported_sections if distant else 1
	var gap := 3.2 if sections > 1 else 0.0
	var section := (width - gap * (sections-1)) / sections
	for i in sections:
		# Existing non-interactive skyline mass is now a pair of receding
		# blocks, instead of an uninterrupted flat curtain behind the shop.
		var rise := height * (1.0 if i == 0 else .86)
		_import_panel(Vector3((i - (sections-1)*.5) * (section+gap), rise*.5, -5.0 - 4.2*i),
			Vector3(section,rise,9.94), 0, "RealPanel%d" % i)


func _import_panel(center: Vector3, size: Vector3, side: int, label: String) -> void:
	# Recess the backing inside the artist's balconies so the end of one
	# single-sided scan cannot expose sky behind it. Leave structural door
	# and passage spans open: the two wings are sealed independently.
	var roof_y := size.y*(.83 if imported_style==1 else .91)
	var liner := Vector3(size.x*.89,roof_y-.14,size.z*.59)
	_piece(Vector3(center.x,roof_y*.5-.05,center.z),liner,Color("65655f"),false,Finish.PANELKA_WALL)
	# Roof follows the *roof* rather than the top of the roof vent in the
	# scan's AABB. A full-size box here would bury the photographic windows.
	var roof_at:=Vector3(center.x,roof_y-.03,center.z)
	_piece(roof_at,Vector3(size.x*.97,.12,size.z*.77),Color("8b9292"),false,Finish.CLOSE_CONCRETE)
	var vent_at := roof_at+Vector3(size.x*(.18 if variant%2==0 else -.24),.48,-1.7)
	_piece(vent_at,Vector3(2.4,.95,2.0),Color("706e64"),false,Finish.PANELKA_WALL)
	_piece(vent_at+Vector3.UP*.50,Vector3(2.57,.14,2.16),_snow)
	var source: PackedScene = TALL_PANEL if imported_style == 2 else LONG_PANEL
	var model := source.instantiate() as Node3D
	model.name = label
	add_child(model)
	var parts := model.find_children("*", "MeshInstance3D", true, false)
	if parts.is_empty():
		return
	# Clip only this runtime instance, not the bundled GLB or another dream.
	if side != 0 and imported_style == 1:
		for part: MeshInstance3D in parts:
			var bounds := part.mesh.get_aabb()
			var fraction := clampf(size.x * bounds.size.y / (size.y * bounds.size.x), .18, 1.0)
			if fraction < .995:
				_crop_wing(part,side,fraction)
	var fitted := AABB()
	var primed := false
	for part: MeshInstance3D in parts:
		var relative := model.global_transform.affine_inverse() * part.global_transform
		var bounds := relative * part.get_aabb()
		fitted = fitted.merge(bounds) if primed else bounds
		primed = true
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if distant else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		for i in part.mesh.get_surface_count():
			var old := part.get_active_material(i) as StandardMaterial3D
			if not old or not old.albedo_texture:
				continue
			var key := str(old.albedo_texture.get_instance_id())+":"+str(variant%3)+":"+str(distant)+":"+str(imported_style)
			if _skin_cache.has(key):
				part.set_surface_override_material(i,_skin_cache[key])
				continue
			var finish := ShaderMaterial.new()
			finish.shader = IMPORT_FINISH
			finish.resource_name = "Cortino photograph / real facade geometry"
			finish.set_shader_parameter(&"photo", old.albedo_texture)
			finish.set_shader_parameter(&"concrete_relief", preload("res://assets/textures/refboard_world/dream_cast_concrete_n.png"))
			finish.set_shader_parameter(&"concrete_roughness", preload("res://assets/textures/refboard_world/dream_landing_concrete_roughness.png"))
			finish.set_shader_parameter(&"roof_powder", preload("res://assets/textures/pbr_refboard/snow_powder_color_roughness.png"))
			finish.set_shader_parameter(&"stone_tone", [Color(.88,.91,.94),Color(.82,.87,.91),Color(.88,.87,.87)][variant%3])
			finish.set_shader_parameter(&"close_surface", not distant)
			finish.set_shader_parameter(&"amber_atlas", imported_style == 1)
			_skin_cache[key] = finish
			part.set_surface_override_material(i,finish)
	if not primed or fitted.size.x < .001 or fitted.size.y < .001 or fitted.size.z < .001:
		return
	model.scale = size / fitted.size
	model.position = center - fitted.get_center() * model.scale


# Every frontage uses the kit's authored multi-material GLB surfaces.
# Group modules by type rather than adding a scene/node for every window.
func _build_modular_front(_width: float,height: float) -> void:
	var pattern := {}
	for floor_index in floors:
		for bay_index in bays:
			var id := "PanelWall_Window"
			if floor_index == 0 and bay_index in [2,bays-3]:
				id = "PanelWall_Entrance"
			elif floor_index>0 and (bay_index+variant)%4 in [1,2]:
				id = "PanelWall_Balcony"
			elif (bay_index+variant)%5 == 0:
				id = "PanelWall_Window_Tiles"
			if not pattern.has(id): pattern[id] = []
			var mesh := _kit_mesh(id)
			if mesh == null: continue
			# Source modules are centred individually in Z; align the back
			# face to a single plane, not the centre of projecting balconies.
			var a := mesh.get_aabb()
			var x := (bay_index-(bays-1)*.5)*BAY
			var y := .37+floor_index*PITCH
			pattern[id].append(Transform3D(Basis.from_scale(Vector3(BAY/3.2,PITCH/2.8,1)),Vector3(x,y,.38-a.position.z)))
	for id: String in pattern:
		var mesh := _kit_mesh(id)
		if mesh==null: continue
		var m:=MultiMesh.new()
		m.transform_format=MultiMesh.TRANSFORM_3D
		m.mesh=mesh
		m.instance_count=pattern[id].size()
		for j in m.instance_count: m.set_instance_transform(j,pattern[id][j])
		var layer:=MultiMeshInstance3D.new();layer.name=id;layer.multimesh=m;add_child(layer)
	_piece(Vector3(0,.15,.44),Vector3(bays*BAY,.40,.48),Color("5c5b54"),false,Finish.PANELKA_WALL)
	_piece(Vector3(0,height-.15,.32),Vector3(bays*BAY+.12,.20,.63),_snow)

func _kit_mesh(id:String) -> Mesh:
	if _module_cache.has(id):return _module_cache[id]
	var packed:=load(MODULE_ROOT+id+".glb") as PackedScene
	if packed==null:return null
	var root:=packed.instantiate() as Node3D
	var nodes:=root.find_children("*","MeshInstance3D",true,false)
	var node:MeshInstance3D=root as MeshInstance3D if root is MeshInstance3D else (nodes[0] as MeshInstance3D if not nodes.is_empty() else null)
	var mesh:Mesh=node.mesh if node!=null else null
	root.free()
	_module_cache[id]=mesh
	return mesh


func _crop_wing(part: MeshInstance3D, side: int, fraction: float) -> void:
	var source := part.mesh
	var key := str(source.get_instance_id())+":"+str(side)+":"+str(snappedf(fraction,.00001))
	if _crop_cache.has(key):
		part.mesh = _crop_cache[key]
		return
	var bounds := source.get_aabb()
	var boundary := bounds.position.x + bounds.size.x * (fraction if side < 0 else 1.0-fraction)
	var fitted := ArrayMesh.new()
	for slot in source.get_surface_count():
		var arrays := source.surface_get_arrays(slot)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if vertices.is_empty() or normals.size() != vertices.size() or uvs.size() != vertices.size():
			return # Never replace an unfamiliar artist mesh with invalid geometry.
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var count := indices.size() if not indices.is_empty() else vertices.size()
		var written := 0
		for first in range(0,count,3):
			var polygon: Array[Dictionary] = []
			for j in 3:
				var k := indices[first+j] if not indices.is_empty() else first+j
				polygon.append({"p":vertices[k],"n":normals[k],"uv":uvs[k]})
			var clipped := _clip_plane(polygon,side,boundary)
			for j in range(1,clipped.size()-1):
				for vertex: Dictionary in [clipped[0],clipped[j],clipped[j+1]]:
					st.set_normal(vertex.n)
					st.set_uv(vertex.uv)
					st.add_vertex(vertex.p)
					written += 1
		if written == 0:
			continue
		st.set_material(source.surface_get_material(slot))
		st.index()
		st.commit(fitted)
	if fitted.get_surface_count() > 0:
		part.mesh = fitted
		_crop_cache[key] = fitted


func _clip_plane(polygon: Array[Dictionary], side: int, boundary: float) -> Array[Dictionary]:
	var output: Array[Dictionary] = []
	for j in polygon.size():
		var a := polygon[j]
		var b := polygon[(j+1)%polygon.size()]
		var ap: Vector3 = a.p
		var bp: Vector3 = b.p
		var a_in := (ap.x - boundary) * side >= 0.0
		var b_in := (bp.x - boundary) * side >= 0.0
		if a_in:
			output.append(a)
		if a_in != b_in:
			var t := (boundary-ap.x)/(bp.x-ap.x)
			output.append({"p":ap.lerp(bp,t), "uv": (a.uv as Vector2).lerp(b.uv,t), "n": (a.n as Vector3).lerp(b.n,t).normalized()})
	return output


func _add_solid(body: StaticBody3D, at: Vector3, dimensions: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = dimensions
	shape.shape = box
	shape.position = at
	body.add_child(shape)

func _piece(at: Vector3, dimensions: Vector3, color: Color, lit := false, finish := Finish.PLAIN) -> void:
	var group := Finish.LIT if lit else finish
	if not _parts.has(group):
		_parts[group] = []
	_parts[group].append([Transform3D(Basis.from_scale(dimensions),at),color])

func _batch(finish: Finish) -> void:
	var lit := finish == Finish.LIT
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_colors = true
	batch.mesh = BoxMesh.new()
	batch.instance_count = _parts[finish].size()
	for i in batch.instance_count:
		batch.set_instance_transform(i,_parts[finish][i][0])
		batch.set_instance_color(i,_parts[finish][i][1].srgb_to_linear())
	var mat: ShaderMaterial
	if finish == Finish.PANELKA_WALL:
		mat = WALL_PHOTO
	elif finish == Finish.PANELKA_BRICK:
		mat = PASSAGE_PHOTO
	elif finish == Finish.PANELKA_STEEL:
		mat = preload("res://assets/materials/panelka_pack/balcony_steel.tres")
	else:
		mat = ShaderMaterial.new()
		mat.shader = preload("res://scenes/dreams/dream_0/panel_finish.gdshader")
		mat.set_shader_parameter("lit_window",lit)
		if not lit:
			mat.set_shader_parameter(&"concrete_panel", true)
			mat.set_shader_parameter(&"powdered_paint", preload("res://assets/textures/refboard_world/dream_cast_concrete_color.png"))
		if finish == Finish.CLOSE_CONCRETE:
			mat.set_shader_parameter("detail_kind", 1)
			mat.set_shader_parameter("detail_relief", preload("res://assets/textures/refboard_world/dream_cast_concrete_n.png"))
			mat.set_shader_parameter("detail_roughness", preload("res://assets/textures/refboard_world/dream_landing_concrete_roughness.png"))
		elif finish == Finish.CLOSE_STEEL:
			mat.set_shader_parameter("detail_kind", 2)
			mat.set_shader_parameter("detail_relief", preload("res://assets/textures/panelka_pack/steel_n.png"))
	var group := MultiMeshInstance3D.new()
	group.multimesh = batch
	group.material_override = mat
	var labels := ["Panels", "Windows", "FacadePhotoPanels", "PassagePhotoBricks", "BalconySteel", "CloseConcreteDetails", "CloseSteelDetails"]
	group.name = labels[finish]
	if not distant and finish in [Finish.PANELKA_WALL, Finish.PANELKA_BRICK, Finish.PANELKA_STEEL]:
		group.set_instance_shader_parameter(&"near_surface_response", true)
	if distant or lit:
		group.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(group)
