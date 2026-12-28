@tool
extends Node3D
## Low, shared estate dressing. Coordinates are physical Yard world metres;
## WindowView may instance the SAME scene, transformed into aperture space.
## No global lighting, random asset generation, or changes to the story lane.
const LAYOUT := preload("res://scenes/dreams/dream_0/v8_site_layout.gd")
# GGBotNet PSX Style Cars, official CC0 author meshes and albedo atlases.
# All four wrappers fit the existing parked-car collision envelope.
const PARKED_CARS := [
	preload("res://assets/models/ggbot_psx_style_cars/car01_wagon_snow_blue.tscn"),
	preload("res://assets/models/ggbot_psx_style_cars/car01_wagon_snow_gray.tscn"),
	preload("res://assets/models/ggbot_psx_style_cars/car03_hatch_red.tscn"),
	preload("res://assets/models/ggbot_psx_style_cars/car05_sedan_green.tscn")
]
const BENCH := preload("res://assets/world_rework_art/final_rooms/bench.glb")
const TREE := preload("res://assets/models/winter_cemetery/Tree_Dead_01.glb")
# Genuine, complete RetroWorld birches. Their author atlas contains one
# bare silhouette and two leafy branch cards; keep the exact authored
# bark + branch topology and remap only the leafy UV islands.
const BIRCHES := [
	preload("res://assets/retroworld/3D_Retro_World 0.01/GLTF/Vegetation/Trees/Birch_A.glb"),
	preload("res://assets/retroworld/3D_Retro_World 0.01/GLTF/Vegetation/Trees/Birch_B.glb"),
	preload("res://assets/retroworld/3D_Retro_World 0.01/GLTF/Vegetation/Trees/Birch_C.glb")
]
static var _winter_mesh_cache: Dictionary = {}
static var _winter_card_counts: Dictionary = {}

const BIN := preload("res://assets/world_rework_art/dream_0/yard_modules/TrashContainer.glb")
const DRIFT := preload("res://assets/world_rework_art/final_rooms/yard_drift.glb")
const BRANCH := preload("res://assets/world_rework_art/final_rooms/yard_branch.glb")
const PALLET := preload("res://assets/world_rework_art/final_rooms/pallet.glb")
const FIREWOOD := preload("res://assets/world_rework_art/final_rooms/firewood.glb")
const COMPACT := preload("res://assets/textures/pbr_refboard/snow_compacted_color_roughness.png")
const COMPACT_NORMAL := preload("res://assets/textures/normal_pilot/snow_compacted_n.png")
const STEEL := preload("res://assets/materials/panelka_pack/balcony_steel.tres")
const WOOD := preload("res://assets/materials/grounds/yard_wood.tres")
const PATH_CODE := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_burley, specular_disabled;
uniform sampler2D snow_map : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D snow_relief : hint_normal, repeat_enable, filter_linear_mipmap;
void fragment() {
	vec3 compact = texture(snow_map,UV).rgb;
	ALBEDO = clamp(compact * vec3(0.82,0.87,0.94), vec3(0.14), vec3(0.72));
	ROUGHNESS = 0.96;
	NORMAL_MAP = texture(snow_relief,UV).rgb;
	NORMAL_MAP_DEPTH = 0.33;
	ALPHA = COLOR.a * 0.68;
}
"""
var _routes := 0
var _instances := 0
var _solids := 0
var _clearance := 1000.0
var _path_material: ShaderMaterial
var _cloth: StandardMaterial3D
var _dark_cloth: StandardMaterial3D

func _ready() -> void:
	# Generated children are transient room instances; no tools write to disk.
	if get_node_or_null("NorthWest") != null: return
	var shade := Shader.new()
	shade.code = PATH_CODE
	_path_material = ShaderMaterial.new()
	_path_material.shader = shade
	_path_material.set_shader_parameter("snow_map", COMPACT)
	_path_material.set_shader_parameter("snow_relief", COMPACT_NORMAL)
	_cloth = _linen(Color("#8d9496"))
	_dark_cloth = _linen(Color("#77736d"))
	_north_west()
	_north_east()
	_gate_west()
	_gate_east()
	_long_west()
	_v8_walks()
	set_meta("detail_instances", _instances)
	set_meta("collision_shapes", _solids)
	set_meta("path_strips", _routes)
	set_meta("minimum_story_lane_clearance", _clearance)
	set_meta("winter_birch_variants", _winter_mesh_cache.size())
	set_meta("winter_branch_card_remaps", _winter_card_counts.duplicate())


func _zone(label: String) -> Node3D:
	var zone := Node3D.new()
	zone.name = label
	add_child(zone)
	return zone

func _north_west() -> void:
	var z := _zone("NorthWest")
	# A bent, trampled footpath around the existing old tree at (1,95).
	_path(z, "ApartmentWestWalk", [Vector2(-4.2,94.3),Vector2(-2.2,94.4),Vector2(.3,93.7),Vector2(3.2,93.8),Vector2(6.7,95.0)], .48)
	_bench(z,"SeatBySnowA",Vector3(-2.65,.008,96.45),PI,1.12)
	_bench(z,"SeatBySnowB",Vector3(5.2,.008,96.4),PI-.18,1.02)
	_tree(z,"OldBirch",Vector3(-4.65,.0,95.6),1.42,.78)
	_tree(z,"YoungVolunteer",Vector3(6.15,.0,94.10),.98,-.52)
	_drift(z,"PlowBySeat",Vector3(-2.2,-.04,97.3),Vector3(.88,.52,.67),.12)
	_drift(z,"SnowAgainstPlanting",Vector3(5.30,-.04,97.25),Vector3(.72,.60,.65),-.21)
	_bush(z,"ScrubWest",Vector3(-4.5,0,96.65),.37,1.3)
	_bush(z,"ScrubInner",Vector3(3.94,0,95.8),.30,-.85)

func _north_east() -> void:
	var z := _zone("NorthEast")
	# Residential seating turns toward the existing sports ground, but the
	# furniture never crosses its surrounding boards at x 10..25, z 84.8..90.4.
	_path(z,"ApartmentEastWalk",[Vector2(25.75,94.4),Vector2(27.5,93.75),Vector2(29,94.2),Vector2(30.3,95.0)],.49)
	_bench(z,"FacingNeighbour",Vector3(28.35,.008,96.1),PI+.14,1.08)
	_tree(z,"WinterPioneer",Vector3(30.65,0,96.6),1.48,-1.12)
	_bush(z,"ByOldLime",Vector3(26.55,0,96.7),.30,.3)
	_bush(z,"AtEndOfWalk",Vector3(30.8,0,93.9),.43,-.7)
	_drift(z,"FenceSnowReturn",Vector3(25.12,-.04,95.9),Vector3(.58,.42,.52),.15)
	_drift(z,"TerraceSnow",Vector3(30.2,-.04,97.2),Vector3(.73,.65,.56),-.8)

func _gate_west() -> void:
	var z := _zone("GateWest")
	# The two wings now meet. Keep the seating pocket clear of the arch.
	_tree(z,"SlotBirchA",Vector3(-7.52,0,70.38),1.20,.35)
	_tree(z,"SlotBirchB",Vector3(-6.40,0,85.10),.95,-.94)
	_bench(z,"QuietBenchSouth",Vector3(-2.2,.008,72.05),PI+.18,1.0)
	_tree(z,"FarSideOfArch",Vector3(-.25,0,83.3),1.21,.56)
	_bush(z,"ArchPlanting",Vector3(-2.5,0,83.4),.37,1.9)

func _gate_east() -> void:
	var z := _zone("GateEast")
	# A small domestic drying corner backing onto the housing and separated
	# from the existing rink by a short, real waist-level railing.
	_path(z,"EastByRink",[Vector2(28.0,83.65),Vector2(28.4,86.25),Vector2(28.2,90.85),Vector2(28.7,93.0)],.46)
	_tree(z,"CourtEndLime",Vector3(30.6,0,84.25),1.19,.46)
	_tree(z,"CourtCornerBirch",Vector3(30.9,0,91.7),1.40,-1.07)
	_bench(z,"RinkObserver",Vector3(27.25,.008,87.6),PI*.5-.05,1.09)
	_bin(z,"CaretakerBin",Vector3(31.3,.014,92.9),.14,.86)
	_drift(z,"RinkEndBank",Vector3(26.8,-.04,84.2),Vector3(.63,.36,.62),.1)
	_drift(z,"CaretakerPlow",Vector3(31,-.04,94.0),Vector3(.65,.47,.54),PI*.5)
	_bush(z,"RinkShrub",Vector3(31,0,87.3),.33,.75)
	_laundry(z,"SharedDryingRack",Vector3(30.5,0,86.8),Vector3(30.6,0,89.55),true)

func _long_west() -> void:
	var z := _zone("LongWest")
	# The old garage drive ends in a working apron facing the existing doors.
	_path(z,"ServiceFootpathSouth",[Vector2(-2.1,38.25),Vector2(-2.55,40),Vector2(-2.45,42.25)],.58)
	_path(z,"NeighbourWalkNorth",[Vector2(-2.05,44.9),Vector2(-2.8,48.1),Vector2(-3.45,51.25),Vector2(-3.1,54.0),Vector2(-2.6,58.4),Vector2(-2.25,62.6)],.55)
	# Same service props, now in the released former kiosk footprint.
	_tree(z,"ServiceLime",Vector3(-6.1,0,43.5),1.32,-.1)
	_bench(z,"ServiceSeat",Vector3(-4.62,.008,37.65),PI*.5,1.0)
	_bin(z,"SnowWasteBin",Vector3(-6.15,.014,40.5),-.11,.90)
	var pallet := _prop(z,"ServicePallet",PALLET,Vector3(-6.20,0,37.85),Vector3(.35,.34,.35),-.10,Vector3(4,.26,4),Vector3(0,.14,0))
	if pallet != null:
		_prop(z,"StackedWood",FIREWOOD,Vector3(-6.19,.225,37.78),Vector3(.9,.85,.82),.12,Vector3(.73,.45,.97),Vector3(0,.23,0))
	_drift(z,"WestSnowbankSouth",Vector3(-6.25,-.04,38.65),Vector3(.50,.45,.63),PI*.5)
	_tree(z,"WalkBirchOne",Vector3(-5.7,0,46.6),1.52,1.4)
	_bench(z,"NeighbourSeat",Vector3(-5,.008,48.25),PI*.5-.11,1.12)
	_bush(z,"SnowySideGrowth",Vector3(-6.1,0,50.75),.36,.1)
	_drift(z,"SeatSnowBack",Vector3(-6.3,-.05,48.6),Vector3(.69,.46,.66),PI*.5)
	# The actual existing laundry line is east of this pocket (x 2..7,z58).
	# The second courtyard rack is rotated and further west, with only 1 sheet.
	_laundry(z,"SideDryingRack",Vector3(-6.15,0,54.3),Vector3(-4.8,0,57.85),false)
	_tree(z,"LaundryLime",Vector3(-6.3,0,58.9),1.46,-1.34)
	_bush(z,"FenceScrub",Vector3(-6.48,0,59.7),.37,.46)
	_drift(z,"LaundryPlow",Vector3(-6.35,-.04,56.15),Vector3(.66,.38,.48),PI*.5)
	_bench(z,"LampFacingSeat",Vector3(-1.2,.008,61.25),-PI*.5-.18,1.02)
	_tree(z,"CornerWinterTree",Vector3(-.8,0,66.75),1.22,-.3)
	_drift(z,"CornerPlow",Vector3(-1.55,-.03,66.5),Vector3(.62,.44,.60),.32)

func _v8_walks() -> void:
	var z := _zone("V8CourtyardPaths")
	_path(z,"EntranceToArch",LAYOUT.MAIN_WALK.slice(0,6),.82)
	_path(z,"SecondCourtyard",LAYOUT.MAIN_WALK.slice(5,12),1.08)
	_path(z,"PathToWestSeats",LAYOUT.FIRST_COURT_SEATS,.56)
	_path(z,"PlayCourtLoop",LAYOUT.SECOND_COURT_CUT,.66)
	_path(z,"SnowCut",LAYOUT.PLAYCOURT_LOOP,.68)
	_path(z,"LeisurePath",LAYOUT.PLAYCOURT_LEISURE,.60)
	_path(z,"WestServiceWalk",LAYOUT.UTILITY_WALK,.62)
	_path(z,"ToShop",LAYOUT.SHOP_VIA_ARCH.slice(10),.85)
	_path(z,"GarageApron",LAYOUT.GARAGE_WEST_WALK,.76)
	_bench(z,"PorchNeighbourSeat",LAYOUT.PORCH_BENCH,PI,1.08)
	_bench(z,"DryingCornerSeat",Vector3(-1.9,.008,62.1),PI,.97)
	# Same four authored locations/yaws; full-size visual and measured physical envelopes.
	var parking_sites := [[Vector3(22.45,.01,94.30),PI*.51],[Vector3(26.78,.01,94.30),PI*.53],[Vector3(25.9,.01,29.25),-.07],[Vector3(36.15,.01,29.70),.45]]
	for i in parking_sites.size():
		var site: Array = parking_sites[i]
		# Wagons are 3.976m long at full scale; their 4.08m bounds leave a real gap.
		var hull := Vector3(1.80,1.42,4.08 if i < 2 else 4.40)
		_prop(z,"ParkedCar%d"%z.get_child_count(),PARKED_CARS[i],site[0],Vector3.ONE,site[1],hull,Vector3(.045,.71,.024))


func _lane_clearance(point: Vector3) -> float:
	return LAYOUT.clearance(point)


func _solid(parent: Node3D, size: Vector3, center: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = "PhysicalEnvelope"
	body.position = center
	parent.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	_solids += 1

func _prop(zone: Node3D, label: String, asset: PackedScene, at: Vector3, amount: Vector3, angle: float, hull := Vector3.ZERO, center := Vector3.ZERO) -> Node3D:
	var radius := .0
	if hull != Vector3.ZERO: radius = Vector2(hull.x * amount.x, hull.z * amount.z).length() * .5
	var clear := _lane_clearance(at) - radius
	if clear < 1.0:
		push_warning("Estate detail rejected to preserve story path: %s (%f m)" % [label,clear])
		return null
	if hull != Vector3.ZERO: _clearance = minf(_clearance, clear)
	var model := asset.instantiate() as Node3D
	model.name = label
	model.position = at
	model.rotation.y = angle
	model.scale = amount
	zone.add_child(model)
	# These source props are mostly visuals. Disable any duplicate embedded
	# physics first and bind one real, measured modest envelope to solids only.
	for imported in model.find_children("*","CollisionObject3D",true,false):
		imported.collision_layer = 0
		imported.collision_mask = 0
	if hull != Vector3.ZERO: _solid(model, hull, center)
	_instances += 1
	return model

func _bench(zone: Node3D, label: String, p: Vector3, angle: float, s: float) -> void:
	_prop(zone,label,BENCH,p,Vector3.ONE*s,angle,Vector3(1.13,.85,.47),Vector3(0,.425,0))

func _bin(zone: Node3D, label: String, p: Vector3, angle: float, s: float) -> void:
	_prop(zone,label,BIN,p,Vector3.ONE*s,angle,Vector3(1.45,1.12,.95),Vector3(0,.66,0))

func _uv_root(roots: PackedInt32Array, vertex: int) -> int:
	while roots[vertex] != vertex:
		vertex = roots[vertex]
	return vertex

func _bare_card_uv(arrays: Array, variant: int) -> Array:
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var roots := PackedInt32Array()
	roots.resize(uv.size())
	for i in uv.size(): roots[i] = i
	for i in range(0,indices.size(),3):
		var r := _uv_root(roots,indices[i])
		roots[_uv_root(roots,indices[i+1])] = r
		roots[_uv_root(roots,indices[i+2])] = r
	# All 350 / 425 / 442 original branch islands remain disconnected by
	# triangle topology. Their UV bounding boxes identify exactly three author
	# atlas cells: bare top-left, leafy lower-left, leafy lower-right.
	var bounds: Dictionary = {}
	for i in uv.size():
		var root_id := _uv_root(roots,i)
		var lohi: Vector4 = bounds.get(root_id,Vector4(uv[i].x,uv[i].y,uv[i].x,uv[i].y))
		lohi.x = minf(lohi.x,uv[i].x)
		lohi.y = minf(lohi.y,uv[i].y)
		lohi.z = maxf(lohi.z,uv[i].x)
		lohi.w = maxf(lohi.w,uv[i].y)
		bounds[root_id] = lohi
	var converted := 0
	var preserved := 0
	for key in bounds:
		var extents: Vector4 = bounds[key]
		if extents.y > .43: converted += 1
		else: preserved += 1
	for i in uv.size():
		var box: Vector4 = bounds[_uv_root(roots,i)]
		# Both original bare cards and converted summer cards stay inside the
		# exact bare atlas tile, padded before the next alpha leaf island (> .52).
		# The original branch ends around v=.492, so this retains its full mask.
		var cell := Vector2((uv[i].x-box.x)/maxf(.001,box.z-box.x),(uv[i].y-box.y)/maxf(.001,box.w-box.y))
		uv[i] = Vector2(.006,.002) + cell.clamp(Vector2.ZERO,Vector2.ONE)*Vector2(.502,.501)
	arrays[Mesh.ARRAY_TEX_UV] = uv
	_winter_card_counts[variant] = {"remapped":converted,"already_bare":preserved}
	return arrays

func _get_winter_birch(variant: int) -> ArrayMesh:
	if _winter_mesh_cache.has(variant): return _winter_mesh_cache[variant]
	var root := (BIRCHES[variant] as PackedScene).instantiate()
	var candidates := root.find_children("*","MeshInstance3D",true,false)
	if root is MeshInstance3D: candidates.append(root)
	var original: Mesh
	for item in candidates:
		var mi := item as MeshInstance3D
		# Source C swaps the LOD labels. Identify the actual bark + branch
		# surfaces rather than trusting LOD0: the billboard has one surface.
		if mi.mesh != null and mi.mesh.get_surface_count() == 2:
			var first := mi.mesh.surface_get_material(0)
			var second := mi.mesh.surface_get_material(1)
			if first != null and second != null and first.resource_name.contains("Bark") and second.resource_name.contains("Branch"):
				original = mi.mesh
				break
	if original == null:
		root.free()
		push_warning("Missing author bark/branch model for estate winter birch %d" % variant)
		return null
	var winter := ArrayMesh.new()
	winter.resource_name = "Authored RetroWorld Birch %s — winter UV only" % ["A","B","C"][variant]
	for i in original.get_surface_count():
		var arrays := original.surface_get_arrays(i)
		var mat := original.surface_get_material(i) as StandardMaterial3D
		if i == 1: arrays = _bare_card_uv(arrays,variant)
		winter.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if mat != null:
			var finish := mat.duplicate() as StandardMaterial3D
			# RetroWorld COLOR_0 encodes vegetation/wind masks (mostly green
			# channels), not painted bark. Native glTF import treats it as
			# diffuse vertex tint and causes green leafless branches in winter.
			# Ignore this channel for BOTH bark and cards. Preserve atlas alpha,
			# photographic surface detail, all author branch geometry and UVs.
			finish.vertex_color_use_as_albedo = false
			finish.albedo_color = Color(.83,.82,.80,1.0) if i == 0 else Color(.82,.83,.84,1.0)
			if i == 1:
				finish.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				finish.alpha_scissor_threshold = .21
				finish.cull_mode = BaseMaterial3D.CULL_DISABLED
				finish.roughness = .92
				finish.metallic = 0.0
				finish.metallic_specular = .20
			winter.surface_set_material(i,finish)
	_winter_mesh_cache[variant] = winter
	root.free()
	return winter

func _winter_plant(zone: Node3D,label: String,p: Vector3,s: float,angle: float,underbrush: bool) -> void:
	var radius := 0.0 if underbrush else .0813*s
	var clear := _lane_clearance(p)-radius
	if clear < 1.0:
		push_warning("Winter plant rejected to preserve story path: %s" % label)
		return
	var variant := posmod(hash(label), 3)
	var winter := _get_winter_birch(variant)
	if winter == null: return
	var group := Node3D.new()
	group.name = label
	group.position = p
	group.rotation.y = angle
	group.scale = Vector3.ONE*s
	zone.add_child(group)
	var tree := MeshInstance3D.new()
	tree.name = "AuthorWinterBirch"
	tree.mesh = winter
	# The source is a tall, c.12m mature birch. Compact urban saplings fit
	# each old footprint; the narrow gateway slot's crown stays especially slim.
	if underbrush:
		tree.scale = Vector3(.38,.17,.38)
		tree.rotation.z = .08*sin(angle*2.7)
	else:
		var horizontal := .155 if zone.name == "GateWest" else .25
		tree.scale = Vector3(horizontal,.35,horizontal)
	tree.position.y = -winter.get_aabb().position.y*tree.scale.y
	group.add_child(tree)
	_instances += 1
	if not underbrush:
		_solid(group,Vector3(.115,1.7,.115),Vector3(0,.85,0))
		_clearance = minf(_clearance,clear)

func _tree(zone: Node3D, label: String, p: Vector3, s: float, angle: float) -> void:
	# Leave one actual felled/dead trunk by the old service yard as evidence of
	# tree care. All residential pockets get genuine branching winter birches.
	if label == "ServiceLime":
		_prop(zone,label,TREE,p,Vector3.ONE*s,angle,Vector3(.115,1.7,.115),Vector3(0,.85,0))
		return
	_winter_plant(zone,label,p,s,angle,false)

func _bush(zone: Node3D, label: String, p: Vector3, s: float, angle: float) -> void:
	# Same source atlas but low, wide silhouettes and zero collision. No stump
	# duplicates and no summer billboard.
	_winter_plant(zone,label,p,s,angle,true)

func _drift(zone: Node3D, label: String, p: Vector3, amount: Vector3, angle: float) -> void:
	_prop(zone,label,DRIFT,p,amount,angle)

func _linen(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = .96
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

func _bar(zone: Node3D,label: String,a: Vector3,b: Vector3,diameter: float,material: Material,collider := false) -> Node3D:
	var middle := (a+b)*.5
	var len := a.distance_to(b)
	var direction := (b-a).normalized()
	var mesh := CylinderMesh.new()
	mesh.top_radius = diameter*.5
	mesh.bottom_radius = diameter*.5
	mesh.height = len
	mesh.radial_segments = 8
	mesh.rings = 0
	mesh.material = material
	var pole := MeshInstance3D.new()
	pole.name = label
	pole.mesh = mesh
	pole.position = middle
	pole.quaternion = Quaternion(Vector3.UP,direction)
	zone.add_child(pole)
	_instances += 1
	if collider:
		_solid(pole,Vector3(diameter,len,diameter),Vector3.ZERO)
		_clearance = minf(_clearance,_lane_clearance(middle)-diameter*.5)
	return pole

func _sheet(zone: Node3D, label: String,at: Vector3, along: Vector3,w: float,h: float, mat: Material) -> void:
	# A folded bit of old linen, geometrical ripples, two sides visible, no
	# physics (cloth pushes through, doesn't stop the capsule).
	var across := Vector3(-along.z,0,along.x)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in 5:
		for col in 6:
			var u := float(col)/6.
			var v := float(row)/5.
			var u2 := float(col+1)/6.
			var v2 := float(row+1)/5.
			for uv: Vector2 in [Vector2(u,v),Vector2(u,v2),Vector2(u2,v),Vector2(u2,v),Vector2(u,v2),Vector2(u2,v2)]:
				var fall := h * uv.y * (1.0-.025*sin(uv.x*PI*3.0))
				var fold := (.016+.045*uv.y)*sin(uv.x*PI*5.0+uv.y*.6)
				st.set_uv(uv)
				st.add_vertex(at+along*((uv.x-.5)*w)-Vector3.UP*fall+across*fold)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = st.commit()
	mi.material_override = mat
	zone.add_child(mi)
	_instances += 1

func _laundry(zone: Node3D,label: String,a: Vector3,b: Vector3,two_sheets: bool) -> void:
	var rack := Node3D.new()
	rack.name = label
	zone.add_child(rack)
	var along := (b-a).normalized()
	var across := Vector3(-along.z,0,along.x)
	var height := 1.94
	for i: int in [0,1]:
		var p := a if i == 0 else b
		_bar(rack,"Upright%d"%i,p,p+Vector3.UP*height,.07,STEEL,true)
		_bar(rack,"Crossarm%d"%i,p+Vector3.UP*height+across*.31,p+Vector3.UP*height-across*.31,.053,STEEL)
	for j: int in [0,1]:
		var offset := across*(.25 if j == 0 else -.25)
		var prev := a+offset+Vector3.UP*(height-.02)
		for step in 1+8:
			if step == 0: continue
			var t := float(step)/8.
			var curr := a.lerp(b,t)+offset+Vector3.UP*(height-.02-.14*sin(t*PI))
			_bar(rack,"Wire%d_%d"%[j,step],prev,curr,.012,STEEL)
			prev = curr
	_sheet(rack,"ForgottenLinen",a.lerp(b,.39)+across*.25+Vector3.UP*(height-.15),along,.82,.59,_cloth)
	if two_sheets:
		_sheet(rack,"SmallTowel",a.lerp(b,.69)-across*.25+Vector3.UP*(height-.13),along,.49,.43,_dark_cloth)

func _path(zone: Node3D,label: String, points: Array, half_width: float) -> void:
	var centers: Array[Vector2] = []
	for i in points.size()-1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i+1]
		var divisions := maxi(2,ceili(a.distance_to(b)*1.6))
		for j in divisions:
			centers.append(a.lerp(b,float(j)/divisions))
	centers.append(points[-1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rows: Array[Array] = []
	for i in centers.size():
		var a := centers[maxi(0,i-1)]
		var b := centers[mini(centers.size()-1,i+1)]
		var along := (b-a).normalized()
		var lateral := Vector2(-along.y,along.x)
		var variability := 1.0+.11*sin(float(i)*2.19)+.07*sin(float(i)*.83)
		var end_fade := clampf(minf(i*.63,(centers.size()-1-i)*.63),0.0,1.0)
		var row: Array = []
		for edge: float in [-1.0,-.55,.55,1.0]:
			var p := centers[i] + lateral*edge*half_width*variability
			row.append([Vector3(p.x,.012,p.y),Vector2(p.x,p.y)*.86,0.0 if absf(edge)>.9 else end_fade])
		rows.append(row)
	for i in rows.size()-1:
		for j in 3:
			for vertex: Array in [rows[i][j],rows[i+1][j],rows[i][j+1],rows[i][j+1],rows[i+1][j],rows[i+1][j+1]]:
				st.set_color(Color(1,1,1,float(vertex[2])))
				st.set_uv(vertex[1])
				st.set_normal(Vector3.UP)
				st.add_vertex(vertex[0])
	var strip := MeshInstance3D.new()
	strip.name = label
	strip.mesh = st.commit()
	strip.material_override = _path_material
	strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	zone.add_child(strip)
	_routes += 1
