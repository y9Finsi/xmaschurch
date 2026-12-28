extends Node3D
## See README.md for asset sources.
const KITCHEN := "res://assets/models/kitchen_props/"
const AUTHOR_PROPS := "res://scenes/dreams/marusia_festive_dream/author_props/"
const BROTH_RADIUS := 2.43
const BOWL_ROOT_DROP := 1.65
const BROTH_FROM_ROOT := 1.13
const FIR := "res://assets/retroworld/3D_Retro_World 0.01/GLTF/Vegetation/Trees/Picea Abies/Picea_Abies_A.glb"
# The campaign owns the choice and the transition to Day 3.
const RED_ROOM := "res://scenes/dreams/dream_2.tscn"
const SNOW_FINISH := preload("res://assets/materials/grounds/snow.tres")
const FROST := preload("res://assets/shaders/winter_conifer.gdshader")
const Atmosphere := preload("res://scenes/dreams/marusia_festive_dream/festive_atmosphere.gd")
var atmosphere := Atmosphere.new()
var world := WorldEnvironment.new()
var landings: Array[AnimatableBody3D] = []
var soup_ceramic: AnimatableBody3D
var soup_ceramic_y := 0.0
var tree_solid := false

@onready var player = $Player
var route: Array[Vector3] = []
var checkpoint := 0
var highest_landing := 0
var latest_landing := 0
var route_guide: MeshInstance3D
var bounce_index := 1
var soup_index := 4
var room_entered := false
var environment: Environment
var sky_material: ShaderMaterial
var sun: DirectionalLight3D
var coldness := 0.0
var recovering := false
var route_root: Node3D
var snow: CPUParticles3D
var crown := Node3D.new()
var jelly_body: Node3D
var wobble: Tween
var elapsed := 0.0
var soldier := Node3D.new()
var holiday := AudioStreamPlayer.new()
var winter := AudioStreamPlayer.new()
var music_mix := 0.0
var reveal := 0.0
var star_light: OmniLight3D
var threshold := Node3D.new()
var veil := ColorRect.new()
var opening := true
var intro_camera := Camera3D.new()
var invitation := Node3D.new()
var opening_tween: Tween
var caption := Label.new()
var previous_depth := 1.0
const COOKIE_LANDINGS := [11,14,18,21,24,27,29]
var tree_center := Vector3(0, 10, -63)
var gold := Color("#d9aa52")
var red := Color("#ac2737")
var green := Color("#376952")
var cream := Color("#e9d8b7")


func _ready() -> void:
	# A directly started integration build may not yet have refreshed its editor UID table.
	# Register only this known source atlas if missing; never replace any existing registration.
	var atlas_id:=ResourceUID.text_to_id("uid://co6r2wf5wvr04") # Persisted with the source atlas .import.
	if atlas_id!=ResourceUID.INVALID_ID and not ResourceUID.has_id(atlas_id):
		ResourceUID.add_id(atlas_id,ATLAS.resource_path)
	player.set_dream_conventions(true, false)
	player.set_hud_suppressed(true)
	player.set_scripted_pause_allowed(true)
	route_root = Node3D.new()
	route_root.name = "FloatingWorld"
	add_child(route_root)
	_make_environment()
	_make_landscape()
	_make_route()
	_make_snow()
	player.can_move = false
	player.set_look_enabled(false)
	# The bedroom handoff keeps the entire opening visible after the cover lifts.
	if SceneHandoff.covering(scene_file_path):
		if not await SceneHandoff.wait_until_revealed(self):
			return
	_play_loop(holiday, preload("res://scenes/dreams/marusia_festive_dream/feast.ogg"), -12.0)
	_begin_story()


func _make_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	sky_material = ShaderMaterial.new()
	sky_material.shader = preload("res://assets/shaders/winter_night_sky.gdshader")
	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d8e6e5")
	environment.ambient_light_energy = 0.52
	world.environment = environment
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -38, 0)
	sun.light_color = Color("#fff0cf")
	sun.light_energy = .92
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 38.0
	sun.shadow_opacity = .52
	add_child(sun)
	rim_key.name="CanopyFill"
	rim_key.rotation_degrees=Vector3(-23,134,0)
	rim_key.shadow_enabled=false
	add_child(rim_key)
	atmosphere.install(route_root, environment, sky_material, sun, rim_key)


const KIT := "res://scenes/dreams/marusia_festive_dream/kaykit/"
const ROOM_ASSETS := "res://assets/world_rework_art/final_rooms/"
const ROAD_ASSETS := "res://assets/dream3/drift_catalogue/"
const RETRO := "res://assets/retroworld/3D_Retro_World 0.01/GLTF/"
const ROAD := preload("res://scenes/dreams/snow_road/memory_passage.gd")
const LACQUER := preload("res://scenes/dreams/marusia_festive_dream/shaders/toy_lacquer.gdshader")
const PAINT_N := preload("res://assets/textures/final_world/painted_bench_n.png")
const PAINT_R := preload("res://assets/textures/final_world/painted_bench_orm.png")
const ATLAS := preload("res://scenes/dreams/marusia_festive_dream/kaykit/holiday_bits_texture.png")
const FACADES := ["res://assets/world_rework_art/dream_1/cortino_panelak_1.glb",
	ROAD_ASSETS+"khrushchyovka_silhouette.glb","res://assets/world_rework_art/dream_1/cortino_panelak_2.glb"]
var drifters: Array = []
var finish_cache: Dictionary = {}
var rim_key := DirectionalLight3D.new()

func _make_landscape() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 53119
	atmosphere.build_valley(route_root)
	for i in 33:
		var side := -1. if i%2 else 1.
		var p := Vector3(side*rng.randf_range(17,89),0.,rng.randf_range(-136,42))
		p.y = atmosphere.ground_at(p.x, p.z) - .4
		var h := rng.randf_range(10,24)
		_pine(p,Vector3(h*.53,h,h*.55),route_root,rng.randf_range(-PI,PI),i%3,true)
	_old_neighbourhood()
	# Two neighbouring feasts drift gently, with dishes and staff made by the same artists as the route.
	for i in 2:
		var table := Node3D.new()
		route_root.add_child(table)
		table.position = [Vector3(-15,19,-4),Vector3(17,15,-26)][i]
		_model(KITCHEN+"table_02.glb",Vector3(0,-3.3,0),Vector3(6.6,3.3,4.8),table)
		_kit("carpet_round_large",Vector3.ZERO,Vector3(5.5,.075,4.15),table)
		_kit("hot_chocolate_decorated",Vector3(-1.5,.1,-.9),Vector3(1,.95,.9),table)
		_kit("gingerbread_house_decorated",Vector3(.95,.1,-.5),Vector3(2.1,2.1,1.9),table)
		_kit("plate_decorated_B",Vector3(-.6,.1,1.1),Vector3(1.85,.38,1.85),table)
		_register_scenery_drift(table, .61, 1.25 + i * 2.4, 1, .92, 34.0)

func _make_route() -> void:
	var start := Vector3(0,20,0)
	_platform(start,Vector3(7,.7,6))
	_model(KITCHEN+"table_01.glb",start-Vector3.UP*3.85,Vector3(7,3.85,6),route_root)
	_kit("carpet_round_large",start,Vector3(6.4,.05,5.25),route_root)
	_kit("plate_decorated_A",Vector3(-1.98,20.06,-.66),Vector3(2.1,.37,2.05),route_root)
	_model(KITCHEN+"clean_plate.glb",Vector3(1.87,20.06,-1.13),Vector3(2.3,.19,2.35),route_root)
	_sandwich(route_root,Vector3(1.87,20.26,-1.13),.94)
	_kit("hot_chocolate_decorated",Vector3(2.42,20.05,-2.16),Vector3(.8,.96,.8),route_root)
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		# Giant cocoa cup gets a correspondingly oversized partial cocoa rim.
		var traces := preload("res://scenes/environment/local_traces/local_traces.gd")
		traces.mark(route_root,"CocoaRingAtFirstCup",traces.RING,Vector3(2.18,20.03,-2.12),Vector2(.63,.60),.32,Color("#6b3f24b0"))
	soldier.name = "FloatingNutcracker"
	route_root.add_child(soldier)
	_model(DECOR+"nutcracker-soldier.glb",Vector3.DOWN*7,Vector3(5.23,14,4.59),soldier)
	_float_soldier()
	player.position.z = 1.35
	player.head.rotation.x = -.25
	_lamp(route_root,Vector3(1.1,22.55,-1.1),Color("#ffcf85"),.74,6.8)
	for i in 3:
		var cup := _model(KITCHEN+"glass_of_water_02.glb",[Vector3(-4.3,18.3,-10.8),Vector3(6.5,20.2,-9.6),Vector3(4.5,21.6,-12.1)][i],Vector3(1.45,3.1,1.45),route_root)
		cup.rotation.z = [-.21,.25,-.16][i]
		_register_scenery_drift(cup, .24, .72 + i * 1.43, 0, .55, 21.0)
	var jelly := Vector3(0,20.3,-5.8)
	var jelly_landing := _platform(jelly, Vector3(3.2,.65,3.2))
	_model(KITCHEN+"clean_plate.glb", Vector3.DOWN*.94, Vector3(4.12,.33,4.12), jelly_landing)
	jelly_body=Node3D.new()
	jelly_landing.add_child(jelly_body)
	jelly_body.position=Vector3.DOWN*.63
	_aspic(jelly_body,Vector3.ZERO,Vector3(3.22,.63,3.20))
	var fork := Vector3(-.6,21.2,-10)
	_author_landing("table_fork", fork)
	var bread:=Vector3(.3,21.7,-14.4)
	var bread_landing := _platform(bread, Vector3(3.2,.6,3.1))
	_sandwich(bread_landing, Vector3.DOWN*.68, 1.70)
	var spoon:=Vector3(.6,22.2,-19)
	_author_landing("serving_spoon", spoon)
	_mount_soup(spoon - Vector3.UP * BOWL_ROOT_DROP)
	for i in 2:
		var pos: Vector3=[Vector3(-.3,22.3,-24),Vector3(.5,22.8,-29)][i]
		var size: Vector3=[Vector3(3.4,1.9,3.5),Vector3(3.8,2.8,3.9)][i]
		var present_landing := _platform(pos, size)
		_kit(["present_C_red","present_A_green"][i],Vector3.DOWN*size.y,Vector3(size.x,size.y*1.07,size.z),present_landing)
	_author_landing("bridge_axe", Vector3(0,23.1,-39))
	# Keep the approach overlapped with the visible axe tip, but put the
	# checkpoint's centre beyond the axe triangles even across the walk snap.
	var ledge:=Vector3(0,23.1,-45.55)
	var ledge_landing := _platform(ledge, Vector3(6,.6,4))
	_model(ROOM_ASSETS+"yard_branch.glb",Vector3.DOWN*.81,Vector3(6.7,.76,4),ledge_landing)

	route_root.add_child(crown)
	crown.name = "ToyCrown"
	var fir := _pine(Vector3(0,8.7,-63),Vector3(15.6,31.9,15.7),crown,.59,0)
	fir.name = "RouteCanopy"
	# One continuous helix OUTSIDE the foliage. Constant chord length gives
	# the same jump timing all the way up; the radius tapers with the fir.
	var angle := 0.0
	var previous_radius := 11.9
	for i in 22:
		var radius := lerpf(11.9, 5.04, float(i) / 21.0)
		if i > 0:
			const JUMP_SPAN := 4.85
			var turn := (previous_radius * previous_radius + radius * radius - JUMP_SPAN * JUMP_SPAN) / (2.0 * previous_radius * radius)
			angle += acos(clampf(turn, -1.0, 1.0))
		previous_radius = radius
		var p := Vector3(sin(angle) * radius, 23.7 + .79 * i, tree_center.z + cos(angle) * radius)
		if route.size() in COOKIE_LANDINGS:
			_cookie_landing(p, angle)
		else:
			var ornament_landing := _platform(p, Vector3(3.3, .35, 3.3), crown)
			_ornament(ornament_landing, angle, i)
	var final := Vector3(0, route.back().y + .65, tree_center.z)
	var final_landing := _platform(final, Vector3(4.5, .5, 4), crown)
	_kit("train_wagon", Vector3.DOWN * 2.7, Vector3(4.65, 2.7, 4.05), final_landing)
	_make_star(final_landing, angle)
	_make_route_guide()
	for i in range(FIRST_TREE_LANDING, landings.size()):
		landings[i].collision_layer = 0
		landings[i].collision_mask = 0
	crown.position.y = -29.0


func _cookie_landing(p: Vector3, angle: float) -> void:
	# The baked cookie itself is the landing; no invisible square or topper.
	# Spare boughs, miniature firs and lanterns formerly blocked this jump.
	var cookie_index := route.size()
	var landing := _landing(p, crown)
	var cookie := _kit("cookie", Vector3.DOWN * .562, Vector3(3.70, .62, 3.86), landing)
	cookie.name = "CookieLanding%02d" % cookie_index
	cookie.rotation.y = angle + .35
	_attach_support_surface(landing, cookie)


func _make_route_guide() -> void:
	# A single amber bead marks the current target without casting a beam,
	# adding a collider, or lifting the scene's earned exposure.
	var bead := SphereMesh.new()
	bead.radius = .145
	bead.height = .37
	bead.radial_segments = 8
	bead.rings = 4
	var amber := _material(Color("#ffcd84"), .28)
	amber.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	route_guide = _mesh(bead, Vector3.ZERO, amber, crown)
	route_guide.name = "NextToyGuide"
	route_guide.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	route_guide.hide()


func _place_route_guide() -> void:
	var target := maxi(latest_landing + 1, FIRST_TREE_LANDING)
	route_guide.visible = tree_solid and latest_landing >= 7 and target < route.size() - 1
	if route_guide.visible:
		route_guide.position = crown.to_local(landing_position(target)) + Vector3.UP * (.45 + .075 * sin(elapsed * 3.1))

func _ornament(landing: Node3D, angle: float, index: int) -> void:
	var toy:String=["train_wagon","present_C_red","train_tender_presents_A","bell_decorated","present_sphere_B_blue","train_locomotive","present_A_green","present_sphere_A_red"][index%8]
	var h:=2.26 if "train" in toy else 2.48
	# Locomotive boiler, bell clapper, ribbon and wheels project below the playable top, as on a hanging toy.
	var prop:=_kit(toy,Vector3.DOWN*h,Vector3(3.5,h,3.35),landing)
	prop.rotation.y=angle+.34

func _make_star(landing: Node3D, angle: float) -> void:
	var doorway := Node3D.new()
	landing.add_child(doorway)
	doorway.rotation.y=angle
	var star:=_model(DECOR+"christmas-tree-star-gold.glb",Vector3(0,-.8,-2.27),Vector3(7.75,7.45,.99),doorway)
	for mesh:MeshInstance3D in star.find_children("*","MeshInstance3D",true,false):
		for i in mesh.mesh.get_surface_count():
			var base:=mesh.get_active_material(i) as StandardMaterial3D
			if base:
				var resin:=base.duplicate() as StandardMaterial3D
				resin.albedo_color=Color("#b63b40")
				resin.metallic=.42
				resin.roughness=.32
				resin.emission_enabled=true
				resin.emission=Color("#ce5943")
				resin.emission_energy_multiplier=1.45
				mesh.set_surface_override_material(i,resin)
	doorway.add_child(threshold)
	threshold.position.z=-1.32
	_build_tree_door(threshold, star)
	# Two modelled beacons mark the front edge of the final landing without lifting the fog or sky.
	for side:float in [-1.,1.]:
		_kit("lantern_mini",Vector3(side*1.68,.04,.68),Vector3(.58,.88,.58),doorway)
		_lamp(doorway,Vector3(side*1.68,.85,.77),Color("#ffd09d"),1.47,3.8)
	star_light=_lamp(doorway,Vector3(-.72,2.3,1.62),Color("#f3ab8b"),2.6,6.5)

func _lamp(parent:Node3D,where:Vector3,color:Color,power:float,radius:float)->OmniLight3D:
	var lamp:=OmniLight3D.new()
	parent.add_child(lamp)
	lamp.position=where
	lamp.light_color=color
	lamp.light_energy=power
	lamp.omni_range=radius
	return lamp

func _landing(top: Vector3, parent: Node3D = null) -> AnimatableBody3D:
	route.append(top)
	var body := AnimatableBody3D.new()
	body.position = top
	body.name = "Landing%02d" % (route.size() - 1)
	body.set_meta(&"festive_landing", route.size() - 1)
	(parent if parent != null else route_root).add_child(body)
	landings.append(body)
	return body


func landing_position(index: int) -> Vector3:
	return landings[index].global_position


func _animate_landings() -> void:
	# Slow, phase-related travel keeps adjacent rises comfortably inside
	# the existing jump arc. The opening table stays fixed as the spawn.
	for index in range(1, landings.size()):
		landings[index].position.y = route[index].y + _landing_lift(index)
	if is_instance_valid(soup_ceramic):
		soup_ceramic.position.y = soup_ceramic_y + _landing_lift(soup_index)


func _landing_lift(index: int) -> float:
	return (.13 if index < FIRST_TREE_LANDING else .23) * sin(elapsed * 1.22 + float(index) * .55)


func _authored_prop(stem: String, at: Vector3) -> Node3D:
	var path := AUTHOR_PROPS + stem + ".glb"
	var packed := load(path) as PackedScene
	if packed == null:
		push_error("Missing native-size authored prop: " + path)
		return null
	var visual := packed.instantiate() as Node3D
	if visual == null:
		return null
	visual.set_meta(&"art_source", path)
	route_root.add_child(visual)
	visual.position = at
	return visual


func _author_landing(stem: String, top: Vector3) -> void:
	# Pivots match the authored walking surfaces. The visible mesh keeps
	# its own proportions, with no width/depth padding or AABB platform.
	var body := _landing(top)
	var visual := _authored_prop(stem, top)
	if visual:
		_attach_support_surface(body, visual)
		visual.reparent(body)


func _mount_soup(at: Vector3) -> void:
	var visual := _authored_prop("beet_stew", at)
	if visual == null:
		return
	soup_ceramic = AnimatableBody3D.new()
	soup_ceramic.name = "BeetStewCeramic"
	soup_ceramic.position = at
	soup_ceramic_y = at.y
	route_root.add_child(soup_ceramic)
	# The rim and spoon share vertical travel but have separate collision IDs:
	# touching the soup bowl shouldn't count as a completed spoon jump.
	_attach_support_surface(soup_ceramic, visual, ["Frosted blue enamel", "Worn enamel lip", "Oxidized bail handles"])
	visual.reparent(soup_ceramic)


func _attach_support_surface(body: StaticBody3D, visual: Node3D, only_materials: Array = []) -> void:
	var triangles := PackedVector3Array()
	var body_inverse := body.global_transform.affine_inverse()
	for part: MeshInstance3D in visual.find_children("*", "MeshInstance3D", true, false):
		if part.mesh == null:
			continue
		var change_basis := body_inverse * part.global_transform
		if only_materials.is_empty():
			for point in part.mesh.get_faces():
				triangles.append(change_basis * point)
			continue
		# The dish includes broth on the same mesh. Restrict collision by
		# the author-authored material slots, not by an arbitrary soup box.
		for index in part.mesh.get_surface_count():
			var material := part.get_active_material(index)
			if not material or material.resource_name not in only_materials:
				continue
			var arrays := part.mesh.surface_get_arrays(index)
			var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var indices = arrays[Mesh.ARRAY_INDEX]
			if indices != null and not indices.is_empty():
				for vertex_index in indices:
					triangles.append(change_basis * vertices[vertex_index])
			else:
				for point in vertices:
					triangles.append(change_basis * point)
	if triangles.size() < 3 or triangles.size() % 3 != 0:
		push_error("No valid support triangles for " + visual.name)
		return
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(triangles)
	var collision := CollisionShape3D.new()
	collision.shape = shape
	body.add_child(collision)


func _support_box(body: StaticBody3D, top_offset: Vector3, size: Vector3, yaw := 0.0) -> void:
	var shape := CollisionShape3D.new()
	var volume := BoxShape3D.new()
	volume.size = size
	shape.shape = volume
	shape.position = top_offset - Vector3.UP * size.y * .5
	shape.rotation.y = yaw
	body.add_child(shape)


func _platform(top: Vector3, size: Vector3, parent: Node3D = null) -> AnimatableBody3D:
	var body := _landing(top, parent)
	_support_box(body, Vector3.ZERO, size)
	return body


func _material(color: Color, roughness := .75, metallic := 0.0, glow := Color.BLACK) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	if glow != Color.BLACK:
		material.emission_enabled = true
		material.emission = glow
		material.emission_energy_multiplier = .6
	return material


func _mesh(mesh: Mesh, pos: Vector3, material: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = pos
	parent.add_child(node)
	return node


func _model(path:String,bottom:Vector3,size:Vector3,parent:Node3D,distant_pine:bool=false)->Node3D:
	var packed:=load(path) as PackedScene
	var anchor:=Node3D.new()
	anchor.set_meta(&"art_source",path)
	parent.add_child(anchor)
	if packed==null:
		push_error("Missing visual asset: "+path)
		return anchor
	var specimen:=packed.instantiate() as Node3D
	anchor.add_child(specimen)
	# These original RetroWorld GLBs carry separate exporter LODs, including flat distant billboards.
	# Pick the fully modelled version here, never draw all LOD copies on top of each other.
	if path.begins_with(RETRO+"Vegetation/"):
		for part in specimen.find_children("*","MeshInstance3D",true,false):
			var label:=str(part.name).to_lower()
			if distant_pine:
				if "lod2" not in label:
					part.free()
				else:
					part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			elif "lod1" in label or "lod2" in label or "lod3" in label or "billboard" in label:
				part.free()
	var bounds:=_bounds(specimen,anchor)
	if bounds.size.x<.00001 or bounds.size.y<.00001 or bounds.size.z<.00001:
		push_error("Empty art bounds: "+path)
		return anchor
	var factor:=size/bounds.size
	var center:=Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	# An anchor stays at the requested floor position, so rotating/animating one ornament
	# never swings an off-centre imported pivot away from its real landing.
	var fitted:=Node3D.new()
	anchor.add_child(fitted)
	specimen.reparent(fitted)
	fitted.scale=factor
	fitted.position=-center*factor
	anchor.position=bottom
	return anchor

func _kit(id:String,p:Vector3,size:Vector3,parent:Node3D)->Node3D:
	var prop:=_model(KIT+id+".gltf",p,size,parent)
	var hard:=.75 if ("bell" in id or "sphere" in id or "lantern" in id or "train" in id) else .19
	if "plate" in id or "chocolate" in id: hard=.55
	var family := 0
	if "carpet" in id: family = 1
	elif "cookie" in id or "gingerbread" in id: family = 2
	elif "plate" in id or "chocolate" in id: family = 3
	elif "bell" in id or "lantern" in id: family = 4
	elif "present_sphere" in id: family = 5
	for part:MeshInstance3D in prop.find_children("*","MeshInstance3D",true,false):
		for ix in part.mesh.get_surface_count():
			var source:=part.get_active_material(ix) as StandardMaterial3D
			if not source:continue
			var key:=str(source.get_instance_id())+":"+str(hard)+":"+str(family)
			if not finish_cache.has(key):
				var coat:=ShaderMaterial.new()
				coat.shader=LACQUER
				coat.set_shader_parameter("atlas",source.albedo_texture if source.albedo_texture!=null else ATLAS)
				coat.set_shader_parameter("pigment",source.albedo_color)
				coat.set_shader_parameter("wear_map",PAINT_R)
				coat.set_shader_parameter("lacquer_normal",PAINT_N)
				coat.set_shader_parameter("hard_finish",hard)
				coat.set_shader_parameter("surface_family",family)
				if family == 1:
					coat.set_shader_parameter("fiber_normal",preload("res://assets/textures/dream_opaque/Fabric036_paired_gl.png"))
				coat.set_shader_parameter("glowing",.55 if "glow" in source.resource_name.to_lower() else 0.)
				finish_cache[key]=coat
			part.set_surface_override_material(ix,finish_cache[key])
	return prop

func _pine(p:Vector3,size:Vector3,parent:Node3D,yaw:float,index:int,distant:bool=false)->Node3D:
	var path:=FIR.replace("Abies_A.glb",["Abies_A.glb","Abies_B.glb","Abies_C.glb"][index%3])
	var tree:=_model(path,p,size,parent,distant)
	tree.rotation.y=yaw
	for part:MeshInstance3D in tree.find_children("*","MeshInstance3D",true,false):
		for ix in part.mesh.get_surface_count():
			var source:=part.get_active_material(ix) as StandardMaterial3D
			if not source or not source.albedo_texture:continue
			var key:=str(source.get_instance_id())+":pine"
			if not finish_cache.has(key):
				var finish:=ShaderMaterial.new()
				finish.shader=FROST
				finish.set_shader_parameter("atlas",source.albedo_texture)
				finish.set_shader_parameter("needles",source.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED or "Atlas" in source.albedo_texture.resource_path)
				finish_cache[key]=finish
			part.set_surface_override_material(ix,finish_cache[key])
	return tree


func _bounds(node: Node3D, root: Node3D) -> AABB:
	var result := AABB()
	var first := true
	var nodes := node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		nodes.append(node)
	for mesh: MeshInstance3D in nodes:
		if mesh.mesh == null:
			continue
		var local := root.global_transform.affine_inverse() * mesh.global_transform
		var box: AABB = local * mesh.get_aabb()
		result = box if first else result.merge(box)
		first = false
	return result


func _float_soldier() -> void:
	soldier.position = Vector3(-10.2, 19.3 + .52 * sin(elapsed * .83), -12.4)
	# Local +Z faces the table. Lean forward around the waist.
	soldier.rotation = Vector3(.24 + .035 * sin(elapsed * .64), .64, -.052 + .04 * sin(elapsed * .79))


func _play_loop(channel: AudioStreamPlayer, stream: AudioStreamOggVorbis, db: float) -> void:
	var loop := stream.duplicate() as AudioStreamOggVorbis
	loop.loop = true
	channel.stream = loop
	channel.volume_db = db
	if AudioServer.get_bus_index("Music") >= 0:
		channel.bus = &"Music"
	add_child(channel)
	channel.play()


func _score(delta: float) -> void:
	# Start the second recording at its opening, once per dream.
	if reveal <= 0 or music_mix >= 1:
		return
	if music_mix == 0:
		_play_loop(winter, preload("res://scenes/dreams/marusia_festive_dream/frost.ogg"), -80.0)
	music_mix = move_toward(music_mix, 1.0, delta / 4.5)
	var phase := smoothstep(0, 1, music_mix) * PI * .5
	holiday.volume_db = -12 + linear_to_db(maxf(.0001, cos(phase)))
	winter.volume_db = -11.5 + linear_to_db(maxf(.0001, sin(phase)))
	if music_mix >= 1:
		holiday.stop()


# Gameplay owns the milestones; atmosphere only consumes these numbers.
const FIRST_TREE_LANDING := 9
const EARLY_GRADE := [0.0, 0.0, .016, .028, .052, .094, .145, .196, .236, .265]
const GRADE_RELAX_SECONDS := 1.15
var earned_climb := 0.0

func _earned_at(index: int) -> float:
	if index <= FIRST_TREE_LANDING:
		return EARLY_GRADE[clampi(index, 0, FIRST_TREE_LANDING)]
	return lerpf(EARLY_GRADE.back(), 1.0,
		clampf(float(index - FIRST_TREE_LANDING) / maxf(1.0, route.size() - 1 - FIRST_TREE_LANDING), 0.0, 1.0))

func _advance_climb_grade(delta: float) -> void:
	if is_equal_approx(coldness, earned_climb):
		return
	var settled := minf(lerpf(coldness, earned_climb, 1.0 - exp(-delta / GRADE_RELAX_SECONDS)), coldness + .075 * delta)
	if absf(earned_climb - settled) < .0001:
		settled = earned_climb
	coldness = settled
	_update_atmosphere()

func _supported_landing() -> int:
	if not player.is_on_floor():
		return -1
	# Read the actual supporting body, not the character's Y, proximity to
	# a waypoint, an airborne trigger, or a wall the capsule is leaning on.
	for idx in player.get_slide_collision_count():
		var hit: KinematicCollision3D = player.get_slide_collision(idx)
		if hit.get_normal().dot(Vector3.UP) < .61:
			continue
		var collider: Object = hit.get_collider()
		if is_instance_valid(collider) and collider.has_meta(&"festive_landing"):
			return int(collider.get_meta(&"festive_landing"))
	# Floor snapping may preserve contact without emitting a fresh slide.
	# Short, radial foot samples also cover a safe landing at a visible edge.
	var space := get_world_3d().direct_space_state
	for offset in [Vector3.ZERO, Vector3(.20, 0, 0), Vector3(-.20, 0, 0),
			Vector3(0, 0, .20), Vector3(0, 0, -.20)]:
		var foot: Vector3 = player.global_position + offset
		var query := PhysicsRayQueryParameters3D.create(foot + Vector3.UP * .12, foot - Vector3.UP * .20, 1,
			[player.get_rid()])
		var hit := space.intersect_ray(query)
		if hit.is_empty() or hit.normal.dot(Vector3.UP) < .61:
			continue
		var collider: Object = hit.collider
		if is_instance_valid(collider) and collider.has_meta(&"festive_landing"):
			return int(collider.get_meta(&"festive_landing"))
	return -1

func _record_landing(index: int) -> void:
	if index < 0:
		return
	latest_landing = index
	if index > highest_landing:
		highest_landing = index
		earned_climb = maxf(earned_climb, _earned_at(index))
	if index in [5, 8, 15, 23] and index > checkpoint:
		checkpoint = index
	if index == bounce_index and player.velocity.y <= .01:
		player.velocity.y = 8.3
		_bounce()
		player.show_temp_hint("Холодец пружинит!", 1.5)

func _physics_process(delta: float) -> void:
	if room_entered:
		return
	# A respawn never resets an already-earned grade.
	_advance_climb_grade(delta)
	if recovering:
		return
	var pos: Vector3 = player.global_position
	elapsed += delta
	for drifter in drifters: drifter.glide(delta,pos)
	_float_soldier()
	reveal = atmosphere.advance_reveal(delta, highest_landing >= 7)
	_score(delta)
	crown.position.y = lerpf(-29.0, 0.0, reveal)
	_animate_landings()
	if not tree_solid and reveal >= 1.0:
		tree_solid = true
		for i in range(FIRST_TREE_LANDING, landings.size()):
			landings[i].collision_layer = 1
			landings[i].collision_mask = 1
		player.show_temp_hint("Ёлка поднялась. Огонёк покажет следующий прыжок.", 2.8)
	star_light.light_energy = 2.6 + .14 * sin(elapsed * 1.3)
	snow.global_position = pos + Vector3(0, 4, 0)
	snow.emitting = true
	var spoon := landing_position(soup_index)
	var broth_y := spoon.y - BOWL_ROOT_DROP + BROTH_FROM_ROOT
	if Vector2(pos.x - spoon.x, pos.z - spoon.z).length() < BROTH_RADIUS \
			and pos.y < broth_y + .02 and pos.y > spoon.y - BOWL_ROOT_DROP - .18:
		_return_to(soup_index - 2, "Нет, только не борщ…")
		return
	if pos.y < landing_position(checkpoint).y - 6.5:
		_return_to(checkpoint, "Ещё раз.")
		return
	_record_landing(_supported_landing())
	_place_route_guide()
	var local := threshold.to_local(pos)
	if reveal == 1 and absf(local.x) < .93 and local.y > -.12 and local.y < 2.9:
		if previous_depth > .18 and local.z <= .18:
			_enter_room()
	previous_depth = local.z


func _bounce() -> void:
	if wobble:
		wobble.kill()
	wobble = create_tween().set_trans(Tween.TRANS_SINE)
	wobble.tween_property(jelly_body, "scale", Vector3(1.17, .58, 1.17), .08)
	wobble.tween_property(jelly_body, "scale", Vector3(.9, 1.26, .9), .12)
	wobble.tween_property(jelly_body, "scale", Vector3.ONE, .42).set_trans(Tween.TRANS_ELASTIC)


func _update_atmosphere() -> void:
	atmosphere.set_climb(coldness)


func _return_to(index: int, caption: String) -> void:
	recovering = true
	latest_landing = index
	_place_route_guide()
	player.global_position = landing_position(index) + Vector3(0, .08, 0)
	player.velocity = Vector3.ZERO
	# Snap once to the trunk on recovery. Head and body remain under mouse
	# control immediately after this, not a separate scripted camera.
	var toward: Vector3 = tree_center - player.global_position
	var distance := Vector2(toward.x,toward.z).length()
	if distance > .05:
		player.rotation.y = atan2(-toward.x,-toward.z)
	var rise := maxf(.5,(route.back().y - player.head.global_position.y)*.42)
	player.head.rotation.x = clampf(atan2(rise,distance), .055, .27)
	player.reset_physics_interpolation()
	player.show_temp_hint(caption, 1.5)
	await get_tree().create_timer(.25).timeout
	recovering = false


func _make_snow()->void:
	# Atmosphere already lives in the game's sky/fog profile. No tiny white spheres.
	# Keep flakes as a screen-independent particle effect, using the original imported snowdrift mesh.
	snow=CPUParticles3D.new()
	snow.name="Snow"
	snow.amount=80
	snow.lifetime=4.2
	snow.emission_shape=CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents=Vector3(11,5,11)
	snow.direction=Vector3(.26,-1,.17)
	snow.spread=12.
	snow.gravity=Vector3(0,-.24,0)
	snow.initial_velocity_min=.6
	snow.initial_velocity_max=1.6
	snow.scale_amount_min=.008
	snow.scale_amount_max=.019
	var sample:Node3D=preload("res://assets/world_rework_art/final_rooms/yard_drift.glb").instantiate()
	var pieces:=sample.find_children("*","MeshInstance3D",true,false)
	if sample is MeshInstance3D:pieces.append(sample)
	if not pieces.is_empty(): snow.mesh=pieces[0].mesh
	sample.free()
	snow.emitting=false
	add_child(snow)


func _enter_room() -> void:
	if room_entered or SceneHandoff.busy:
		return
	room_entered = true
	# Warm the renumbered Red Room under the existing doorway fade.
	SceneHandoff.prepare(RED_ROOM)
	player.can_move = false
	player.set_look_enabled(false)
	player.velocity = Vector3.ZERO
	_sound(preload("res://assets/audio/story_a/threshold_chord.ogg"))
	var swallow := create_tween().set_parallel()
	for channel in [holiday, winter]:
		if channel.playing:
			swallow.tween_property(channel, "volume_db", -70.0, .76)
	swallow.tween_property(veil, "color:a", 1.0, .64)
	swallow.tween_property(player, "global_position", threshold.to_global(Vector3(0,.04,-.33)), .76)
	await swallow.finished
	# The shared Red Room hosts the festive audience and returns to the next morning.
	var result := await SceneHandoff.go(RED_ROOM, SceneHandoff.NORMAL, Callable(), true)
	if result != OK and is_inside_tree():
		player.global_position = threshold.to_global(Vector3(0, .10, 1.1))
		player.velocity = Vector3.ZERO
		player.reset_physics_interpolation()
		previous_depth = 1.1
		veil.color.a = 0.0
		winter.volume_db = -11.5
		player.can_move = true
		player.set_look_enabled(true)
		player.show_temp_hint("Дверь не открылась. Попробовать ещё раз.", 2.0)
		room_entered = false


const DECOR := "res://scenes/dreams/marusia_festive_dream/"

func _sandwich(parent:Node3D,p:Vector3,amount:float)->void:
	var toast:=_model(KITCHEN+"toast.glb",p,Vector3(1.90,.40,1.82)*amount,parent)
	_photo_dish(toast,preload(DECOR+"Salmon_caviar.jpg"),Vector4(.33,.698,.46,.085),Vector4(.32,.731,.232,.13),.44)
	var garnish:=_kit("gingerbread_man",p+Vector3(.32,.39,-.19)*amount,Vector3(.65,.055,.72)*amount,parent)
	garnish.rotation.y=-.61

func _photo_dish(item:Node3D,photo:Texture2D,crop:Vector4,side:Vector4,sheen:float,pattern: String="")->void:
	for part:MeshInstance3D in item.find_children("*","MeshInstance3D",true,false):
		if part.mesh==null:continue
		var bounds:=part.mesh.get_aabb()
		for ix in part.mesh.get_surface_count():
			var src:=part.get_active_material(ix)
			if not pattern.is_empty() and (src==null or not pattern in src.resource_name.to_lower()):continue
			var mat:=ShaderMaterial.new()
			mat.shader=preload("res://scenes/dreams/marusia_festive_dream/shaders/feast_food.gdshader")
			mat.set_shader_parameter("dish",photo)
			mat.set_shader_parameter("bbox_min",bounds.position)
			mat.set_shader_parameter("bbox_span",bounds.size)
			mat.set_shader_parameter("crop",crop)
			mat.set_shader_parameter("crust",side)
			mat.set_shader_parameter("dish_roughness",sheen)
			part.set_surface_override_material(ix,mat)

func _aspic(parent: Node3D, at: Vector3, size: Vector3) -> void:
	var dish := _model(KIT + "cookie.gltf", at, size, parent)
	_photo_dish(dish, preload(DECOR + "Sturgeon_Aspic.jpg"),
		Vector4(.49,.54,.56,.63), Vector4(.48,.53,.23,.62), .23)


func _sound(stream: AudioStream) -> void:
	var sound := AudioStreamPlayer.new()
	add_child(sound)
	sound.stream = stream
	sound.volume_db = -11
	sound.finished.connect(sound.queue_free)
	sound.play()


func _door_trim(parent: Node3D, at: Vector3, size: Vector3, finish: Material) -> void:
	var profile := BoxMesh.new()
	profile.size = size
	_mesh(profile, at, finish, parent)


func _build_tree_door(base: Node3D, star: Node3D) -> void:
	# Original red-oak door from 964e3f5: solid jambs, brass, opening leaf
	# with raised panels and a round knob. Negative Z is inside the doorway.
	const Finish = preload("res://scenes/dreams/marusia_festive_dream/tree_door_finish.gd")
	var oak := Finish.wood(false, false)
	var rail := Finish.wood(true, false)
	var panel := Finish.wood(false, true)
	var brass := Finish.BRONZE
	for side: float in [-1.,1.]:
		_door_trim(base,Vector3(1.09*side,1.64,0),Vector3(.19,3.28,.25),oak)
		_door_trim(base,Vector3(1.04*side,1.64,.14),Vector3(.035,3.28,.035),brass)
	for y: float in [0.,3.28]:
		_door_trim(base,Vector3(0,y,0),Vector3(2.48,.15,.32),rail)
		_door_trim(base,Vector3(0,y,.17),Vector3(2.42,.034,.04),brass)
	var hinge := Node3D.new()
	hinge.name = "RedOakDoorLeaf"
	base.add_child(hinge)
	hinge.position = Vector3(1,0,.06)
	hinge.rotation.y = 1.99
	_door_trim(hinge,Vector3(-1,1.63,0),Vector3(2,3.18,.12),panel)
	for y: float in [.81,2.38]:
		_door_trim(hinge,Vector3(-1,y,-.07),Vector3(1.66,1.32,.08),oak)
		_door_trim(hinge,Vector3(-1,y,-.12),Vector3(1.51,1.18,.04),panel)
	var knob := SphereMesh.new()
	knob.radius = .08
	knob.height = .16
	knob.radial_segments = 24
	knob.rings = 12
	_mesh(knob,Vector3(-1.78,1.55,-.19),brass,hinge)
	Finish.install(base, star)
	atmosphere.install_door_fog(base)


func _build_invitation_door(base: Node3D) -> void:
	# The family vignette is separate from the playable threshold at the star.
	# Give it the same finished oak and bronze, without an iron gate across the opening.
	const Finish = preload("res://scenes/dreams/marusia_festive_dream/tree_door_finish.gd")
	var stile := Finish.wood(false, false)
	var rail := Finish.wood(true, false)
	var panel := Finish.wood(false, true)
	var frame := Node3D.new()
	frame.name = "FamilyDoorFrame"
	base.add_child(frame)
	for side: float in [-1., 1.]:
		_door_trim(frame, Vector3(1.18*side, 1.65, -.31), Vector3(.19, 3.3, .9), stile)
		_door_trim(frame, Vector3(1.24*side, 1.68, .17), Vector3(.24, 3.42, .11), stile)
	_door_trim(frame, Vector3(0, 3.32, -.31), Vector3(2.55, .19, .9), rail)
	_door_trim(frame, Vector3(0, 3.43, .17), Vector3(2.72, .16, .13), rail)
	_door_trim(frame, Vector3(0, -.05, -.34), Vector3(2.59, .16, .99), rail)

	var leaf := Node3D.new()
	leaf.name = "FamilyDoorLeaf"
	base.add_child(leaf)
	leaf.position = Vector3(1.08, .03, .11)
	leaf.rotation.y = 2.08
	_door_trim(leaf, Vector3(-1.08, 1.58, 0), Vector3(2.16, 3.16, .11), stile)
	for y: float in [.80, 2.35]:
		_door_trim(leaf, Vector3(-1.08, y, -.065), Vector3(1.77, 1.36, .07), rail)
		_door_trim(leaf, Vector3(-1.08, y, -.107), Vector3(1.62, 1.20, .032), panel)
	_door_trim(leaf, Vector3(-1.91, 1.54, -.08), Vector3(.13, .25, .065), Finish.BRONZE)
	var knob := SphereMesh.new()
	knob.radius = .074
	knob.height = .148
	knob.radial_segments = 24
	knob.rings = 12
	_mesh(knob, Vector3(-1.91, 1.56, -.16), Finish.BRONZE, leaf)

	# The room is behind the door's reveal, not wallpaper pasted to its front.
	var aperture := QuadMesh.new()
	aperture.size = Vector2(2.23, 3.33)
	var glow := ShaderMaterial.new()
	glow.shader = preload("res://scenes/dreams/marusia_festive_dream/shaders/family_threshold.gdshader")
	_mesh(aperture, Vector3(0, 1.66, -.80), glow, base)
	_lamp(base, Vector3(-.63, 2.88, .88), Color("#ffddbc"), 1.08, 4.6)

	# The Snow Road actor selects the Dinner roles by name. This resolves the
	# existing Liza and daughter rigs, including their painted layers and motion.
	var dinner := Node3D.new()
	dinner.name = "Dinner"
	base.add_child(dinner)
	_invitation_actor(dinner, &"Liza", 0, 1, Vector3(.55, .035, -.41), 2.95, .50)
	_invitation_actor(dinner, &"Daughter", 1, 0, Vector3(-.56, .035, -.19), 2.21, .08)


func _invitation_actor(parent: Node3D, actor_name: StringName, role: int, pose: int, rest: Vector3, height: float, delay: float) -> void:
	const TableauActor = preload("res://scenes/dreams/snow_road/tableau_actor.gd")
	var actor := TableauActor.new()
	actor.name = actor_name
	actor.role = role
	actor.next_pose = pose
	actor.alternate = false
	actor.stage_locked_facing = true
	actor.position = rest + Vector3(signf(rest.x)*.23, 0, 0)
	actor.rotation.z = .055*signf(rest.x)
	actor.scene_opacity = 0.0
	parent.add_child(actor)
	if actor.current:
		var density := float(actor.current.get_meta(&"texels_per_m", 512.0))
		var standing_height := maxf(float(actor.current.feet_pivot.y)/density, .1)
		actor.scale = Vector3.ONE*(height/standing_height)
	var peek := actor.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	peek.tween_property(actor, "rotation:z", .018*signf(rest.x), 1.3).set_delay(delay)
	peek.tween_property(actor, "position:x", rest.x, .97).set_delay(delay)
	peek.tween_property(actor, "scene_opacity", 1.0, .55).set_delay(delay)


func _begin_story() -> void:
	player.can_move = false
	player.set_look_enabled(false)
	var overlay := CanvasLayer.new()
	overlay.layer = 50
	add_child(overlay)
	overlay.add_child(veil)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.color = Color.BLACK
	overlay.add_child(caption)
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	caption.offset_bottom = -48
	caption.add_theme_font_size_override("font_size",28)
	caption.add_theme_constant_override("outline_size",6)
	caption.add_theme_color_override("font_outline_color",Color("#271523"))
	route_root.add_child(invitation)
	invitation.position = Vector3(0,22.7,-13)
	_build_invitation_door(invitation)
	add_child(intro_camera)
	intro_camera.position = Vector3(0,21.7,1.35)
	intro_camera.look_at(invitation.position + Vector3.UP*1.58)
	intro_camera.fov = 20
	intro_camera.make_current()
	opening_tween = create_tween()
	opening_tween.tween_property(veil,"color:a",0,.58)
	opening_tween.tween_callback(func(): caption.text = "Папа! Мы здесь!")
	opening_tween.tween_property(intro_camera,"fov",17.6,1.85)
	opening_tween.tween_callback(func(): caption.text = "Иди к нам, родной…")
	opening_tween.tween_interval(1.85)
	opening_tween.tween_callback(func(): _sound(preload("res://assets/audio/foley_b/wind_gust.ogg")))
	opening_tween.tween_property(invitation,"position",Vector3(0,30,-48),2.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	opening_tween.parallel().tween_property(invitation,"scale",Vector3.ONE*.05,1.1).set_delay(.98)
	for obj in invitation.find_children("*","GeometryInstance3D",true,false):
		opening_tween.parallel().tween_property(obj,"transparency",1.0,.92).set_delay(1.1)
	opening_tween.parallel().tween_property(caption,"modulate:a",0,.6)
	opening_tween.parallel().tween_property(intro_camera,"fov",75,1.85).set_delay(.65).set_trans(Tween.TRANS_SINE)
	opening_tween.parallel().tween_property(intro_camera,"rotation:x",-.25,1.42).set_delay(1.14).set_trans(Tween.TRANS_SINE)
	opening_tween.tween_callback(_release_player)


func _unhandled_input(event: InputEvent) -> void:
	if opening and opening_tween and event is InputEventKey and event.pressed and event.keycode == KEY_ENTER:
		opening_tween.kill()
		_release_player()
		get_viewport().set_input_as_handled()


func _release_player() -> void:
	opening = false
	caption.hide()
	veil.color.a = 0
	invitation.queue_free()
	player.get_node("Camera3D").make_current()
	intro_camera.queue_free()
	player.can_move = true
	player.set_look_enabled(true)
	player.show_temp_hint("Найти дверь. Они где-то там…",3.6)


const YARD := "res://assets/world_rework_art/dream_1/"
const TV := "res://assets/models/psx_furniture_clean/PSX_Furniture_1_Clean_GLB/GLB_Photo/tv_cabinet_crt.glb"

func _old_neighbourhood()->void:
	# A curved skyline crosses the climb, instead of marching down the snow-road lane.
	var anchors: Array[Vector3] = [Vector3(-27,4,-42),Vector3(32,14,-67),Vector3(-34,28,-84),
		Vector3(24,-7,-34),Vector3(39,29,-112),Vector3(-46,-2,-13),Vector3(-25,13,-114)]
	for i in anchors.size():
		var estate:=Node3D.new()
		route_root.add_child(estate)
		estate.position=anchors[i]
		estate.rotation.y=[-.48,.81,-.32,.30,-.76,.54,.24][i]
		var dim:=Vector3(17,21,10) if i%3==0 else (Vector3(21,14,9) if i%3==1 else Vector3(15,26,10))
		_model(FACADES[i%3],Vector3.ZERO,dim,estate)
		estate.name = "DriftingEstate%02d" % i
		_register_scenery_drift(estate, .80 + .03 * (i % 3), .61 + i * 1.76, 2, 1.8 + .22 * (i % 3), 59.0 + i * 2.7)
	for i in 2:
		var tv:=_model(TV,[Vector3(6,23,-14),Vector3(-12,33,-66)][i],Vector3(3.1,3.8,2.1),route_root)
		tv.rotation.y=[-.85,.46][i]
		_register_scenery_drift(tv, .43, 1.81 + i * 2.5, 1, .83, 37.0)
		for part:MeshInstance3D in tv.find_children("*","MeshInstance3D",true,false):
			for ix in part.mesh.get_surface_count():
				var original:=part.get_active_material(ix)
				if original and "screen_crt" in original.resource_name:
					var signal_mat:=ShaderMaterial.new()
					signal_mat.shader=preload("res://scenes/dreams/dream_0/apartment_crt.gdshader")
					part.set_surface_override_material(ix,signal_mat)


func _register_scenery_drift(prop: Node3D, mass: float, phase: float, tier: int, lift: float, travel: float) -> void:
	# Same swept-hull, weight-dependent lift and glide integration as Snow Road.
	# These decorative props stay outside the playable lane; no collision or
	# second motion script is added to them.
	prop.set_meta(&"drift_mass", mass)
	prop.set_meta(&"sway_phase", phase)
	prop.set_meta(&"sway_period", 19.0 + 2.8 * tier + phase * .48)
	prop.set_meta(&"drift_tier", tier)
	var drifter := ROAD.RoadDrifter.new(prop, null)
	drifter.settled = false
	drifter.near_radius = [11.0, 23.0, 48.0][tier]
	drifter.far_radius = [31.0, 65.0, 125.0][tier]
	drifter.maximum_lift = lift
	drifter.top_speed = maxf(drifter.top_speed, [.29, .36, .55][tier])
	drifter.hem_slide = [.24, .41, .72][tier]
	drifter.roll_limit = minf(drifter.roll_limit, [.12, .08, .04][tier])
	drifter.berth_x = maxf(drifter.clear_x + 1.5, absf(drifter.anchor.x) + 1.7 + tier)
	drifter.lane_at_shoulder = drifter.berth_x + .8
	drifter.elbow = 5.0 + float(tier)
	drifter.length_z = travel
	drifters.append(drifter)
