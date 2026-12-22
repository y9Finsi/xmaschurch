extends Node3D
## See README.md for asset sources.
const KITCHEN := "res://assets/models/kitchen_props/"
const FIR := "res://assets/retroworld/3D_Retro_World 0.01/GLTF/Vegetation/Trees/Picea Abies/Picea_Abies_A.glb"
# The campaign owns the choice and the transition to Day 3.
const RED_ROOM := "res://scenes/dreams/dream_3.tscn"
const SNOW_FINISH := preload("res://assets/materials/grounds/snow.tres")
const FROST := preload("res://assets/shaders/winter_conifer.gdshader")
const Grade := preload("res://scripts/church_world_lut.gd")
var grade := Grade.new()
var world := WorldEnvironment.new()
var tree_solids: Array[StaticBody3D] = []
var tree_solid := false

@onready var player = $Player
var route: Array[Vector3] = []
var checkpoint := 0
var highest_landing := 0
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
var tables: Array[Node3D] = []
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
const SNOW_LANDINGS := [11,14,18,21,24,27,29]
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
	_play_loop(holiday, preload("res://scenes/dreams/marusia_festive_dream/feast.ogg"), -12.0)
	player.can_move = false
	player.set_look_enabled(false)
	# The bedroom handoff keeps the entire opening visible after the cover lifts.
	if SceneHandoff.covering(scene_file_path):
		await SceneHandoff.destination_revealed
	_begin_story()


func _make_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	sky_material = ShaderMaterial.new()
	sky_material.shader = preload("res://assets/shaders/winter_night_sky.gdshader")
	sky_material.set_shader_parameter("nadir",Color("#637c8e"))
	_grade_sky()
	var sky := Sky.new()
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d8e6e5")
	environment.ambient_light_energy = 0.52
	environment.fog_enabled = true
	environment.fog_light_color = Color("#a1b6ce")
	environment.fog_density = 0.007
	world.environment = environment
	grade.retarget(self, environment, .5, 0.0, true)
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -38, 0)
	sun.light_color = Color("#fff0cf")
	sun.light_energy = .92
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 38.0
	sun.shadow_opacity = .52
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = .83
	environment.fog_light_energy = .66
	environment.tonemap_white = 3.5
	add_child(sun)
	rim_key.name="CanopyFill"
	rim_key.rotation_degrees=Vector3(-23,134,0)
	rim_key.shadow_enabled=false
	add_child(rim_key)
	_update_atmosphere()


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
var current_grade_bin := 100
var rim_key := DirectionalLight3D.new()

func _make_landscape() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 53119
	# Imported snowbanks and granite escarpments, not a generated triangle grid.
	for i in 12:
		var a := TAU*i/12.0
		var p := Vector3(sin(a)*100.,-37.+rng.randf_range(-4.,5.),-45.+cos(a)*105.)
		var crag := _model(RETRO+"Rocks/Rock_%02d.glb"%(1+i%6),p,Vector3(78.,rng.randf_range(31.,46.),60.),route_root)
		crag.rotation.y = a+.31
		_model(ROOM_ASSETS+"yard_drift.glb",p+Vector3.UP*24.,Vector3(52.,11.,43.),route_root).rotation.y = a-.54
	for i in 33:
		var side := -1. if i%2 else 1.
		var p := Vector3(side*rng.randf_range(17,89),rng.randf_range(-21,-12),rng.randf_range(-136,42))
		var h := rng.randf_range(10,24)
		_pine(p,Vector3(h*.53,h,h*.55),route_root,rng.randf_range(-PI,PI),i%3)
	_old_neighbourhood()
	# Two neighbouring feasts drift gently, with dishes and staff made by the same artists as the route.
	for i in 2:
		var table := Node3D.new()
		route_root.add_child(table)
		table.position = [Vector3(-15,19,-4),Vector3(17,15,-26)][i]
		tables.append(table)
		_model(KITCHEN+"table_02.glb",Vector3(0,-3.3,0),Vector3(6.6,3.3,4.8),table)
		_kit("carpet_round_large",Vector3.ZERO,Vector3(5.5,.075,4.15),table)
		_kit("hot_chocolate_decorated",Vector3(-1.5,.1,-.9),Vector3(1,.95,.9),table)
		_kit("gingerbread_house_decorated",Vector3(.95,.1,-.5),Vector3(2.1,2.1,1.9),table)
		_kit("plate_decorated_B",Vector3(-.6,.1,1.1),Vector3(1.85,.38,1.85),table)

func _make_route() -> void:
	var start := Vector3(0,20,0)
	_platform(start,Vector3(7,.7,6))
	_model(KITCHEN+"table_01.glb",start-Vector3.UP*3.85,Vector3(7,3.85,6),route_root)
	_kit("carpet_round_large",start,Vector3(6.4,.05,5.25),route_root)
	_kit("plate_decorated_A",Vector3(-1.98,20.06,-.66),Vector3(2.1,.37,2.05),route_root)
	_model(KITCHEN+"clean_plate.glb",Vector3(1.87,20.06,-1.13),Vector3(2.3,.19,2.35),route_root)
	_sandwich(route_root,Vector3(1.87,20.26,-1.13),.94)
	_kit("hot_chocolate_decorated",Vector3(2.42,20.05,-2.16),Vector3(.8,.96,.8),route_root)
	soldier.name = "FloatingNutcracker"
	route_root.add_child(soldier)
	_model(DECOR+"nutcracker-soldier.glb",Vector3.DOWN*7,Vector3(5.23,14,4.59),soldier)
	_float_soldier()
	player.position.z = 1.35
	player.head.rotation.x = -.25
	_lamp(route_root,Vector3(1.1,22.55,-1.1),Color("#ffcf85"),.68,6.8)
	for i in 3:
		var cup := _model(KITCHEN+"glass_of_water_02.glb",[Vector3(-4.3,18.3,-10.8),Vector3(6.5,20.2,-9.6),Vector3(4.5,21.6,-12.1)][i],Vector3(1.45,3.1,1.45),route_root)
		cup.rotation.z = [-.21,.25,-.16][i]
	var jelly := Vector3(0,20.3,-5.8)
	_platform(jelly,Vector3(3.2,.65,3.2))
	_model(KITCHEN+"clean_plate.glb",jelly-Vector3.UP*.94,Vector3(4.12,.33,4.12),route_root)
	jelly_body=Node3D.new()
	route_root.add_child(jelly_body)
	jelly_body.position=jelly-Vector3.UP*.63
	_feast_dish(jelly_body,Vector3.ZERO,Vector3(3.22,.63,3.20),true)
	var fork := Vector3(-.6,21.2,-10)
	_platform(fork,Vector3(2.8,.35,3.6))
	_model(KITCHEN+"fork.glb",fork-Vector3.UP*.35,Vector3(2.8,.35,3.6),route_root)
	var bread:=Vector3(.3,21.7,-14.4)
	_platform(bread,Vector3(3.2,.6,3.1))
	_sandwich(route_root,bread-Vector3.UP*.68,1.70)
	var spoon:=Vector3(.6,22.2,-19)
	_platform(spoon,Vector3(2.1,.32,3.4))
	_feast_dish(route_root,spoon-Vector3.UP*1.65,Vector3(7.05,1.45,7.05),false)
	_model(KITCHEN+"spoon.glb",spoon-Vector3.UP*.18,Vector3(2.1,.18,3.4),route_root)
	for i in 2:
		var pos: Vector3=[Vector3(-.3,22.3,-24),Vector3(.5,22.8,-29)][i]
		var size: Vector3=[Vector3(3.4,1.9,3.5),Vector3(3.8,2.8,3.9)][i]
		_platform(pos,size)
		_kit(["present_C_red","present_A_green"][i],pos-Vector3.UP*size.y,Vector3(size.x,size.y*1.07,size.z),route_root)
	_platform(Vector3(0,23.1,-39),Vector3(2.9,.8,13))
	_hatchet()
	var ledge:=Vector3(0,23.1,-45)
	_platform(ledge,Vector3(6,.6,4))
	_model(ROOM_ASSETS+"yard_branch.glb",ledge-Vector3.UP*.81,Vector3(6.7,.76,4),route_root)
	var first_tree_visual:=route_root.get_child_count()
	route_root.add_child(crown)
	_pine(Vector3(0,8.7,-63),Vector3(15.6,31.9,15.7),crown,.59,0)
	# The authored crown opens toward each landing; the gap is deliberately kept free around the head.
	var radii: Array[float]=[11.9,10,6.6,4.2,6,9,10.6,8,5.1,3.8,6.4,9,8.5,6.4,4,3.6,6.4,7.5,5,5.3,5.25,5.3]
	var angle:=0.
	for i in radii.size():
		var radius:=radii[i]
		if i:
			var prev:=radii[i-1]
			angle+=acos((prev*prev+radius*radius-5.35*5.35)/(2.*prev*radius))
		var p:=Vector3(sin(angle)*radius,23.7+.79*i,-63+cos(angle)*radius)
		_platform(p,Vector3(3.4,.38,3.4) if route.size() in SNOW_LANDINGS else Vector3(3.3,.35,3.3))
		if route.size()-1 in SNOW_LANDINGS:
			_branch_landing(p,angle,i)
		else:
			_ornament(p,angle,i)
	var final:=Vector3(0,route.back().y+.65,-63)
	_platform(final,Vector3(4.5,.5,4))
	_kit("train_wagon",final-Vector3.UP*2.7,Vector3(4.65,2.7,4.05),crown)
	_make_star(final,angle)
	for child in route_root.get_children().slice(first_tree_visual):
		if child==crown: continue
		child.reparent(crown)
		if child is StaticBody3D:
			tree_solids.append(child)
			child.collision_layer=0
			child.collision_mask=0
	crown.hide()

func _branch_landing(p:Vector3,angle:float,index:int) -> void:
	var foot:=Vector3(0,p.y-1.42,-63)
	var outward:=Vector3(sin(angle),0,cos(angle))
	var reach:=Vector2(p.x,p.z+63.).length()
	var length:=reach+1.25
	var bough:=_model(ROOM_ASSETS+"yard_branch.glb",foot+outward*(length*.53),Vector3(length,1.06,1.38),crown)
	bough.rotation.y=atan2(-outward.z,outward.x)
	var drift:=_model(ROOM_ASSETS+"yard_drift.glb",p-Vector3.UP*.49,Vector3(3.72,.49,3.66),crown)
	drift.rotation.y=angle+.35
	var perch:=p-outward*2.18
	if index%2==0:
		_kit("candycane_small",perch-Vector3.UP*2.1,Vector3(.88,1.9,.35),crown).rotation.y=angle
	else:
		_kit("wreath",perch-Vector3.UP*1.94,Vector3(1.46,1.55,.37),crown).rotation.y=angle
	var lantern:=_kit("lantern_mini",perch-Vector3.UP*.38,Vector3(.58,.87,.58),crown)
	lantern.rotation.z=.09*sin(index)
	_lamp(crown,perch+Vector3.UP*.17,Color("#ffc984"),.39,3.35)
	# Authored sculpted needles frame the inner end; no generated leaf cards.
	_pine(foot+outward*(reach*.38)-Vector3.UP*2.35,Vector3(3.65,4.7,3.7),crown,angle+index,0)

func _ornament(p:Vector3,angle:float,index:int) -> void:
	var toy:String=["train_wagon","present_C_red","train_tender_presents_A","bell_decorated","present_sphere_B_blue","train_locomotive","present_A_green","present_sphere_A_red"][index%8]
	var h:=2.46 if "train" in toy else 2.85
	# Locomotive boiler, bell clapper, ribbon and wheels project below the playable top, as on a hanging toy.
	var prop:=_kit(toy,p-Vector3.UP*h,Vector3(3.5,h,3.35),crown)
	prop.rotation.y=angle+.34
	if "bell" in toy or "sphere" in toy or toy=="train_locomotive":
		_kit("cookie",p-Vector3.UP*.22,Vector3(3.18,.22,3.18),crown).rotation.y=angle

func _make_star(final:Vector3,angle:float)->void:
	var doorway:=Node3D.new()
	crown.add_child(doorway)
	doorway.position=final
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
	_build_door(threshold,false)
	# Two modelled beacons mark the front edge of the final landing without lifting the fog or sky.
	for side:float in [-1.,1.]:
		_kit("lantern_mini",Vector3(side*1.68,.04,.68),Vector3(.58,.88,.58),doorway)
		_lamp(doorway,Vector3(side*1.68,.85,.77),Color("#ffd09d"),1.35,3.8)
	star_light=_lamp(doorway,Vector3(-.72,2.3,1.62),Color("#f3ab8b"),2.6,6.5)

func _lamp(parent:Node3D,where:Vector3,color:Color,power:float,radius:float)->OmniLight3D:
	var lamp:=OmniLight3D.new()
	parent.add_child(lamp)
	lamp.position=where
	lamp.light_color=color
	lamp.light_energy=power
	lamp.omni_range=radius
	return lamp

func _platform(top:Vector3,size:Vector3)->void:
	route.append(top)
	var body:=StaticBody3D.new()
	body.position=top-Vector3.UP*size.y*.5
	body.name="Landing%02d"%(route.size()-1)
	route_root.add_child(body)
	var shape:=CollisionShape3D.new()
	var volume:=BoxShape3D.new()
	volume.size=size
	shape.shape=volume
	body.add_child(shape)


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


func _model(path:String,bottom:Vector3,size:Vector3,parent:Node3D)->Node3D:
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
			if "lod1" in label or "lod2" in label or "lod3" in label or "billboard" in label:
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
	for part:MeshInstance3D in prop.find_children("*","MeshInstance3D",true,false):
		for ix in part.mesh.get_surface_count():
			var source:=part.get_active_material(ix) as StandardMaterial3D
			if not source:continue
			var key:=str(source.get_instance_id())+":"+str(hard)
			if not finish_cache.has(key):
				var coat:=ShaderMaterial.new()
				coat.shader=LACQUER
				coat.set_shader_parameter("atlas",source.albedo_texture if source.albedo_texture!=null else ATLAS)
				coat.set_shader_parameter("pigment",source.albedo_color)
				coat.set_shader_parameter("wear_map",PAINT_R)
				coat.set_shader_parameter("lacquer_normal",PAINT_N)
				coat.set_shader_parameter("hard_finish",hard)
				coat.set_shader_parameter("glowing",.55 if "glow" in source.resource_name.to_lower() else 0.)
				finish_cache[key]=coat
			part.set_surface_override_material(ix,finish_cache[key])
	return prop

func _pine(p:Vector3,size:Vector3,parent:Node3D,yaw:float,index:int)->Node3D:
	var path:=FIR.replace("Abies_A.glb",["Abies_A.glb","Abies_B.glb","Abies_C.glb"][index%3])
	var tree:=_model(path,p,size,parent)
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


func _physics_process(delta: float) -> void:
	if room_entered or recovering:
		return
	var pos: Vector3 = player.global_position
	var approach:=.19*smoothstep(23.,49.,-pos.z)
	var climbed:=0.
	if highest_landing>=8 and route.size()>30:
		var allowed:=mini(highest_landing+1,route.size()-1)
		# A jump or a fall must not make the lighting flash. Only earned height counts.
		var y:=minf(pos.y,route[allowed].y)
		climbed=clampf(inverse_lerp(route[9].y,route.back().y,y),0.,1.)
	var target_coldness:=maxf(coldness,approach+.81*climbed)
	if coldness != target_coldness:
		coldness = move_toward(coldness, target_coldness, delta * .90)
		_update_atmosphere()
	elapsed += delta
	for drifter in drifters: drifter.glide(delta,pos)
	_float_soldier()
	for i in tables.size():
		tables[i].rotation.z = .055 * sin(elapsed * .72 + i * 2.4)
	reveal = maxf(reveal, smoothstep(34.0, 44.0, -pos.z))
	_score(delta)
	crown.visible = reveal > 0
	crown.position.y = -35.0 * (1.0 - reveal)
	if not tree_solid and is_equal_approx(reveal, 1.0):
		tree_solid = true
		for landing in tree_solids:
			landing.collision_layer = 1
			landing.collision_mask = 1
		player.show_temp_hint("Звезда на верхушке. К ней ведут ветви.", 2.8)
	star_light.light_energy = 2.6 + .14 * sin(elapsed * 1.3)
	snow.global_position = pos + Vector3(0, 4, 0)
	snow.emitting = true
	var spoon := route[soup_index]
	if Vector2(pos.x - spoon.x, pos.z - spoon.z).length() < 3.46 and pos.y < spoon.y - .16 and pos.y > spoon.y - 2.0:
		_return_to(soup_index - 2, "Нет, только не борщ…")
		return
	if pos.y < route[checkpoint].y - 6.5:
		_return_to(checkpoint, "Ещё раз.")
		return
	if player.is_on_floor():
		for i in range(route.size()):
			var distance := Vector2(pos.x - route[i].x, pos.z - route[i].z).length()
			if distance < 1.6 and absf(pos.y - route[i].y) < .22:
				if i in [5, 8, 15, 23] and i > checkpoint:
					checkpoint = i
				highest_landing = maxi(highest_landing, i)
				if i == bounce_index and player.velocity.y <= 0.01:
					player.velocity.y = 8.3
					_bounce()
					player.show_temp_hint("Холодец пружинит!", 1.5)
				break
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


func _grade_sky()->void:
	sky_material.set_shader_parameter("zenith",Color("#587e9d").lerp(Color("#142432"),coldness))
	sky_material.set_shader_parameter("horizon",Color("#e0cbbb").lerp(Color("#384654"),coldness))
	sky_material.set_shader_parameter("nadir",Color("#708b9b").lerp(Color("#273743"),coldness))
	sky_material.set_shader_parameter("cloud_weight",lerpf(.43,.83,coldness))
	sky_material.set_shader_parameter("horizon_blush",.29*(1.-coldness))

func _update_atmosphere()->void:
	var t:=smoothstep(0.,1.,coldness)
	# Retarget the game's existing physical LUT only when its bin actually changes.
	var signed_grade:=lerpf(.50,-.625,t)
	var bin:=roundi(signed_grade*8.)
	if bin!=current_grade_bin:
		current_grade_bin=bin
		grade.retarget(self,environment,signed_grade,0.,true)
	# The ascent does not stop at the axe. Shadows soften, contrast falls and
	# exposure and saturation recede together. Sky/fog/key work even without LUTs.
	environment.adjustment_enabled=true
	environment.adjustment_contrast=lerpf(1.025,.78,t)
	environment.adjustment_saturation=lerpf(.99,.62,t)
	environment.adjustment_brightness=lerpf(.95,.74,t)
	environment.tonemap_exposure=lerpf(.92,.44,t)
	environment.ambient_light_color=Color("#d6dfdf").lerp(Color("#91a4bc"),t)
	environment.ambient_light_energy=lerpf(.60,.34,t)
	environment.fog_density=lerpf(.006,.026,t)
	environment.fog_light_color=Color("#b7c8ce").lerp(Color("#374756"),t)
	environment.fog_light_energy=lerpf(.74,.50,t)
	sun.light_color=Color("#ffdda4").lerp(Color("#aac2d2"),t)
	sun.light_energy=lerpf(1.04,.39,t)
	sun.shadow_opacity=lerpf(.48,.16,t)
	rim_key.light_color=Color("#c5d5ef").lerp(Color("#83abc7"),t)
	rim_key.light_energy=lerpf(.30,.20,t)
	_grade_sky()


func _return_to(index: int, caption: String) -> void:
	recovering = true
	player.global_position = route[index] + Vector3(0, .08, 0)
	player.velocity = Vector3.ZERO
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
	# The original red room still performs its dialogue, choice and morning handoff.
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

func _feast_dish(parent:Node3D,p:Vector3,size:Vector3,is_jelly:bool)->void:
	if is_jelly:
		var dish:=_model(KIT+"cookie.gltf",p,size,parent)
		_photo_dish(dish,preload(DECOR+"Sturgeon_Aspic.jpg"),Vector4(.49,.54,.56,.63),Vector4(.48,.53,.23,.62),.23)
	else:
		_model(KITCHEN+"bowl_01.glb",p,size,parent)
		# Use the actual liquid geometry from the game's glass-of-water prop, rather than a new cylinder.
		var liquid:=_model(KITCHEN+"glass_of_water_02.glb",p+Vector3.UP*(size.y*.58),Vector3(size.x*.89,size.y*.40,size.z*.89),parent)
		for part:MeshInstance3D in liquid.find_children("*","MeshInstance3D",true,false):
			var source:=part.mesh
			var skin:=ArrayMesh.new()
			for ix in source.get_surface_count():
				var material:=part.get_active_material(ix)
				if material==null or not "water" in material.resource_name.to_lower():continue
				skin.add_surface_from_arrays(source.surface_get_primitive_type(ix),source.surface_get_arrays(ix))
				skin.surface_set_material(skin.get_surface_count()-1,material)
			part.mesh=skin if skin.get_surface_count()>0 else null
		_photo_dish(liquid,preload(DECOR+"Borscht_served.jpg"),Vector4(.444,.441,.645,.664),Vector4(.55,.53,.18,.1),.29)


func _sound(stream: AudioStream) -> void:
	var sound := AudioStreamPlayer.new()
	add_child(sound)
	sound.stream = stream
	sound.volume_db = -11
	sound.finished.connect(sound.queue_free)
	sound.play()


func _build_door(base:Node3D,warm:bool)->void:
	# The house door and the iron arch are finished, textured assets from the game.
	var arch:=_model("res://assets/models/molefay_church_fence/iron_rail_arch.glb",Vector3(0,-.05,-.10),Vector3(2.83,3.73,.46),base)
	arch.name="WroughtIronFrame"
	var hinge:=Node3D.new()
	base.add_child(hinge)
	hinge.position=Vector3(1.02,0,.03)
	hinge.rotation.y=1.99
	_model("res://assets/models/psx_furniture_clean/PSX_Furniture_1_Clean_GLB/GLB_Photo/door_house.glb",Vector3(-1,0,0),Vector3(2,3.24,.17),hinge)
	# Shader carriers only: no placeholder box/plane represents a physical prop.
	var aperture:=QuadMesh.new()
	aperture.size=Vector2(2.08,3.31)
	if warm:
		var glow:=ShaderMaterial.new()
		glow.shader=preload("res://scenes/dreams/marusia_festive_dream/shaders/family_threshold.gdshader")
		_mesh(aperture,Vector3(0,1.64,-.11),glow,base)
		_portrait(base,DECOR+"wife.png",.52,3.13,.01,.58)
		_portrait(base,DECOR+"daughter.png",-.55,2.29,.08,.08)
	else:
		var black:=StandardMaterial3D.new()
		black.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		black.albedo_color=Color("#05040b")
		_mesh(aperture,Vector3(0,1.64,-.11),black,base)
		for i in 3:
			var smoke:=ShaderMaterial.new()
			smoke.shader=preload("res://scenes/dreams/marusia_festive_dream/shaders/threshold_fog.gdshader")
			smoke.set_shader_parameter("layer_phase",i*1.73)
			var mist:=QuadMesh.new()
			mist.size=Vector2(3.2,4.35)
			var curl:=_mesh(mist,Vector3(0,1.56,.04+i*.17),smoke,base)
			curl.rotation.z=.24*sin(i*3.8)
			curl.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _portrait(base: Node3D, path: String, x: float, height: float, depth: float, delay: float) -> void:
	# The artist's local portraits are optional; the door and lines play without them.
	if "--without-local-family-art" in OS.get_cmdline_user_args() or not ResourceLoader.exists(path, "Texture2D"):
		return
	var art := load(path) as Texture2D
	if not art:
		return
	var figure := Sprite3D.new()
	base.add_child(figure)
	figure.texture = art
	figure.pixel_size = height/art.get_height()
	figure.position = Vector3(x*1.88,height*.51,depth)
	figure.rotation.z = .12 * signf(x)
	figure.modulate.a = 0
	figure.no_depth_test = false
	figure.render_priority = 2 if depth > .05 else 1
	var peek := figure.create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
	peek.tween_property(figure,"rotation:z",.035*signf(x),1.3).set_delay(delay)
	peek.tween_property(figure,"position:x",x,.97).set_delay(delay)
	peek.tween_property(figure,"modulate:a",1,.5).set_delay(delay)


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
	_build_door(invitation,true)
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
		estate.set_meta(&"drift_mass",.87+.02*(i%3))
		estate.set_meta(&"sway_phase",.61+i*1.76)
		estate.set_meta(&"sway_period",24.+float(i%4)*4.)
		estate.set_meta(&"drift_tier",2)
		var floater:=ROAD.RoadDrifter.new(estate,null)
		# Use the Snow Road's mass, proximity, swept hull, response and glide integration.
		# Unlike that chapter's bottle, this stream passes *around* the festive crown.
		floater.settled=false
		floater.near_radius=22.
		floater.far_radius=82.
		floater.maximum_lift=.50+.08*(i%3)
		floater.hem_slide=.55
		floater.roll_limit=.036
		floater.berth_x=maxf(floater.clear_x+3.0,absf(floater.anchor.x)+2.4)
		floater.lane_at_shoulder=floater.berth_x+1.
		floater.elbow=4.8
		floater.length_z=18.+float(i%3)*3.2
		drifters.append(floater)
	for i in 2:
		var tv:=_model(TV,[Vector3(6,23,-14),Vector3(-12,33,-66)][i],Vector3(3.1,3.8,2.1),route_root)
		tv.rotation.y=[-.85,.46][i]
		for part:MeshInstance3D in tv.find_children("*","MeshInstance3D",true,false):
			for ix in part.mesh.get_surface_count():
				var original:=part.get_active_material(ix)
				if original and "screen_crt" in original.resource_name:
					var signal_mat:=ShaderMaterial.new()
					signal_mat.shader=preload("res://scenes/dreams/dream_1/apartment_crt.gdshader")
					part.set_surface_override_material(ix,signal_mat)


func _hatchet() -> void:
	var hatchet_mesh := preload("res://assets/world_rework_art/dream_1/dimon_wolf_psx_hatchet_2.glb").instantiate() as Node3D
	route_root.add_child(hatchet_mesh)
	hatchet_mesh.position = Vector3(0,22.72,-32.35)
	hatchet_mesh.rotation.x = -PI*.5
	hatchet_mesh.scale = Vector3(58,36,36)
	var finish := _material(Color.WHITE,.58,.12)
	finish.albedo_texture = preload("res://assets/world_rework_art/dream_1/dimon_wolf_psx_hatchet_2_hatchet.png")
	finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	for part: MeshInstance3D in hatchet_mesh.find_children("*","MeshInstance3D",true,false):
		part.material_override = finish
