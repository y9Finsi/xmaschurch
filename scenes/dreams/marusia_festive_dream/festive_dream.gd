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
var jelly_body: MeshInstance3D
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
	sun.shadow_enabled = false
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 13.0
	sun.shadow_opacity = .52
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_exposure = .83
	environment.fog_light_energy = .66
	environment.tonemap_white = 3.5
	add_child(sun)


func _make_landscape() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 53119
	_valley(rng)
	_old_neighbourhood()
	rng.seed = 552
	for i in range(6):
		var p := Vector3(rng.randf_range(12, 31) * (-1 if i % 2 == 0 else 1), rng.randf_range(9, 21), rng.randf_range(-30, 12))
		if i == 2:
			p.y -= 9
		var table := Node3D.new()
		route_root.add_child(table)
		table.position = p
		tables.append(table)
		_model(KITCHEN + "table_01.glb", Vector3.ZERO, Vector3(8, 4, 5), table)
		_cloth(table, Vector3.UP * 4, 8, 5)
		_model(DECOR + "christmas-cookies-plate.glb", Vector3(0,4,0), Vector3(3,.47,3), table)
		_model(DECOR + "christmas-lantern-candle.glb", Vector3(-2.6,4,0), Vector3(1.2,2.4,1.2), table)
		_sandwich(table,Vector3(2.4,4,0),1.0)
		var drift := table.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		var duration := rng.randf_range(2.4, 4.2)
		var lift := rng.randf_range(.6, 1.4) * (-1 if i % 2 else 1)
		drift.tween_property(table, "position:y", p.y + lift, duration)
		drift.tween_property(table, "position:y", p.y, duration)


func _make_route() -> void:
	# Top coordinates, so the player rests naturally above each collider.
	var start := Vector3(0, 20, 0)
	_platform(start, Vector3(7, .7, 6), cream, false)
	_model(KITCHEN + "table_01.glb", start - Vector3(0, 4, 0), Vector3(7, 4, 6), route_root)
	_cloth(route_root,start,7,6)
	soldier.name = "FloatingNutcracker"
	route_root.add_child(soldier)
	_model(DECOR + "nutcracker-soldier.glb", Vector3.DOWN * 7, Vector3(5.23,14,4.59), soldier)
	_float_soldier()
	_model(DECOR + "christmas-lantern-candle.glb",Vector3(2.42,20,-2.35),Vector3(.88,1.8,.88),route_root)
	_model(DECOR + "christmas-cookies-plate.glb",Vector3(-1.58,20,-.94),Vector3(1.9,.30,1.9),route_root)
	_model(KITCHEN + "clean_plate.glb",Vector3(1.62,20,-1.30),Vector3(2.45,.21,2.45),route_root)
	_sandwich(route_root,Vector3(1.62,20.16,-1.30),.97)
	_flute(Vector3(-3.3,18.3,-10.8),-.23)
	_flute(Vector3(5.5,20.2,-9.6),.26)
	_flute(Vector3(3.2,21.6,-11.2),-.18)
	player.position.z = 1.35
	player.head.rotation.x = -.25
	var candle := OmniLight3D.new()
	candle.position = Vector3(2.26,20.8,-2.04)
	candle.light_color = Color("#ffad50")
	candle.light_energy = 3
	candle.omni_range = 3
	route_root.add_child(candle)
	var jelly := Vector3(0, 20.3, -5.8)
	_platform(jelly, Vector3(3.2, .65, 3.2), Color("#c18a64"), false)
	var jelly_mesh := CylinderMesh.new()
	jelly_mesh.top_radius = 1.45
	jelly_mesh.bottom_radius = 1.7
	jelly_mesh.height = .65
	_model(KITCHEN + "clean_plate.glb", jelly - Vector3.UP * .9, Vector3(4.1,.33,4.1),route_root)
	var aspic := _food_surface(preload(DECOR+"Sturgeon_Aspic.jpg"),Vector4(.49,.54,.56,.63),Vector2(2.9,2.9),Vector4(.48,.53,.23,.62),Color("#ffdbb0"))
	jelly_body = _mesh(jelly_mesh, jelly - Vector3(0, .325, 0), aspic, route_root)
	var peas: Array[Vector3] = []
	for i in range(16):
		var theta := TAU * i / 16
		peas.append(Vector3(1.19 * cos(theta),.33,1.19 * sin(theta)))
	_pearls(jelly_body,peas,.085,_material(Color("#69933b"),.32))
	for i in range(3):
		var theta := TAU * i / 3
		var egg := Vector3(.82 * cos(theta),.318,.82 * sin(theta))
		_round(jelly_body,egg,Vector3(.62,.10,.53),_material(Color("#fff4d7"),.31))
		_round(jelly_body,egg+Vector3.UP*.047,Vector3(.31,.045,.30),_material(Color("#f4b433"),.38))
		for petal in 5:
			var a := TAU*petal/5
			_round(jelly_body,-egg*.80+Vector3(.115*cos(a),.64,.115*sin(a)),Vector3(.22,.06,.22),_material(Color("#ef6510"),.31))
	var fork := Vector3(-.6, 21.2, -10.0)
	_platform(fork, Vector3(2.8, .35, 3.6), gold, false)
	_model(KITCHEN + "fork.glb", fork - Vector3(0, .35, 0), Vector3(2.8, .35, 3.6), route_root)
	var bread := Vector3(.3, 21.7, -14.4)
	_platform(bread, Vector3(3.2, .6, 3.1), cream, false)
	_sandwich(route_root, bread - Vector3.UP * .91, 1.75)
	var spoon := Vector3(.6, 22.2, -19)
	_platform(spoon, Vector3(2.1, .32, 3.4), gold, false)
	var bowl := _model(KITCHEN + "bowl_01.glb", spoon - Vector3(0, 1.55, 0), Vector3(7.32, 1.51, 7.32), route_root)
	var porcelain := _material(Color("#f4e4cc"),.32)
	for dish in bowl.find_children("*","MeshInstance3D",true,false):
		dish.material_override = porcelain
	var soup := CylinderMesh.new()
	soup.top_radius = 3.46
	soup.bottom_radius = 3.15
	soup.height = .25
	var beet := _food_surface(preload(DECOR+"Borscht_served.jpg"),Vector4(.444,.441,.645,.664),Vector2(6.92,6.92),Vector4(.55,.53,.18,.1),Color.WHITE)
	_mesh(soup, spoon - Vector3(0, .325, 0), beet, route_root)
	var ladle := _model(KITCHEN + "spoon.glb", spoon - Vector3(0, .18, 0), Vector3(2.1, .18, 3.4), route_root)
	for metal in ladle.find_children("*","MeshInstance3D",true,false):
		metal.material_override = _material(Color("#ccd8e7"),.25,.56)
	_gift(Vector3(-.3, 22.3, -24), Vector3(3.4, 1.9, 3.5), red)
	_gift(Vector3(.5, 22.8, -29), Vector3(3.8, 2.8, 3.9), green)
	var axe := Vector3(0, 23.1, -39)
	_platform(axe, Vector3(2.9, .8, 13), Color("#654936"), false)
	_hatchet()
	_platform(Vector3(0, 23.1, -45), Vector3(6, .6, 4), gold, false)
	var first_tree_visual := route_root.get_child_count()
	route_root.add_child(crown)
	_model(DECOR + "christmas-tree-decorated.glb", tree_center, Vector3(7, 29, 7), crown)
	# The tree platform line curves around the branches while rising.
	var fairy: Array[Vector3] = []
	for i in range(168):
		var f := i / 168.0
		var r := 3.45 - 2.25 * f
		fairy.append(Vector3(r * sin(f * TAU * 5),20 + 19 * f,-63 + r * cos(f * TAU * 5)))
	var bulb := _material(cream, .3, 0, Color("#ffaf44"))
	bulb.emission_energy_multiplier = 5
	_pearls(crown, fairy, .115, bulb)
	var radii: Array[float] = [11.9,10,6.6,4.2,6,9,10.6,8,5.1,3.8,6.4,9,8.5,6.4,4,3.6,6.4,7.5,5,5.3,5.25,5.3]
	var angle := 0.0
	for i in radii.size():
		var radius := radii[i]
		if i:
			var prev := radii[i-1]
			angle += acos((prev*prev + radius*radius - 5.35*5.35)/(2*prev*radius))
		var pos := Vector3(sin(angle) * radius, 23.7 + .79 * i, -63 + cos(angle) * radius)
		var color := [red, gold, green, Color("#db862f")][i % 4] as Color
		if route.size() in SNOW_LANDINGS:
			_platform(pos,Vector3(3.4,.4,3.4),cream,false)
		else:
			_ornament(pos, color, i)
	var final := Vector3(0,route.back().y+.65,-63)
	_branches()
	_platform(final, Vector3(4.5, .5, 4), gold, false)
	_box(final - Vector3.UP * .25, Vector3(4.5, .5, 4), _material(gold), crown)
	_make_star(final, angle)
	for child in route_root.get_children().slice(first_tree_visual):
		if child == crown:
			continue
		child.reparent(crown)
		if child is StaticBody3D:
			tree_solids.append(child)
			child.collision_layer = 0
			child.collision_mask = 0
	crown.hide()


func _gift(pos: Vector3, size: Vector3, color: Color) -> void:
	_platform(pos, size, color, false)
	_model(DECOR + "christmas-gift-wrapped.glb", pos - Vector3.UP * size.y, Vector3(size.x, size.y * 1.18, size.z), route_root)

func _ornament(pos: Vector3, color: Color, index: int) -> void:
	_platform(pos, Vector3(3.3, .35, 3.3), color, false)
	if index % 4 == 1:
		_box(pos - Vector3.UP * .44, Vector3(3.3, .88, 3.3), _material(red, .32), crown)
		for x in [-1.12, 0.0, 1.12]:
			_box(pos + Vector3(x, -.44, 0), Vector3(.42, .9, 3.32), _material(cream), crown)
		return
	if index % 4 == 0:
		_model(DECOR + "christmas-bauble-red.glb",pos - Vector3.UP * 3.25,Vector3(3.35,4.2,3.35),crown)
		return
	var ball := SphereMesh.new()
	ball.radius = 1.65
	ball.height = 3.3
	ball.radial_segments = 24
	ball.rings = 12
	var ornament := _mesh(ball, pos - Vector3(0, 1.65, 0), _material(color, .28, .4 if index % 4 != 3 else 0.0), route_root)
	ornament.scale.y = .72 if index % 4 == 3 else .92
	ornament.position.y = pos.y - ornament.scale.y * 1.65 - .1
	var lid := CylinderMesh.new()
	lid.top_radius = 1.66
	lid.bottom_radius = 1.52
	lid.height = .24
	lid.radial_segments = 24
	lid.rings = 0
	_mesh(lid, pos - Vector3.UP * .12, _material(color, .4, .1, color * .28), crown)
	if index % 4 == 3:
		var leaf := _mesh(ball, pos + Vector3(.5, .04, 0), _material(green), crown)
		leaf.scale = Vector3(.32, .045, .15)
	else:
		_mesh(lid, ornament.position, _material(gold, .26, .6, gold * .45), crown)


func _make_star(final: Vector3, angle: float) -> void:
	var doorway := Node3D.new()
	crown.add_child(doorway)
	doorway.position = final
	doorway.rotation.y = angle
	var at := Vector3(0,2.4,-2.05)
	var star := CSGPolygon3D.new()
	var outline := PackedVector2Array()
	for i in 10:
		var a := PI*.5 + i*PI/5
		outline.append(Vector2(cos(a),sin(a))*(4.4 if i%2 == 0 else 2.15))
	star.polygon = outline
	star.depth = .38
	star.position = at
	star.material = _material(Color("#bd081f"), .28, .3, Color("#fc1020"))
	doorway.add_child(star)
	doorway.add_child(threshold)
	threshold.position.z = -1.32
	_build_door(threshold, false)
	var lamp := OmniLight3D.new()
	star_light = lamp
	lamp.position = at + Vector3(0, 0, 2)
	lamp.light_color = Color("#ff304a")
	lamp.light_energy = 2.5
	lamp.omni_range = 10
	doorway.add_child(lamp)


func _platform(top: Vector3, size: Vector3, color: Color, visible: bool) -> void:
	route.append(top)
	var body := StaticBody3D.new()
	body.position = top - Vector3(0, size.y * .5, 0)
	body.name = "Landing%02d" % (route.size() - 1)
	route_root.add_child(body)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	if visible:
		_box(Vector3.ZERO, size, _material(color), body)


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


func _box(pos: Vector3, size: Vector3, material: Material, parent: Node3D) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _mesh(mesh, pos, material, parent)


func _model(path: String, bottom: Vector3, size: Vector3, parent: Node3D) -> Node3D:
	var packed := load(path) as PackedScene
	if packed == null:
		return null
	var wrapper := Node3D.new()
	parent.add_child(wrapper)
	var model := packed.instantiate() as Node3D
	wrapper.add_child(model)
	var bounds := _bounds(model, wrapper)
	if bounds.size.x < .0001 or bounds.size.y < .0001 or bounds.size.z < .0001:
		wrapper.queue_free()
		return null
	wrapper.scale = size / bounds.size
	var origin := Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	wrapper.position = bottom - origin * wrapper.scale
	return wrapper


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
		grade.retarget(self, environment, -.625, 4.5, false)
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
	var target_coldness := maxf(coldness, smoothstep(24.0, 49.0, -pos.z))
	if coldness != target_coldness:
		coldness = move_toward(coldness, target_coldness, delta * .34)
		_update_atmosphere()
	elapsed += delta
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
	star_light.light_energy = 2.5 + .55 * sin(elapsed * 2.1)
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


func _grade_sky() -> void:
	sky_material.set_shader_parameter("zenith", Color("#426b9a").lerp(Color("#152139"),coldness))
	sky_material.set_shader_parameter("horizon", Color("#e6d4c7").lerp(Color("#46536b"),coldness))
	sky_material.set_shader_parameter("horizon_blush", .36*(1.0-coldness))


func _update_atmosphere() -> void:
	environment.fog_density = lerpf(.007, .01, coldness)
	environment.fog_light_color = Color("#a1b6ce").lerp(Color("#758c9b"), coldness)
	environment.ambient_light_color = Color("#d8e6e5").lerp(Color("#8fa6c0"), coldness)
	_grade_sky()
	sun.light_color = Color("#fff0cf").lerp(Color("#a8c6e7"), coldness)
	sun.light_energy = lerpf(.92, .6, coldness)


func _return_to(index: int, caption: String) -> void:
	recovering = true
	player.global_position = route[index] + Vector3(0, .08, 0)
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.show_temp_hint(caption, 1.5)
	await get_tree().create_timer(.25).timeout
	recovering = false


func _make_snow() -> void:
	snow = CPUParticles3D.new()
	snow.name = "Snow"
	snow.amount = 140
	snow.lifetime = 3.2
	snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	snow.emission_box_extents = Vector3(12, 4, 12)
	snow.direction = Vector3(.35, -1, .1)
	snow.spread = 12.0
	snow.gravity = Vector3(0, -.2, 0)
	snow.initial_velocity_min = 1.1
	snow.initial_velocity_max = 2.8
	var flake := SphereMesh.new()
	flake.radius = .025
	flake.height = .05
	flake.radial_segments = 5
	flake.rings = 3
	snow.mesh = flake
	snow.emitting = false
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

func _round(parent: Node3D, at: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radial_segments = 24
	sphere.rings = 12
	var obj := _mesh(sphere, at, mat, parent)
	obj.scale = size
	return obj


func _cloth(parent: Node3D, top: Vector3, width: float, depth: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 42
	var rows := 32
	for row in range(rows + 1):
		for col in range(columns + 1):
			var uv := Vector2(float(col) / columns, float(row) / rows)
			var x := (uv.x - .5) * (width + 2.4)
			var z := (uv.y - .5) * (depth + 2.4)
			var dx := maxf(absf(x) - width * .5, 0)
			var dz := maxf(absf(z) - depth * .5, 0)
			var drop := Vector2(dx, dz).length()
			var fold := .12 + .085 * sin(7.0 * (x + z)) + .045 * sin(13.0 * (x - z))
			surface.set_uv(uv)
			surface.add_vertex(Vector3(x - signf(x) * dx * (1.0 - fold), -.98 * drop, z - signf(z) * dz * (1.0 - fold)))
			if row and col:
				var k := row * (columns + 1) + col
				for idx in [k-columns-2, k-columns-1, k, k-columns-2, k, k-1]:
					surface.add_index(idx)
	surface.generate_normals()
	var fabric := ShaderMaterial.new()
	fabric.shader = preload("res://scenes/dreams/marusia_festive_dream/shaders/feast_cloth.gdshader")
	_mesh(surface.commit(), top + Vector3.UP * .028, fabric, parent)


func _pearls(parent: Node3D, points: Array[Vector3], radius: float, mat: Material) -> void:
	var bead := SphereMesh.new()
	bead.radius = radius
	bead.height = radius * 2
	bead.radial_segments = 8
	bead.rings = 3
	bead.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = bead
	batch.use_colors = mat is StandardMaterial3D and mat.vertex_color_use_as_albedo
	batch.instance_count = points.size()
	for i in points.size():
		if batch.use_colors:
			batch.set_instance_color(i,Color(1,.54,.32).lerp(Color(.62,.85,.66),.5+.5*sin(i*8.01)))
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (.91 + .12 * sin(i * 35.4))), points[i]))
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = batch
	parent.add_child(holder)


func _sandwich(parent: Node3D, bottom: Vector3, amount: float) -> void:
	var snack := Node3D.new()
	parent.add_child(snack)
	snack.position = bottom
	snack.scale = Vector3.ONE * amount
	var photo := preload(DECOR+"Salmon_caviar.jpg")
	var crust := _food_surface(photo,Vector4(.33,.698,.46,.085),Vector2.ONE,Vector4(.32,.731,.232,.13),Color.WHITE)
	var slice := CylinderMesh.new()
	slice.top_radius = .5
	slice.bottom_radius = .49
	slice.height = .3
	slice.radial_segments = 36
	var bread := _mesh(slice,Vector3.UP*.15,crust,snack)
	bread.scale = Vector3(2.12,1,1.51)
	_round(snack, Vector3.UP * .30, Vector3(1.94,.256,1.35), _material(Color("#fff0bf"),.43))
	var topping := _food_surface(photo,Vector4(.336,.523,.31,.14),Vector2.ONE,Vector4(.34,.526,.15,.057),Color.WHITE)
	_round(snack,Vector3.UP*.395,Vector3(1.79,.179,1.22),topping)
	if parent != route_root:
		return
	var roe: Array[Vector3] = []
	for i in range(165):
		var r := sqrt(i / 165.0)
		roe.append(Vector3(.89 * r * cos(i * 2.4), .49 - .073 * r * r + .024 * sin(i * 73.1), .6 * r * sin(i * 2.4)))
	var salmon := _material(Color("#dc3403"), .18, .06, Color("#801800"))
	salmon.clearcoat_enabled = true
	salmon.vertex_color_use_as_albedo = true
	_pearls(snack, roe, .061, salmon)


func _flute(at: Vector3, phase: float) -> void:
	var glass := Node3D.new()
	route_root.add_child(glass)
	glass.position = at
	var crystal := _material(Color("#fffbec"),.09,.24)
	crystal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	crystal.albedo_color.a = .24
	var rim := _material(Color("#f8ce79"),.19,.67)
	_round(glass, Vector3.ZERO, Vector3(.94,.105,.94), crystal)
	_round(glass, Vector3.UP * .67, Vector3(.09,1.5,.09), crystal)
	var cup := CylinderMesh.new()
	cup.top_radius = .45
	cup.bottom_radius = .23
	cup.height = 1.94
	cup.cap_top = false
	crystal.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh(cup, Vector3.UP * 2.19, crystal, glass)
	var wine := CylinderMesh.new()
	wine.top_radius = .36
	wine.bottom_radius = .21
	wine.height = 1.29
	_mesh(wine, Vector3.UP * 1.89, _material(Color("#e6a637"),.16,.19,Color("#995315")), glass)
	for h in [0.04,3.16]:
		var ring := TorusMesh.new()
		ring.inner_radius = .431
		ring.outer_radius = .466
		ring.rings = 32
		ring.ring_segments = 6
		_mesh(ring, Vector3.UP * h, rim, glass)
	var bubbles: Array[Vector3] = []
	for i in range(30):
		var y := 1.35 + i * .037
		var r := .229 + (y - 1.35) * .115
		bubbles.append(Vector3(r * cos(i * 1.7), y, r * sin(i * 1.7)))
	_pearls(glass,bubbles,.023,_material(cream,.1,0,cream))
	glass.rotation.z = phase
	var flight := glass.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for direction in [1,-1]:
		flight.tween_property(glass,"position:y",at.y + .47 * direction,2.4 + phase)
		flight.parallel().tween_property(glass,"rotation:z",phase + direction * .11,2.4 + phase)


func _height(noise: FastNoiseLite, x: float, z: float) -> float:
	var dist := Vector2(x, (z + 32.0) * .78).length()
	var ridge := smoothstep(42, 145, dist)
	var n := noise.get_noise_2d(x,z)
	return -51.0 + 14 * n + ridge * (54 + 58 * n) - 78 * smoothstep(222,275,dist)


func _valley(rng: RandomNumberGenerator) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 723
	noise.frequency = .006
	noise.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	noise.fractal_octaves = 6
	noise.fractal_gain = .39
	var terrain := SurfaceTool.new()
	terrain.begin(Mesh.PRIMITIVE_TRIANGLES)
	const N := 156
	for j in range(N+1):
		for i in range(N+1):
			var x := (i - N / 2) * 3.63
			var z := (j - N / 2) * 4.57 - 32
			var y := _height(noise,x,z)
			terrain.add_vertex(Vector3(x,y,z))
			if i and j:
				var k := j * (N+1) + i
				for v in [k-N-2,k-N-1,k,k-N-2,k,k-1]:
					terrain.add_index(v)
	terrain.generate_normals()
	var alpine := ShaderMaterial.new()
	alpine.shader = preload("res://scenes/dreams/marusia_festive_dream/shaders/winter_ridge.gdshader")
	var mountains := _mesh(terrain.commit(),Vector3.ZERO,alpine,route_root)
	mountains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var branches := StandardMaterial3D.new()
	branches.albedo_texture = load(FIR.replace(".glb","_Picea_Abies_BillboardAlbedo.png"))
	branches.uv1_scale = Vector3(.303,.565,1)
	branches.uv1_offset = Vector3(.348,.428,0)
	branches.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	branches.alpha_scissor_threshold = .35
	branches.cull_mode = BaseMaterial3D.CULL_DISABLED
	branches.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	branches.albedo_color = Color("#98bad7")
	var boughs := QuadMesh.new()
	boughs.material = branches
	boughs.size = Vector2(.61,1)
	var forest := MultiMesh.new()
	forest.transform_format = MultiMesh.TRANSFORM_3D
	forest.mesh = boughs
	forest.instance_count = 2600
	var count := 0
	for i in range(1300):
		var x := rng.randf_range(-100,100)
		var z := rng.randf_range(-140,76)
		var y := _height(noise,x,z)
		if y > 0 or absf(x - sin(z * .058) * 12) < 5:
			continue
		var h := rng.randf_range(4,11)
		var yaw := rng.randf_range(0,PI)
		for a in [yaw,yaw + PI*.5]:
			forest.set_instance_transform(count,Transform3D(Basis(Vector3.UP,a).scaled(Vector3.ONE*h),Vector3(x,y+.43*h,z)))
			count += 1
	forest.visible_instance_count = count
	var grove := MultiMeshInstance3D.new()
	grove.multimesh = forest
	grove.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	route_root.add_child(grove)
	for i in range(4):
		var x := rng.randf_range(-28,28)
		var z := rng.randf_range(-80,10)
		var fir := _model(FIR,Vector3(x,_height(noise,x,z)-1,z),Vector3(10,22,10),route_root)
		for tree_part: MeshInstance3D in fir.find_children("*","MeshInstance3D",true,false):
			for surface in tree_part.mesh.get_surface_count():
				var original := tree_part.get_active_material(surface) as StandardMaterial3D
				if original and original.albedo_texture:
					var winter_finish := ShaderMaterial.new()
					winter_finish.shader = FROST
					winter_finish.set_shader_parameter("atlas", original.albedo_texture)
					winter_finish.set_shader_parameter("needles", original.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or "Atlas" in original.albedo_texture.resource_path)
					tree_part.set_surface_override_material(surface,winter_finish)
	for i in range(10):
		var p := Vector3(rng.randf_range(-19,19), rng.randf_range(-14,6),-7-i*7)
		var parcel := Node3D.new()
		route_root.add_child(parcel)
		parcel.position = p
		parcel.rotation = Vector3(.32*i,.71*i,.25)
		_model(DECOR + ("christmas-gift-wrapped.glb" if i%2 else "christmas-bauble-red.glb"),Vector3.ZERO,Vector3(4,3.8 if i%2 else 6,4),parcel)
		var float_up := parcel.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		float_up.tween_property(parcel,"position:y",p.y+1.6,3+i*.2)
		float_up.tween_property(parcel,"position:y",p.y,3+i*.2)


func _branches() -> void:
	var trunk := CylinderMesh.new()
	trunk.bottom_radius = 1.65
	trunk.top_radius = .38
	trunk.height = 30
	_mesh(trunk,Vector3(0,25,-63),_material(Color("#542b1c")),crown)
	var needles := StandardMaterial3D.new()
	needles.albedo_texture = load(FIR.replace(".glb","_AtlasAlbedo.png"))
	needles.cull_mode = BaseMaterial3D.CULL_DISABLED
	needles.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	needles.alpha_scissor_threshold = .36
	needles.albedo_color = Color("#9ffff4")
	needles.backlight_enabled = true
	needles.backlight = Color("#33635a")
	var sprig := QuadMesh.new()
	sprig.size = Vector2(1,.54)
	sprig.center_offset.x = .5
	needles.uv1_scale = Vector3(.56,.30,1)
	needles.uv1_offset = Vector3(0,.15,0)
	sprig.material = needles
	var fans: Array[Transform3D] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 531
	# Prune the branches around the player's head and jump arc.
	for tier in range(14):
		var y := 16.0 + tier * 1.73
		for j in range(14):
			var a := TAU*j/14 + tier*.67
			var direction := Vector3(sin(a),0,cos(a))
			var origin := Vector3(0,y,-63)
			var reach := (15.8-tier*.94)*rng.randf_range(.85,1.08)
			for k in range(8,0,-1):
				var point := origin + direction * reach * k/8.0
				for land in route.slice(9):
					if y > land.y-1.1 and y < land.y+4.4 and Vector2(land.x-point.x,land.z-point.z).length() < 4.12:
						reach *= (k-1)/8.0
						break
			if reach > 1:
				_fronds(fans,origin,a,reach)
	for i in SNOW_LANDINGS:
		var pos := route[i]
		var root := Vector3(0,pos.y-.85,-63)
		var ray := pos-root
		var bough := _box(root+ray*.5-Vector3.UP*.13,Vector3(.58,.47,ray.length()+2),_material(Color("#623b24")),crown)
		bough.rotation.y = atan2(ray.x,ray.z)
		_fronds(fans,root,bough.rotation.y,ray.length()+2)
		_round(crown,pos-Vector3.UP*.22,Vector3(3.75,.48,3.72),SNOW_FINISH)
	# Two warm pinlights on the takeoff edge point to the next landing.
	var trail: Array[Vector3] = []
	for i in SNOW_LANDINGS:
		var toward := (route[i + 1] - route[i]) * Vector3(1, 0, 1)
		toward = toward.normalized()
		var side := Vector3(-toward.z, 0, toward.x)
		var lip := route[i] + toward * .98 + Vector3.UP * .04
		trail.append(lip - side * .29)
		trail.append(lip + side * .29)
	_pearls(crown, trail, .105, _material(cream, .48, 0, Color("#ffb85b")))
	var batch := MultiMesh.new()
	batch.mesh = sprig
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.instance_count = fans.size()
	for i in fans.size():
		batch.set_instance_transform(i,fans[i])
	var foliage := MultiMeshInstance3D.new()
	foliage.multimesh = batch
	foliage.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	crown.add_child(foliage)


func _fronds(fans: Array[Transform3D], base: Vector3, angle: float, reach: float) -> void:
	var axis := Vector3(sin(angle),0,cos(angle))
	var pieces := ceili(reach/1.7)
	for k in pieces:
		var foot := base + axis * (k * reach/pieces)
		var length := minf(3.35,reach-k*reach/pieces+.65)
		for s in [-1,0,1]:
			var frame := Basis(Vector3.UP,angle-PI*.5+s*.56)
			frame = frame * Basis(Vector3.RIGHT,1.45+s*.56)
			fans.append(Transform3D(frame.scaled(Vector3.ONE*length),foot))
			if s == 0:
				fans.append(Transform3D(frame*Basis(Vector3.RIGHT,1.5)*length,foot))


func _sound(stream: AudioStream) -> void:
	var sound := AudioStreamPlayer.new()
	add_child(sound)
	sound.stream = stream
	sound.volume_db = -11
	sound.finished.connect(sound.queue_free)
	sound.play()


func _build_door(base: Node3D, warm: bool) -> void:
	var oak := _material(Color("#472128"), .46)
	var panel := _material(Color("#852e2e"), .5)
	var brass := _material(gold, .25, .6, Color("#6a3316"))
	for side in [-1,1]:
		_box(Vector3(1.09*side,1.64,0),Vector3(.19,3.28,.25),oak,base)
		_box(Vector3(1.04*side,1.64,.14),Vector3(.035,3.28,.035),brass,base)
	for y in [0,3.28]:
		_box(Vector3(0,y,0),Vector3(2.48,.15,.32),oak,base)
		_box(Vector3(0,y,.17),Vector3(2.42,.034,.04),brass,base)
	var hinge := Node3D.new()
	base.add_child(hinge)
	hinge.position = Vector3(1,0,.06)
	hinge.rotation.y = 1.99
	_box(Vector3(-1,1.63,0),Vector3(2,3.18,.12),panel,hinge)
	for y in [.81,2.38]:
		_box(Vector3(-1,y,-.07),Vector3(1.66,1.32,.08),oak,hinge)
		_box(Vector3(-1,y,-.12),Vector3(1.51,1.18,.04),panel,hinge)
	_round(hinge,Vector3(-1.78,1.55,-.19),Vector3.ONE*.16,brass)
	var inside := _material(Color.BLACK)
	inside.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inside.albedo_color = Color("#ffde99") if warm else Color.BLACK
	_box(Vector3(0,1.63,-.16),Vector3(2.04,3.25,.04),inside,base)
	if warm:
		var light := ShaderMaterial.new()
		light.shader = preload("res://scenes/dreams/marusia_festive_dream/shaders/family_threshold.gdshader")
		var window := QuadMesh.new()
		window.size = Vector2(2.02,3.21)
		_mesh(window,Vector3(0,1.64,-.11),light,base)
		_portrait(base,DECOR + "wife.png",.52,3.13,.01,.58)
		_portrait(base,DECOR + "daughter.png",-.55,2.29,.08,.08)
	else:
		var smoke := ShaderMaterial.new()
		smoke.shader = preload("res://scenes/dreams/marusia_festive_dream/shaders/threshold_fog.gdshader")
		for i in 3:
			var layer := smoke.duplicate() as ShaderMaterial
			layer.set_shader_parameter("layer_phase", i * 1.73)
			var mist := QuadMesh.new()
			mist.size = Vector2(3.2,4.35)
			var curl := _mesh(mist,Vector3(0,1.56,.04+i*.17),layer,base)
			curl.rotation.z = .24*sin(i*3.8)
			curl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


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

func _old_neighbourhood() -> void:
	var skyline := [Vector3(-51,34,-63),Vector3(45,28,-76),Vector3(-25,-20,-54),
		Vector3(37,-16,-46),Vector3(-62,4,-94),Vector3(11,51,-117),
		Vector3(-62,38,-13),Vector3(66,43,-23),Vector3(52,-24,-94),
		Vector3(-55,-19,-8),Vector3(53,-12,14),Vector3(-31,12,65),
		Vector3(5,-16,-125),Vector3(72,16,-97)]
	for i in skyline.size():
		var estate := Node3D.new()
		route_root.add_child(estate)
		estate.position = skyline[i]
		estate.rotation.y = .45 + i * 1.37
		var size := Vector3(27,18,11) if i%2 else Vector3(16,25,13)
		_model(YARD+"cortino_panelak_%d.glb" % (1+i%2),Vector3.ZERO,size,estate)
		for mesh in estate.find_children("*","MeshInstance3D",true,false):
			mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var tvs := [Vector3(6.9,22.9,-10),Vector3(-6,23,-23),Vector3(7,25,-40),Vector3(-15,31,-63)]
	for i in tvs.size():
		var set_box := Node3D.new()
		route_root.add_child(set_box)
		set_box.position = tvs[i]
		set_box.rotation = Vector3(.06,-.66 if i%2==0 else .7,.12 if i%2 else -.15)
		_model(TV,Vector3.DOWN*2.7,Vector3(2.9,3.55,1.68),set_box)
		var drift := set_box.create_tween().set_loops().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		for side in [1,-1]:
			drift.tween_property(set_box,"position:y",tvs[i].y+side*.52,2.35+.3*i)
			drift.parallel().tween_property(set_box,"rotation:x",side*.12,2.35+.3*i)
		var tv_audio := AudioStreamPlayer3D.new()
		var tape := preload("res://assets/audio/story_a/old_tv.wav").duplicate() as AudioStreamWAV
		tape.loop_mode = AudioStreamWAV.LOOP_FORWARD
		tape.loop_end = roundi(tape.get_length()*tape.mix_rate)
		tv_audio.stream = tape
		tv_audio.unit_size = 5.0
		tv_audio.max_distance = 15
		tv_audio.volume_db = -13
		tv_audio.max_db = -11
		set_box.add_child(tv_audio)
		tv_audio.play(i*1.91)
		for mesh: MeshInstance3D in set_box.find_children("*","MeshInstance3D",true,false):
			if mesh.mesh.get_surface_count() < 7:
				mesh.hide()
				continue
			mesh.mesh = _screen_only(mesh.mesh)
			for idx in mesh.mesh.get_surface_count():
				var mat := mesh.get_active_material(idx)
				if mat and "screen_crt" in mat.resource_name:
					var static_screen := ShaderMaterial.new()
					static_screen.shader = preload("res://scenes/dreams/dream_1/apartment_crt.gdshader")
					mesh.set_surface_override_material(idx,static_screen)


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


func _food_surface(photo: Texture2D, region: Vector4, span: Vector2, side: Vector4, tint: Color) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://scenes/dreams/marusia_festive_dream/shaders/feast_food.gdshader")
	mat.set_shader_parameter("dish",photo)
	mat.set_shader_parameter("crop",region)
	mat.set_shader_parameter("crust",side)
	mat.set_shader_parameter("span",span)
	mat.set_shader_parameter("tint",tint)
	return mat


var tv_mesh: ArrayMesh

func _screen_only(source: Mesh) -> ArrayMesh:
	# The original set also contains a cupboard. Keep only the CRT above it.
	if tv_mesh:
		return tv_mesh
	tv_mesh = ArrayMesh.new()
	for i in source.get_surface_count():
		if "veneer" in source.surface_get_material(i).resource_name:
			continue
		var arrays := source.surface_get_arrays(i)
		var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for j in range(0,indices.size(),3):
			if vertices[indices[j]].y > .595 and vertices[indices[j+1]].y > .595 and vertices[indices[j+2]].y > .595:
				keep.append(indices[j])
				keep.append(indices[j+1])
				keep.append(indices[j+2])
		if keep.is_empty():
			continue
		arrays[Mesh.ARRAY_INDEX] = keep
		tv_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		tv_mesh.surface_set_material(tv_mesh.get_surface_count()-1,source.surface_get_material(i))
	return tv_mesh

