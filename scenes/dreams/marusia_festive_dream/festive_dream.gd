extends Node3D
## See README.md for asset sources.
const KITCHEN := "res://assets/models/kitchen_props/"
const FIR := "res://assets/retroworld/3D_Retro_World 0.01/GLTF/Vegetation/Trees/Picea Abies/Picea_Abies_A.glb"
const ANGEL := preload("res://scenes/characters/angelessa/angelessa_3d.tscn")
const CHAIR := "res://assets/models/psx_furniture_dirty/PSX_Furniture_1_GLB/GLB/side_table_round.glb"

@onready var player = $Player
var route: Array[Vector3] = []
var checkpoint := 0
var highest_landing := 0
var bounce_index := 1
var soup_index := 4
var room_entered := false
var environment: Environment
var sky_material: ProceduralSkyMaterial
var sun: DirectionalLight3D
var coldness := 0.0
var recovering := false
var route_root: Node3D
var room: Node3D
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
	_make_room()
	_make_snow()
	_play_loop(holiday, preload("res://scenes/dreams/marusia_festive_dream/feast.ogg"), -12.0)
	player.show_temp_hint("…Где я? Что это за стол?", 4.0)


func _make_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	sky_material = ProceduralSkyMaterial.new()
	sky_material.sky_curve = .28
	sky_material.sky_top_color = Color("#45517c")
	sky_material.sky_horizon_color = Color("#b695aa")
	sky_material.ground_bottom_color = Color("#637c8e")
	sky_material.ground_horizon_color = Color("#af94ab")
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d8e6e5")
	environment.ambient_light_energy = 0.52
	environment.fog_enabled = true
	environment.fog_light_color = Color("#bea1ac")
	environment.fog_density = 0.007
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -38, 0)
	sun.light_color = Color("#fff0cf")
	sun.light_energy = .92
	sun.shadow_enabled = true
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
	rng.seed = 552
	for i in range(9):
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
	jelly_body = _mesh(jelly_mesh, jelly - Vector3(0, .325, 0), _material(Color("#d59148"), .2), route_root)
	var peas: Array[Vector3] = []
	for i in range(32):
		var theta := TAU * i / 32
		peas.append(Vector3(1.19 * cos(theta),.33,1.19 * sin(theta)))
	_pearls(jelly_body,peas,.085,_material(Color("#69933b"),.32))
	for i in range(7):
		var theta := TAU * i / 7
		_round(jelly_body,Vector3(.72 * cos(theta),.32,.72 * sin(theta)),Vector3(.47,.055,.47),_material(Color("#e25917"),.32))
	var fork := Vector3(-.6, 21.2, -10.0)
	_platform(fork, Vector3(2.8, .35, 3.6), gold, false)
	_model(KITCHEN + "fork.glb", fork - Vector3(0, .35, 0), Vector3(2.8, .35, 3.6), route_root)
	var bread := Vector3(.3, 21.7, -14.4)
	_platform(bread, Vector3(3.2, .6, 3.1), cream, false)
	_sandwich(route_root, bread - Vector3.UP * .91, 1.75)
	var spoon := Vector3(.6, 22.2, -19)
	_platform(spoon, Vector3(2.1, .32, 3.4), gold, false)
	_model(KITCHEN + "bowl_01.glb", spoon - Vector3(0, 1.6, 0), Vector3(7, 1.3, 7), route_root)
	var soup := CylinderMesh.new()
	soup.top_radius = 3.1
	soup.bottom_radius = 3.1
	soup.height = .08
	_mesh(soup, spoon - Vector3(0, .24, 0), _material(Color("#831b24"), .25), route_root)
	_model(KITCHEN + "spoon.glb", spoon - Vector3(0, .18, 0), Vector3(2.1, .18, 3.4), route_root)
	_gift(Vector3(-.3, 22.3, -24), Vector3(3.4, 1.9, 3.5), red)
	_gift(Vector3(.5, 22.8, -29), Vector3(3.8, 2.8, 3.9), green)
	var axe := Vector3(0, 23.1, -39)
	_platform(axe, Vector3(2.9, .8, 13), Color("#654936"), true)
	_box(Vector3(0, 22.8, -44), Vector3(6, .6, 5), _material(Color("#8b9b9b"), .26, .85), route_root)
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
		if child != crown and not child is StaticBody3D:
			child.reparent(crown)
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
	var at := Vector3(0,3,-1.65)
	_model(DECOR + "christmas-tree-star-gold.glb", at - Vector3.UP * 3.6, Vector3(7,7.2,1.8), doorway)
	_box(at - Vector3(0, 1.45, -.34), Vector3(1.4, 2.4, .18), _material(Color("#ffd9a1"), .4, 0, Color("#b44b33")), doorway)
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


func _model(path: String, bottom: Vector3, size: Vector3, parent: Node3D) -> void:
	var packed := load(path) as PackedScene
	if packed == null:
		return
	var wrapper := Node3D.new()
	parent.add_child(wrapper)
	var model := packed.instantiate() as Node3D
	wrapper.add_child(model)
	var bounds := _bounds(model, wrapper)
	if bounds.size.x < .0001 or bounds.size.y < .0001 or bounds.size.z < .0001:
		wrapper.queue_free()
		return
	wrapper.scale = size / bounds.size
	var origin := Vector3(bounds.get_center().x, bounds.position.y, bounds.get_center().z)
	wrapper.position = bottom - origin * wrapper.scale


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
	stream.loop = true
	channel.stream = stream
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
	winter.volume_db = -7.5 + linear_to_db(maxf(.0001, sin(phase)))
	if music_mix >= 1:
		holiday.stop()


func _physics_process(delta: float) -> void:
	if room_entered or recovering:
		return
	var pos: Vector3 = player.global_position
	var target_coldness := smoothstep(24.0, 49.0, -pos.z)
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
	star_light.light_energy = 2.5 + .55 * sin(elapsed * 2.1)
	snow.global_position = pos + Vector3(0, 4, 0)
	snow.emitting = coldness > .28
	var spoon := route[soup_index]
	if Vector2(pos.x - spoon.x, pos.z - spoon.z).length() < 3.1 and pos.y < spoon.y - .16 and pos.y > spoon.y - 2.0:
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
	if highest_landing == route.size() - 1 and pos.distance_to(route.back()) < 2.6:
		_enter_room.call_deferred()


func _bounce() -> void:
	if wobble:
		wobble.kill()
	wobble = create_tween().set_trans(Tween.TRANS_SINE)
	wobble.tween_property(jelly_body, "scale", Vector3(1.17, .58, 1.17), .08)
	wobble.tween_property(jelly_body, "scale", Vector3(.9, 1.26, .9), .12)
	wobble.tween_property(jelly_body, "scale", Vector3.ONE, .42).set_trans(Tween.TRANS_ELASTIC)


func _update_atmosphere() -> void:
	environment.fog_density = lerpf(.007, .01, coldness)
	environment.fog_light_color = Color("#bea1ac").lerp(Color("#758c9b"), coldness)
	environment.ambient_light_color = Color("#d8e6e5").lerp(Color("#8fa6c0"), coldness)
	sky_material.sky_top_color = Color("#45517c").lerp(Color("#3d5267"), coldness)
	sky_material.sky_horizon_color = Color("#b695aa").lerp(Color("#91a7b3"), coldness)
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


func _make_room() -> void:
	room = Node3D.new()
	room.name = "RedRoom"
	room.position = Vector3(0, 10, 200)
	add_child(room)
	var dark := _material(Color("#350a19"), .83)
	var flooring := _material(Color("#1b080e"), .5)
	var body := StaticBody3D.new()
	room.add_child(body)
	var shape := CollisionShape3D.new()
	var floor := BoxShape3D.new()
	floor.size = Vector3(10, .5, 10)
	shape.shape = floor
	body.position = Vector3(0, -.25, 0)
	body.add_child(shape)
	_box(Vector3.ZERO, floor.size, flooring, body)
	_box(Vector3(0, 2.6, -5), Vector3(10, 5.2, .3), dark, room)
	_box(Vector3(-5, 2.6, 0), Vector3(.3, 5.2, 10), dark, room)
	_box(Vector3(5, 2.6, 0), Vector3(.3, 5.2, 10), dark, room)
	_box(Vector3(0, 2.6, 5), Vector3(10, 5.2, .3), dark, room)
	_box(Vector3(0, 5.2, 0), Vector3(10, .3, 10), dark, room)
	_model(CHAIR, Vector3(0, 0, -2.7), Vector3(.9, .7, .8), room)
	var angel := ANGEL.instantiate() as Node3D
	angel.position = Vector3(0, .2, -2.6)
	room.add_child(angel)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 3, -1)
	light.light_color = Color("#ff4c53")
	light.light_energy = 3.5
	light.omni_range = 9
	room.add_child(light)
	room.hide()


func _enter_room() -> void:
	if room_entered:
		return
	room_entered = true
	for channel in [holiday, winter]:
		if channel.playing:
			var fade := create_tween()
			fade.tween_property(channel, "volume_db", -70.0, 1.5)
			fade.tween_callback(channel.stop)
	room.show()
	snow.emitting = false
	route_root.hide()
	environment.fog_enabled = false
	environment.ambient_light_energy = .12
	sun.light_energy = 0.0
	player.global_position = room.global_position + Vector3(0, .1, 2.8)
	player.rotation.y = 0.0
	player.head.rotation.x = 0.0
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	player.set_dream_conventions(true, true)
	player.set_hud_suppressed(false)
	player.can_move = false
	await get_tree().create_timer(.7).timeout
	await player.say_manual_line("Зачем ты показала мне такой странный сон?", "ГГ")
	await player.say_manual_line("Это была не я.", "Ангелесса")
	await player.say_manual_line("Тогда кто? И почему те ангелы плакали? Кто была та женщина?", "ГГ")
	await player.say_manual_line("Об этом нам ещё предстоит поговорить.", "Ангелесса")
	player.show_temp_hint("Конец черновой версии сна.", 8.0)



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
	var columns := 64
	var rows := 48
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
	fabric.shader = Shader.new()
	fabric.shader.code = """
shader_type spatial;
render_mode cull_disabled;
void fragment(){
	vec2 p = UV * vec2(12.,9.);
	vec2 d = abs(fract(p)-.5);
	vec2 aa = max(fwidth(p),vec2(.002));
	vec2 plaid = smoothstep(vec2(.29)-aa,vec2(.29)+aa,d);
	float band = max(plaid.x,plaid.y)*.24 + plaid.x*plaid.y*.22;
	vec2 line = 1.-smoothstep(vec2(.011),vec2(.011)+aa,abs(d-.23));
	float trim = max(line.x,line.y)*clamp(1.-max(aa.x,aa.y)*4.,0.,1.);
	float hem = 1.-smoothstep(.004,.008,abs(max(abs(UV.x-.5),abs(UV.y-.5))-.46));
	ALBEDO = mix(mix(vec3(.30,.012,.029),vec3(.052,.006,.02),band*1.9),vec3(.95,.57,.19),max(trim*.52,hem));
	ROUGHNESS = .89;
}
"""
	_mesh(surface.commit(), top + Vector3.UP * .028, fabric, parent)


func _pearls(parent: Node3D, points: Array[Vector3], radius: float, mat: Material) -> void:
	var bead := SphereMesh.new()
	bead.radius = radius
	bead.height = radius * 2
	bead.radial_segments = 9
	bead.rings = 5
	bead.material = mat
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = bead
	batch.instance_count = points.size()
	for i in points.size():
		batch.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * (.91 + .12 * sin(i * 35.4))), points[i]))
	var holder := MultiMeshInstance3D.new()
	holder.multimesh = batch
	parent.add_child(holder)


func _sandwich(parent: Node3D, bottom: Vector3, amount: float) -> void:
	var snack := Node3D.new()
	parent.add_child(snack)
	snack.position = bottom
	snack.scale = Vector3.ONE * amount
	_round(snack, Vector3.UP * .15, Vector3(2.15,.37,1.52), _material(Color("#a6501f")))
	_round(snack, Vector3.UP * .23, Vector3(2.04,.30,1.44), _material(Color("#ffd795")))
	_round(snack, Vector3.UP * .30, Vector3(1.94,.256,1.35), _material(Color("#fff0bf"),.43))
	if parent != route_root:
		_round(snack,Vector3.UP*.4,Vector3(1.7,.26,1.15),_material(Color("#be350a"),.24))
		return
	var roe: Array[Vector3] = []
	for i in range(165):
		var r := sqrt(i / 165.0)
		roe.append(Vector3(.89 * r * cos(i * 2.4), .48 - .115 * r * r + .017 * sin(i * 73.1), .6 * r * sin(i * 2.4)))
	var salmon := _material(Color("#bb2603"), .18, .08, Color("#621502"))
	salmon.clearcoat_enabled = true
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
	const N := 210
	for j in range(N+1):
		for i in range(N+1):
			var x := (i - N / 2) * 2.7
			var z := (j - N / 2) * 3.4 - 32
			var y := _height(noise,x,z)
			terrain.add_vertex(Vector3(x,y,z))
			if i and j:
				var k := j * (N+1) + i
				for v in [k-N-2,k-N-1,k,k-N-2,k,k-1]:
					terrain.add_index(v)
	terrain.generate_normals()
	var alpine := ShaderMaterial.new()
	alpine.shader = Shader.new()
	alpine.shader.code = """
shader_type spatial;
varying vec3 world_normal;
varying vec3 point;
void vertex(){
	world_normal = NORMAL;
	point = VERTEX;
}
void fragment(){
	vec3 n = normalize(world_normal);
	float grit = .028*sin(point.x*.9+point.z)*sin(point.y*.76);
	float snowline = smoothstep(.46,.79,n.y+grit+clamp(point.y*.003,-.12,.24));
	ALBEDO = mix(vec3(.045,.054,.095),vec3(.69,.78,.97),snowline);
	ALBEDO *= mix(vec3(.40,.51,.73),vec3(1.,.87,.79),smoothstep(-35.,55.,point.y));
	ROUGHNESS = .92;
}
"""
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
	for i in range(9):
		var x := rng.randf_range(-28,28)
		var z := rng.randf_range(-80,10)
		_model(FIR,Vector3(x,_height(noise,x,z)-1,z),Vector3(10,22,10),route_root)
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
		_round(crown,pos-Vector3.UP*.22,Vector3(3.75,.48,3.72),_material(Color("#e1edfe")))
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

