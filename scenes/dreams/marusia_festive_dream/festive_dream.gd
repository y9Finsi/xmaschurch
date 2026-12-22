extends Node3D
## Playable blockout of Marusia's festive dream. Existing project models are reused.
## Colored primitive props are temporary collision/scale studies for the art pass.

const KITCHEN := "res://assets/models/kitchen_props/"
const FIR := "res://assets/retroworld/3D_Retro_World 0.01/GLTF/Vegetation/Trees/Picea Abies/Picea_Abies_A.glb"
const ROCK := "res://assets/retroworld/3D_Retro_World 0.01/GLTF/Rocks/Rock_04.glb"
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
var tree_visuals: Array[GeometryInstance3D] = []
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
	player.show_temp_hint("…Где я? Что это за стол?", 4.0)


func _make_environment() -> void:
	environment = Environment.new()
	environment.background_mode = Environment.BG_SKY
	sky_material = ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color("#85b9d1")
	sky_material.sky_horizon_color = Color("#d9dce4")
	sky_material.ground_bottom_color = Color("#637c8e")
	sky_material.ground_horizon_color = Color("#e3ddd5")
	var sky := Sky.new()
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color("#d8e6e5")
	environment.ambient_light_energy = 0.75
	environment.fog_enabled = true
	environment.fog_light_color = Color("#c8dce2")
	environment.fog_density = 0.012
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -38, 0)
	sun.light_color = Color("#fff0cf")
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)


func _make_landscape() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 53119
	for i in range(25):
		var p := Vector3(rng.randf_range(-120, 120), -26, rng.randf_range(-200, 80))
		_model(ROCK, p, Vector3(rng.randf_range(24, 46), rng.randf_range(17, 36), rng.randf_range(22, 38)), route_root)
	for i in range(42):
		var p := Vector3(rng.randf_range(-40, 40), -5, rng.randf_range(-120, -43))
		var h := rng.randf_range(8, 15)
		_model(FIR, p, Vector3(h * .42, h, h * .42), route_root)
	for i in range(9):
		var p := Vector3(rng.randf_range(12, 31) * (-1 if i % 2 == 0 else 1), rng.randf_range(14, 30), rng.randf_range(-30, 12))
		_model(KITCHEN + "table_01.glb", p, Vector3(8, 4, 5), route_root)
		_model(KITCHEN + "clean_plate.glb", p + Vector3(0, 4, 0), Vector3(4, .45, 4), route_root)
		_model(KITCHEN + "toast.glb", p + Vector3(0, 4.45, 0), Vector3(1.7, .5, 1.7), route_root)


func _make_route() -> void:
	# Top coordinates, so the player rests naturally above each collider.
	var start := Vector3(0, 20, 0)
	_platform(start, Vector3(7, .7, 6), cream, false)
	_model(KITCHEN + "table_01.glb", start - Vector3(0, 4, 0), Vector3(7, 4, 6), route_root)
	var jelly := Vector3(0, 20.3, -5.8)
	_platform(jelly, Vector3(3.2, .65, 3.2), Color("#c18a64"), true)
	var jelly_mesh := CylinderMesh.new()
	jelly_mesh.top_radius = 1.45
	jelly_mesh.bottom_radius = 1.7
	jelly_mesh.height = .65
	_mesh(jelly_mesh, jelly - Vector3(0, .325, 0), _material(Color("#b97743"), .2), route_root)
	var fork := Vector3(-.6, 21.2, -10.0)
	_platform(fork, Vector3(2.8, .35, 3.6), gold, false)
	_model(KITCHEN + "fork.glb", fork - Vector3(0, .35, 0), Vector3(2.8, .35, 3.6), route_root)
	var bread := Vector3(.3, 21.7, -14.4)
	_platform(bread, Vector3(3.2, .6, 3.1), cream, false)
	_model(KITCHEN + "toast.glb", bread - Vector3(0, .6, 0), Vector3(3.2, .6, 3.1), route_root)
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
	_model(FIR, tree_center, Vector3(21, 32, 21), route_root)
	# The tree platform line curves around the branches while rising.
	for i in range(22):
		var fraction := float(i) / 21.0
		var radius := lerpf(11.9, 2.5, fraction)
		var angle := float(i) * .32
		var pos := Vector3(sin(angle) * radius, 23.7 + .79 * i, -63 + cos(angle) * radius)
		var color := [red, gold, green, Color("#db862f")][i % 4] as Color
		_ornament(pos, color, i)
	var final: Vector3 = route.back() + Vector3(-.5, .65, -2.7)
	_platform(final, Vector3(4.5, .5, 4), gold, true)
	_make_star(final + Vector3(0, 3, -1.65))
	for child in route_root.get_children().slice(first_tree_visual):
		if child is GeometryInstance3D:
			tree_visuals.append(child)
		for visual in child.find_children("*", "GeometryInstance3D", true, false):
			tree_visuals.append(visual)
	for visual in tree_visuals:
		visual.transparency = 1.0


func _gift(pos: Vector3, size: Vector3, color: Color) -> void:
	_platform(pos, size, color, true)
	var center := pos - Vector3(0, size.y * .5, 0)
	_box(center + Vector3(0, .012, 0), Vector3(size.x + .03, size.y + .025, .32), _material(gold), route_root)
	_box(center + Vector3(0, .015, 0), Vector3(.32, size.y + .03, size.z + .03), _material(gold), route_root)


func _ornament(pos: Vector3, color: Color, index: int) -> void:
	_platform(pos, Vector3(3.3, .35, 3.3), color, false)
	var ball := SphereMesh.new()
	ball.radius = 1.65
	ball.height = 3.3
	ball.radial_segments = 24
	ball.rings = 12
	var ornament := _mesh(ball, pos - Vector3(0, 1.65, 0), _material(color, .28, .4 if index % 4 != 3 else 0.0), route_root)
	ornament.scale.y = .79
	_box(pos - Vector3(0, .13, 0), Vector3(3.3, .16, 3.3), _material(color, .65), route_root)


func _make_star(at: Vector3) -> void:
	var polygon := CSGPolygon3D.new()
	var points := PackedVector2Array()
	for i in range(10):
		var theta := PI * .5 + TAU * float(i) / 10.0
		var radius := 3.8 if i % 2 == 0 else 1.8
		points.append(Vector2(cos(theta), sin(theta)) * radius)
	polygon.polygon = points
	polygon.depth = .45
	polygon.material = _material(red, .35, .15, Color("#981b30"))
	polygon.position = at
	route_root.add_child(polygon)
	_box(at - Vector3(0, 1.45, -.34), Vector3(1.4, 2.4, .18), _material(Color("#ffd9a1"), .4, 0, Color("#b44b33")), route_root)
	var lamp := OmniLight3D.new()
	lamp.position = at + Vector3(0, 0, 2)
	lamp.light_color = Color("#ff304a")
	lamp.light_energy = 2.5
	lamp.omni_range = 10
	route_root.add_child(lamp)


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


func _physics_process(delta: float) -> void:
	if room_entered or recovering:
		return
	var pos: Vector3 = player.global_position
	var target_coldness := smoothstep(24.0, 49.0, -pos.z)
	coldness = move_toward(coldness, target_coldness, delta * .34)
	_update_atmosphere()
	var reveal := smoothstep(34.0, 45.0, -pos.z)
	for visual in tree_visuals:
		visual.transparency = 1.0 - reveal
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
					player.show_temp_hint("Холодец пружинит!", 1.5)
				break
	if highest_landing == route.size() - 1 and pos.distance_to(route.back()) < 2.6:
		_enter_room.call_deferred()


func _update_atmosphere() -> void:
	environment.fog_density = lerpf(.012, .038, coldness)
	environment.fog_light_color = Color("#c8dce2").lerp(Color("#758c9b"), coldness)
	environment.ambient_light_color = Color("#d8e6e5").lerp(Color("#8fa6c0"), coldness)
	sky_material.sky_top_color = Color("#85b9d1").lerp(Color("#3d5267"), coldness)
	sky_material.sky_horizon_color = Color("#d9dce4").lerp(Color("#91a7b3"), coldness)
	sun.light_color = Color("#fff0cf").lerp(Color("#a8c6e7"), coldness)
	sun.light_energy = lerpf(1.15, .55, coldness)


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


