extends SceneTree
## V3 integration acceptance: inspect the two author-selected estate families,
## match the apartment's physically transformed view, then walk all four flights
## and the original trigger route through runtime input. Headless/Runtime MCP.

const EDMAR := "res://assets/dream0_estate_v2/chosen_edmar.glb"
const MRSANYA := "res://assets/dream0_estate_v2/chosen_mrsanya.glb"
const ARCH := "res://scenes/dreams/dream_0/estate_arch_v3.tscn"
const ARCH_GLTF := "res://assets/dream0_estate_v2/arch_edmar.glb"
const HERO_SHELL := "res://assets/world_rework_art/dream_0/podyezd_real/geometry/hero_shell.gltf"
const COURT_DETAILS := "res://scenes/dreams/dream_0/estate_court_details_v3.tscn"
const POCKET_NAMES := ["NorthWest", "NorthEast", "GateWest", "GateEast", "LongWest"]

const WINDOW_WORLD := Vector3(16.347, 12.961, 98.862)
const WINDOW_LOCAL := Vector3(-2.68, 1.477, -.18)
const WINDOW_LAYER := 1 << 8
const HOMES := {
	"NorthCourtTower": MRSANYA, "NorthCourtEast": EDMAR, "NorthBackSlab": EDMAR,
	"GatewayWest": EDMAR, "GatewayEast": EDMAR, "EastCourtBars": EDMAR,
	"WestCourtTower": MRSANYA, "WestScreen": EDMAR, "WestCrossCourt": EDMAR,
	"EastReturnTower": MRSANYA, "EastBackRow": EDMAR, "ShopCrossStreet": EDMAR,
	"DepotEndTower": MRSANYA, "FarCrossStreet": EDMAR, "BackCourtEast": MRSANYA,
	"FarShopEdge": EDMAR,
	"NorthWestSlab": EDMAR,
	"NorthWestDepthTower": MRSANYA,
	"WestGateBackground": EDMAR,
	"EastNeighbourSlab": EDMAR,
	"EastGateDepth": EDMAR,
	"EastHorizonTower": MRSANYA,
	"WestWalkBlock": EDMAR,
	"WestServiceDepth": EDMAR,
	"WestServiceTower": MRSANYA,
	"FarSouthWestTower": MRSANYA,
	"FarSouthEastTower": MRSANYA,
	"SouthMoonWest": MRSANYA, "SouthMoonEast": MRSANYA, "ServiceBackSkyline": MRSANYA
}
const VIEW_NAMES := [
	"GatewayWest", "GatewayEast", "EastCourtBars", "WestCourtTower",
	"WestScreen", "WestCrossCourt", "EastReturnTower", "EastBackRow",
	"ShopCrossStreet", "DepotEndTower", "FarCrossStreet", "FarShopEdge", "ArchBlock",
	"WestGateBackground", "EastNeighbourSlab", "EastGateDepth", "WestWalkBlock", "WestServiceDepth", "WestServiceTower", "ServiceBackSkyline"
]
const NEAR_COLLISION := ["NorthCourtTower", "NorthCourtEast", "GatewayWest",
	"GatewayEast", "EastCourtBars", "WestCourtTower"]

var checks := 0
var fails := 0
var world: Node3D
var player: CharacterBody3D
var triangles := 0
var authored_triangles := 0
var unique_materials: Dictionary = {}

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok: fails += 1
	print("ARCH ", "ok " if ok else "FAIL ", label)

func _initialize() -> void:
	call_deferred("_run")

func _nodes_below(parent: Node) -> Array[Node]:
	var result: Array[Node] = [parent]
	for child in parent.get_children():
		result.append_array(_nodes_below(child))
	return result

func _mesh_stats(model: Node3D) -> Dictionary:
	var meshes := model.find_children("*","MeshInstance3D",true,false)
	if model is MeshInstance3D: meshes.append(model)
	var combined := AABB()
	var has_bounds := false
	var textured := false
	var tris := 0
	for leaf in meshes:
		var mi := leaf as MeshInstance3D
		if mi.mesh == null: continue
		var b: AABB = (model.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		combined = combined.merge(b) if has_bounds else b
		has_bounds = true
		for surface in mi.mesh.get_surface_count():
			var material := mi.get_active_material(surface) as BaseMaterial3D
			if material != null:
				unique_materials[material] = true
				if material.albedo_texture != null: textured = true
			var arr := mi.mesh.surface_get_arrays(surface)
			if arr.size() <= Mesh.ARRAY_INDEX: continue
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			var verts: Variant = arr[Mesh.ARRAY_VERTEX]
			if verts == null: continue
			var count: int = verts.size() if idx == null or idx.is_empty() else idx.size()
			tris += roundi(count / 3.0)
	return {"bounds": combined, "has_bounds": has_bounds, "textured": textured, "triangles": tris}

func _view_position(pos: Vector3) -> Vector3:
	return WINDOW_LOCAL + Vector3(pos.z - WINDOW_WORLD.z, pos.y - WINDOW_WORLD.y, -(pos.x - WINDOW_WORLD.x))

func _same_basis(a: Basis, b: Basis) -> bool:
	return a.x.distance_to(b.x) < .003 and a.y.distance_to(b.y) < .003 and a.z.distance_to(b.z) < .003

func _all_view_masks(view: Node3D) -> void:
	var all_collision_disabled := true
	var all_visual_isolated := true
	var all_light_isolated := true
	var bodies := view.find_children("*", "CollisionObject3D", true, false)
	for item in bodies:
		var body := item as CollisionObject3D
		all_collision_disabled = all_collision_disabled and body.collision_layer == 0 and body.collision_mask == 0
		if body is Area3D:
			all_collision_disabled = all_collision_disabled and not body.monitoring and not body.monitorable
	for item in view.find_children("*", "GeometryInstance3D", true, false):
		var geom := item as GeometryInstance3D
		all_visual_isolated = all_visual_isolated and geom.get_layer_mask_value(9) and geom.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for item in view.find_children("*", "Light3D", true, false):
		var light := item as Light3D
		all_light_isolated = all_light_isolated and light.light_cull_mask == WINDOW_LAYER
	check(all_collision_disabled, "window estate has no live physics collision; masks/layers zero for %d collisions" % bodies.size())
	check(all_visual_isolated, "window visuals are on viewing light layer 9 and do not cast interior shadows")
	check(all_light_isolated, "every window exterior light restricted to layer 9")

func _detail_stats(detail: Node3D, label: String) -> void:
	check(detail.scene_file_path == COURT_DETAILS, "%s uses same neighborhood dressing scene" % label)
	check(detail.get_child_count() == POCKET_NAMES.size(), "%s exactly five residential pockets" % label)
	for name: String in POCKET_NAMES:
		check(detail.get_node_or_null(name) is Node3D, "%s contains %s" % [label,name])
	var mesh_count := detail.find_children("*","MeshInstance3D",true,false).size()
	var collision_count := detail.find_children("*","CollisionShape3D",true,false).size()
	check(mesh_count >= 94 and int(detail.get_meta("detail_instances", 0)) >= 88, "%s real prop geometry (%d)" % [label,mesh_count])
	check(collision_count >= 28 and int(detail.get_meta("collision_shapes", 0)) == collision_count, "%s solid prop colliders only (%d)" % [label,collision_count])
	check(int(detail.get_meta("path_strips", 0)) == 6, "%s six snow path strips" % label)
	check(float(detail.get_meta("minimum_story_lane_clearance", 0.0)) >= 1.0, "%s measured conservative route clearance %.2fm" % [label,detail.get_meta("minimum_story_lane_clearance", 0.0)])
	check(detail.find_children("*","Light3D",true,false).is_empty(), "%s adds no light fixtures to global light" % label)

func _compare_detail_instances(yard: Node3D, view: Node3D, physical: Node3D, virtual: Node3D) -> void:
	var actual_nodes := _nodes_below(physical)
	var view_nodes := _nodes_below(virtual)
	var model_match := actual_nodes.size() == view_nodes.size()
	var local_match := true
	var world_match := true
	var checked := 0
	# Runtime unnamed CollisionShape nodes have different automatic IDs on
	# different instances. Compare the deterministic tree structure and local/
	# projected transforms instead of unstable autogenerated strings.
	for i in mini(actual_nodes.size(), view_nodes.size()):
		var spatial := actual_nodes[i] as Node3D
		var other := view_nodes[i] as Node3D
		if spatial == null or other == null:
			model_match = model_match and spatial == other
			continue
		model_match = model_match and spatial.get_class() == other.get_class() and spatial.scene_file_path == other.scene_file_path and spatial.get_child_count() == other.get_child_count()
		if not String(spatial.name).begins_with("@"):
			model_match = model_match and spatial.name == other.name
		local_match = local_match and spatial.transform.is_equal_approx(other.transform)
		var street_transform := yard.global_transform.affine_inverse() * spatial.global_transform
		var actual_transform := view.global_transform.affine_inverse() * other.global_transform
		var expected_origin := _view_position(street_transform.origin)
		world_match = world_match and actual_transform.origin.distance_to(expected_origin) < .004
		world_match = world_match and _same_basis(actual_transform.basis, Basis(Vector3.UP,PI/2.0) * street_transform.basis)
		checked += 1
	check(model_match and checked == actual_nodes.size(), "all %d shared pocket nodes matched, including prop source paths" % checked)
	check(local_match, "all apartment pocket positions and rotations locally identical")
	check(world_match, "all transformed pocket poses relative to real aperture exactly match the yard")

func _hero_atlas(entry: Node3D) -> void:
	var hero: Node3D
	for n in _nodes_below(entry):
		if n is Node3D and n.scene_file_path == HERO_SHELL:
			hero = n as Node3D
			break
	check(hero != null, "exact converted chosen mrsanya hero shell is active in entrance")
	if hero == null: return
	var stats := _mesh_stats(hero)
	check(bool(stats.textured) and int(stats.triangles) > 5000, "hero has actual authored building geometry and textured mesh")
	var chosen_paths: Dictionary = {}
	var atlas_materials: Dictionary = {}
	for n in hero.find_children("*","MeshInstance3D",true,false):
		var mi := n as MeshInstance3D
		if mi.mesh == null: continue
		for surface in mi.mesh.get_surface_count():
			var material := mi.get_active_material(surface) as BaseMaterial3D
			if material == null: continue
			atlas_materials[material.resource_name] = true
			for texture in [material.albedo_texture, material.normal_texture, material.ao_texture, material.emission_texture]:
				if texture != null and texture.resource_path.contains("chosen_mrsanya_"):
					chosen_paths[texture.resource_path] = true
	check(chosen_paths.size() >= 2, "live Hero materials reference exact chosen source atlas textures: %s" % [chosen_paths.keys()])
	check(atlas_materials.has("Worn Concrete / Photo Atlas") and atlas_materials.has("Original Illuminated Rooms / Photo Atlas"), "hero uses both original author PBR material families")
	var source: Variant = JSON.parse_string(FileAccess.get_file_as_string(HERO_SHELL))
	var all_source_images: bool = source is Dictionary and source.get("images", []).size() == 8
	if all_source_images:
		for image: Dictionary in source.images:
			all_source_images = all_source_images and String(image.get("uri","")).get_file().begins_with("chosen_mrsanya_")
	check(all_source_images, "hero GLTF uses all eight original selected mrsanya image references, no substitute")

func _lift_structure(entry: Node3D) -> void:
	# The V3 implementation is part of the hero entrance script, not the
	# retired V2 LandingLift placeholder. This tests live structure; the
	# separate full-story branch drives E and real elevator travel.
	var calls: Variant = entry.get("call_bodies")
	var doors: Variant = entry.get("shaft_doors")
	var cabin := entry.get("cabin") as Node3D
	var panel := entry.get("ride_panel") as StaticBody3D
	var hinge := entry.get_node_or_null("Hinge") as Node3D
	check(calls is Dictionary and calls.size() == 5, "five live call-button physics bodies across all storeys")
	check(doors is Dictionary and doors.size() == 5, "five real lift entrances with independently controlled leaves")
	if calls is Dictionary and doors is Dictionary:
		for i in 5:
			var button := calls.get(i) as StaticBody3D
			var door_record: Variant = doors.get(i)
			var button_ok := button != null and button.name == "LiftCall%d" % (i+1) and button.has_method("interact") and button.has_method("get_prompt") and button.find_children("*","CollisionShape3D",true,false).size() > 0
			check(button_ok, "storey %d real interactable call body with raycast collision" % (i+1))
			var door_ok := door_record is Dictionary
			if door_ok:
				var left := door_record.get("left") as Node3D
				var right := door_record.get("right") as Node3D
				var gate := door_record.get("gate") as StaticBody3D
				door_ok = left != null and right != null and left != right and gate != null
				if door_ok:
					door_ok = (left is MeshInstance3D or left.find_children("*","MeshInstance3D",true,false).size() > 0) and (right is MeshInstance3D or right.find_children("*","MeshInstance3D",true,false).size() > 0) and gate.find_children("*","CollisionShape3D",true,false).size() > 0
			check(door_ok, "storey %d independent actual left/right lift leaves and closed-gate collision" % (i+1))
	check(cabin != null and cabin.name == "MovingElevatorCab" and cabin.find_children("*","MeshInstance3D",true,false).size() >= 5 and cabin.find_children("*","CollisionShape3D",true,false).size() >= 4, "moving elevator platform/cabin has actual floor, walls and collisions")
	check(panel != null and cabin != null and cabin.is_ancestor_of(panel) and panel.name == "CabinFloorOne" and panel.has_method("interact") and panel.has_method("get_prompt") and panel.find_children("*","CollisionShape3D",true,false).size() > 0, "real in-cabin ground-floor interactable panel")
	check(entry.has_method("_request_lift") and entry.has_method("_door_animation") and entry.has_method("_ride_to_ground") and int(entry.get("cabin_floor")) >= 0 and int(entry.get("lift_open_floor")) >= -1, "actual animated lift controller methods and state")
	check(hinge != null and hinge.find_children("*","MeshInstance3D",true,false).size() > 0 and hinge.find_children("*","CollisionShape3D",true,false).size() > 0, "real physical hinged author street door")

func _no_rejected_architecture(where: Node, label: String) -> void:
	var rejected: Array[String] = []
	for n in _nodes_below(where):
		if not n is Node3D or not n.is_visible_in_tree(): continue
		var path := n.scene_file_path
		if path.begins_with("res://assets/dream0_estate_v2/") and path.ends_with(".glb"):
			# The hero-house cut derivative lives on a separately inspected entrance
			# branch; never confuse it with common estate instances.
			if path not in [EDMAR, MRSANYA, ARCH_GLTF] and not str(n.get_path()).contains("/Residential/Entrance/"):
				rejected.append(path)
		if n.get_script() != null:
			var script_path: String = n.get_script().resource_path
			if script_path.ends_with("/panel_block.gd"):
				rejected.append(str(n.get_path()))
	check(rejected.is_empty(), "%s has no third architecture or procedural panel facade: %s" % [label, rejected])

func _run() -> void:
	root.get_node("GameState").call("reset_game")
	var mcp = load("res://tools/tape_mcp_probe.gd").new()
	check(await mcp.open(root), "actual authenticated runtime MCP")
	var packed := load("res://scenes/dreams/dream_0.tscn") as PackedScene
	if packed == null:
		check(false, "load main Dream 0")
		quit(1)
		return
	world = packed.instantiate() as Node3D
	world.set("debug_start", 1)
	root.add_child(world)
	current_scene = world
	for i in 45: await physics_frame
	player = world.get_node("Player")
	var yard := world.get_node("Yard") as Node3D
	var residential := yard.get_node("Residential") as Node3D
	var estate := yard.get_node("Estate") as Node3D
	var after := yard.get_node("AfterLandscape") as Node3D
	check((await mcp.read_node(estate)).get("class") == "Node3D", "real common estate through runtime MCP")
	check(world.get("stage") == 3 and bool(player.get("can_move")), "actual WALK state after stairwell spawn")
	check(estate.get_child_count() == HOMES.size() and estate.is_visible_in_tree(), "all %d homes share one active, persistent estate" % HOMES.size())
	check(residential.is_visible_in_tree() and not after.is_visible_in_tree(), "residential shell visible, after-garage shell hidden initially")
	var ids: Dictionary = {}
	var placements: Dictionary = {}
	var licensed_models: Dictionary = {}
	for name: String in HOMES:
		var model := estate.get_node_or_null(name) as Node3D
		check(model != null, "%s present" % name)
		if model == null: continue
		ids[name] = model.get_instance_id()
		placements[name] = model.global_transform
		licensed_models[model.scene_file_path] = true
		check(model.scene_file_path == HOMES[name] and model.is_visible_in_tree(), "%s user-selected author model and visible" % name)
		var stats := _mesh_stats(model)
		var bounds: AABB = stats.bounds
		triangles += int(stats.triangles)
		check(bool(stats.has_bounds) and bounds.size.x > 13.0 and bounds.size.y > 14.0 and bounds.size.z > 7.0 and absf(bounds.position.y) < .3, "%s full grounded house: %s" % [name, bounds])
		check(bool(stats.textured) and int(stats.triangles) > 500, "%s textured real geometry" % name)
		var expected_scale := Vector3(1, 1.25, 1) if HOMES[name] == MRSANYA else Vector3.ONE
		check(model.scale.distance_to(expected_scale) < .002, "%s expected architectural silhouette / scale" % name)
		if HOMES[name] == MRSANYA:
			var overlay := model.get_node_or_null("InhabitedWindows") as Node3D
			var enabled_panes := 0
			if overlay != null:
				for pane in overlay.find_children("*", "MeshInstance3D", true, false):
					var mesh := pane as MeshInstance3D
					if not mesh.visible: continue
					var material := mesh.get_active_material(0) as BaseMaterial3D
					if material != null and material.emission_enabled:
						enabled_panes += 1
			check(overlay != null and enabled_panes > 0 and enabled_panes < 16, "%s sparse existing-glass illumination (%d panes)" % [name, enabled_panes])
		if name in ["NorthWestSlab", "NorthWestDepthTower", "WestGateBackground", "EastNeighbourSlab", "EastGateDepth", "EastHorizonTower", "WestWalkBlock", "WestServiceDepth", "WestServiceTower", "FarSouthWestTower", "FarSouthEastTower", "SouthMoonWest", "SouthMoonEast", "ServiceBackSkyline"]:
			check(model.find_children("*","CollisionShape3D",true,false).is_empty(), "%s no inaccessible horizon collision" % name)
		if name in NEAR_COLLISION:
			var shape := model.get_node_or_null("BuildingEnvelope/Collision") as CollisionShape3D
			check(shape != null and shape.shape is BoxShape3D and not shape.disabled, "%s near walkable collision" % name)
	check(licensed_models.size() == 2 and licensed_models.has(EDMAR) and licensed_models.has(MRSANYA) and unique_materials.size() >= 9, "exactly two chosen author GLBs in common estate")
	authored_triangles = triangles
	_no_rejected_architecture(yard, "initial visible estate")
	check((estate.get_node("GatewayEast") as Node3D).position.distance_to(Vector3(36,0,75)) < .003, "GatewayEast now at exact widened eastern setback (36,0,75)")
	var details := yard.get_node_or_null("NeighborhoodDetails") as Node3D
	check(details != null and details.is_visible_in_tree(), "shared street-detail scene is visible initially")
	if details != null: _detail_stats(details,"physical neighborhood")
	var detail_snapshot: Dictionary = {}
	if details != null:
		for n in _nodes_below(details):
			if n is Node3D:
				detail_snapshot[details.get_path_to(n)] = [n.get_instance_id(),n.global_transform]
	var view := world.get_node("Apartment/WindowView") as Node3D
	var window_estate := view.get_node("Estate") as Node3D
	check(window_estate.get_child_count() == VIEW_NAMES.size(), "apartment view has %d common houses plus arch (%d models)" % [VIEW_NAMES.size()-1,VIEW_NAMES.size()])
	for name: String in VIEW_NAMES:
		var pane := window_estate.get_node_or_null(name) as Node3D
		var street := (residential.get_node_or_null("ArchBlock") if name == "ArchBlock" else estate.get_node_or_null(name)) as Node3D
		check(pane != null and street != null, "%s is present on both physical and virtual sides" % name)
		if pane == null or street == null: continue
		var source := ARCH if name == "ArchBlock" else String(HOMES[name])
		check(pane.scene_file_path == source and street.scene_file_path == source, "%s exactly matches chosen street scene source" % name)
		var expected := _view_position(street.position)
		check(pane.position.distance_to(expected) < .003, "%s parallax position from physical aperture coordinate" % name)
		check(_same_basis(pane.basis, Basis(Vector3.UP, PI/2.0) * street.basis), "%s basis = actual street yaw +90° and matching scale" % name)
		var street_overlay := street.get_node_or_null("InhabitedWindows")
		var pane_overlay := pane.get_node_or_null("InhabitedWindows")
		if street_overlay != null or pane_overlay != null:
			var same := street_overlay != null and pane_overlay != null
			if same:
				for leaf in street_overlay.get_children():
					var matching := pane_overlay.get_node_or_null(String(leaf.name))
					if not (leaf is MeshInstance3D): continue
					same = same and matching is MeshInstance3D and leaf.visible == matching.visible and leaf.transform.is_equal_approx(matching.transform)
			check(same, "%s same occupied panes from room and street" % name)
	# Verify view isolation while the interior's own scene is ACTIVE, not only
	# because the apartment is currently hidden during the debug WALK entry.
	var apartment := world.get_node("Apartment") as Node3D
	world.call("_set_active", apartment, true)
	for i in 3: await physics_frame
	check(view.is_visible_in_tree() and window_estate.is_visible_in_tree(), "apartment view active for layer and collision verification")
	_all_view_masks(view)
	var view_details := view.get_node_or_null("StreetProxy/NeighborhoodDetails") as Node3D
	check(view_details != null and view_details.is_visible_in_tree(), "apartment uses same visible neighborhood-detail instance")
	if view_details != null:
		_detail_stats(view_details,"window neighborhood")
		if details != null: _compare_detail_instances(yard,view,details,view_details)
	_no_rejected_architecture(view, "active apartment view")
	world.call("_set_active", apartment, false)
	for i in 3: await physics_frame
	var arch := residential.get_node("ArchBlock") as Node3D
	check(arch.scene_file_path == ARCH and arch.get_node_or_null("AuthorEdmar").scene_file_path == ARCH_GLTF, "arch is specifically the converted and cut chosen edmar building")
	check(arch.get_node_or_null("TunnelLamp") is OmniLight3D and arch.find_children("*", "CollisionShape3D", true, false).size() >= 3, "full-depth arch plus real collision and lighting")
	check((await mcp.read_node(arch.get_node("TunnelLamp"))).get("class") == "OmniLight3D", "functional arch lamp through Runtime MCP")
	var entry := residential.get_node("Entrance") as Node3D
	_hero_atlas(entry)
	_lift_structure(entry)
	var entry_spawn := entry.to_local(player.global_position)
	check(Vector2(entry_spawn.x+2.65,entry_spawn.z-1.).length() < .32 and absf(entry_spawn.y-11.50) < .35, "real stair spawn (-2.65,11.50,1): %s" % entry_spawn)
	var all_floors := true
	for floor in 4:
		if world.get("stage") != 3: all_floors = false; break
		var start_y := 11.50 - (11.50 - 1.27) * float(floor) / 4.
		var end_y := 11.50 - (11.50 - 1.27) * float(floor + 1) / 4.
		var mid_y := (start_y + end_y) * .5
		var local_points := [Vector3(-2.65, mid_y, 5.50), Vector3(-1.05, mid_y, 5.50), Vector3(-1.05, end_y, 1.00), Vector3(-2.65, end_y, 1.00)]
		for local: Vector3 in local_points:
			var arrived := await _walk(entry.to_global(local))
			var actual := entry.to_local(player.global_position)
			var near_elevation := absf(actual.y - local.y) < .40
			check(arrived and near_elevation, "floor %d original walking/descending capsule reached %s expected y=%.2f at %s" % [4-floor, Vector2(local.x,local.z),local.y,actual])
			if not arrived or not near_elevation:
				all_floors = false
				break
		if not all_floors: break
	check(all_floors and absf(entry.to_local(player.global_position).y - 1.27) < .40, "all four complete switchbacks down to ground landing")
	if all_floors:
		for local: Vector3 in [Vector3(.20,1.27,1.00),Vector3(.20,.65,.20),Vector3(.20,0.,-3.65)]:
			var arrived := await _walk(entry.to_global(local))
			check(arrived, "original lobby and exterior door route %s at %s" % [local,entry.to_local(player.global_position)])
			if not arrived: break
		var outside := entry.to_local(player.global_position)
		check(outside.y < .65 and outside.z < -.10 and not bool(world.get("_in_stairwell")) and bool(world.get("_outer_open")), "walked outside and original automatic door/exited trigger fired")
		for point: Vector3 in [Vector3(16,0,95),Vector3(5,0,89),Vector3(5,0,71),Vector3(16,0,65),Vector3(18.65,0,48),Vector3(18.5,0,43),Vector3(16,0,35)]:
			var arrived := await _walk(point)
			check(arrived, "original walking capsule route %s at %s" % [point,player.global_position])
			if not arrived or world.get("stage") != 3: break
	check(bool(world.get("_tunnel_passed")), "tunnel crossed, original gameplay trigger")
	check(not bool(world.get("_in_stairwell")), "stairwell exit was reached")
	check(world.get("stage") == 4, "companions MEET trigger reached by walking")
	# Exercise the exact presentation transition used by the WAKE stage. This is
	# not a shortcut in the previous route, and does not claim wake narrative QA.
	world.call("_switch_set", false, true, false, true)
	for i in 8: await physics_frame
	check(estate.is_visible_in_tree() and after.is_visible_in_tree() and not residential.is_visible_in_tree(), "after-garage shell replaces old set, common estate persists")
	for name: String in HOMES:
		var model := estate.get_node_or_null(name) as Node3D
		check(model != null and ids.get(name) == model.get_instance_id() and model.is_visible_in_tree() and model.global_transform.is_equal_approx(placements.get(name)), "%s same instance, pose and visibility after garage" % name)
	var after_arch := after.get_node_or_null("ArchBlock") as Node3D
	var after_home := after.get_node_or_null("HomeAfter") as Node3D
	check(after_arch != null and after_arch.scene_file_path == ARCH and after_arch.global_transform.is_equal_approx(arch.global_transform), "after-wake arch is the same cut edmar silhouette/pose")
	check(after_home != null and after_home.scene_file_path == MRSANYA and after_home.is_visible_in_tree(), "after-wake hero house remains the chosen mrsanya")
	check(details != null and details.is_visible_in_tree(), "same neighborhood details remain visible in post-garage yard")
	if details != null:
		var details_match := detail_snapshot.size() == _nodes_below(details).size()
		for path: NodePath in detail_snapshot:
			var n := details.get_node_or_null(path) as Node3D
			var before: Array = detail_snapshot[path]
			details_match = details_match and n != null and n.get_instance_id() == before[0] and n.global_transform.is_equal_approx(before[1])
		check(details_match, "all %d detail nodes preserve identical IDs and world placements" % detail_snapshot.size())
		_detail_stats(details,"post-garage physical neighborhood")
	_no_rejected_architecture(yard, "after-garage visible estate")
	print("ARCH_RESULT ",checks-fails,"/",checks," failures=",fails," real common estate triangles ",authored_triangles," unique material resources ",unique_materials.size())
	Input.action_release("move_forward")
	unload_current_scene()
	for i in 12: await process_frame
	quit(0 if fails == 0 else 1)

func _walk(point: Vector3) -> bool:
	var head := player.get_node("Head") as Node3D
	var last_y := player.global_position.y
	for i in 1200:
		if world.get("stage") == 4:
			Input.action_release("move_forward")
			return point.z <= 36.0
		var diff := point - player.global_position
		diff.y = 0
		if diff.length() < .15:
			Input.action_release("move_forward")
			for p in 4: await physics_frame
			return true
		var d := diff.normalized()
		player.global_rotation.y = atan2(-d.x,-d.z)
		head.rotation.x = 0.0
		Input.action_press("move_forward")
		await physics_frame
		if player.global_position.y < last_y-.30:
			Input.action_release("move_forward")
			return false
		last_y = player.global_position.y
	Input.action_release("move_forward")
	return false
