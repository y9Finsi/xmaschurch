extends SceneTree

## Генератор 3D-предметов у алтаря (реальные меши вместо CSG-заглушек):
## колокольчик на стойке, подсвечник со свечой, табурет, стакан с водой.
## Запуск: godot --headless --path . --script res://tools/build_altar_props.gd
## Результат: res://scenes/props/altar/{bell,candlestick,stool,water_glass}.tscn

const OUT_DIR := "res://scenes/props/altar/"
const WOOD := "res://assets/materials/wood_furniture.tres"


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)
	_build_bell()
	_build_candlestick()
	_build_stool()
	_build_water_glass()
	quit()


# ---------------------------------------------------------------- колокольчик

func _build_bell() -> void:
	var root := StaticBody3D.new()
	root.name = "Bell"
	root.set_script(load("res://scenes/props/altar/altar_bell.gd"))
	root.collision_layer = 2
	root.collision_mask = 0

	var col := CollisionShape3D.new()
	col.name = "Col"
	col.position = Vector3(0.05, 0.4, 0)
	var box := BoxShape3D.new()
	box.size = Vector3(0.32, 0.8, 0.24)
	col.shape = box
	root.add_child(col)

	var wood: Material = load(WOOD)
	var brass := _mat(Color(0.78, 0.62, 0.28), 0.85, 0.3, Color(0, 0, 0), 0.0, true)
	var dark := _mat(Color(0.22, 0.19, 0.15), 0.6, 0.5, Color(0, 0, 0), 0.0, true)

	# Стойка: точеный столбик с основанием и навершием.
	var stand_profile := [
		Vector2(0.0, 0.75), Vector2(0.022, 0.735), Vector2(0.03, 0.7), Vector2(0.018, 0.66),
		Vector2(0.018, 0.4), Vector2(0.03, 0.35), Vector2(0.02, 0.31), Vector2(0.022, 0.1),
		Vector2(0.04, 0.055), Vector2(0.075, 0.03), Vector2(0.098, 0.025), Vector2(0.098, 0.0),
		Vector2(0.0, 0.0),
	]
	var stand := _mi("Stand", _lathe(stand_profile, 14, wood))
	root.add_child(stand)

	# Перекладина, на которой висит колокольчик.
	var arm_mesh := CylinderMesh.new()
	arm_mesh.top_radius = 0.014
	arm_mesh.bottom_radius = 0.014
	arm_mesh.height = 0.27
	arm_mesh.radial_segments = 8
	arm_mesh.rings = 1
	arm_mesh.material = wood
	var arm := _mi("Arm", arm_mesh, Vector3(0.11, 0.7, 0), Vector3(0, 0, PI * 0.5))
	root.add_child(arm)

	# Качающаяся часть: крючок, колокол, язычок. Точка подвеса — в начале координат Mesh.
	var pivot := Node3D.new()
	pivot.name = "Mesh"
	pivot.position = Vector3(0.235, 0.7, 0)
	root.add_child(pivot)

	var hook_mesh := TorusMesh.new()
	hook_mesh.inner_radius = 0.008
	hook_mesh.outer_radius = 0.018
	hook_mesh.rings = 8
	hook_mesh.ring_segments = 6
	hook_mesh.material = brass
	pivot.add_child(_mi("Hook", hook_mesh, Vector3(0, -0.012, 0), Vector3(PI * 0.5, 0, 0)))

	var bell_profile := [
		Vector2(0.0, 0.0), Vector2(0.01, -0.002), Vector2(0.018, -0.012), Vector2(0.024, -0.035),
		Vector2(0.032, -0.075), Vector2(0.042, -0.115), Vector2(0.056, -0.148), Vector2(0.072, -0.166),
		Vector2(0.076, -0.172),
		Vector2(0.068, -0.17), Vector2(0.052, -0.148), Vector2(0.038, -0.112), Vector2(0.028, -0.072),
		Vector2(0.02, -0.032), Vector2(0.014, -0.012), Vector2(0.0, -0.008),
	]
	var bell := _mi("Bell", _lathe(bell_profile, 14, brass), Vector3(0, -0.03, 0))
	pivot.add_child(bell)

	var rod_mesh := CylinderMesh.new()
	rod_mesh.top_radius = 0.003
	rod_mesh.bottom_radius = 0.003
	rod_mesh.height = 0.06
	rod_mesh.radial_segments = 6
	rod_mesh.material = dark
	pivot.add_child(_mi("ClapperRod", rod_mesh, Vector3(0, -0.125, 0)))

	var clapper_mesh := SphereMesh.new()
	clapper_mesh.radius = 0.013
	clapper_mesh.height = 0.026
	clapper_mesh.radial_segments = 8
	clapper_mesh.rings = 4
	clapper_mesh.material = dark
	pivot.add_child(_mi("Clapper", clapper_mesh, Vector3(0, -0.155, 0)))

	_save(root, OUT_DIR + "bell.tscn")


# ---------------------------------------------------------------- подсвечник

func _build_candlestick() -> void:
	var root := StaticBody3D.new()
	root.name = "Candlestick"
	root.set_script(load("res://scenes/props/altar/altar_candle.gd"))
	root.collision_layer = 2
	root.collision_mask = 0
	root.set("queue_path", NodePath("../.."))
	root.set("flame_path", NodePath("Flame"))
	root.set("light_path", NodePath("Light"))

	var col := CollisionShape3D.new()
	col.name = "Col"
	col.position = Vector3(0, 0.26, 0)
	var box := BoxShape3D.new()
	box.size = Vector3(0.18, 0.52, 0.18)
	col.shape = box
	root.add_child(col)

	var metal := _mat(Color(0.5, 0.4, 0.22), 0.75, 0.42, Color(0, 0, 0), 0.0, true)
	var wax := _mat(Color(0.92, 0.88, 0.78), 0.0, 0.65, Color(0, 0, 0), 0.0, true)
	var wick_mat := _mat(Color(0.08, 0.07, 0.06), 0.0, 0.9)
	var flame_mat := _mat(Color(1, 0.74, 0.32), 0.0, 0.4, Color(1, 0.62, 0.22), 2.4, true)

	# Подсвечник: блюдце, розетка, ножка, основание.
	var stand_profile := [
		Vector2(0.0, 0.285), Vector2(0.03, 0.283), Vector2(0.032, 0.27), Vector2(0.065, 0.265),
		Vector2(0.068, 0.255), Vector2(0.05, 0.248), Vector2(0.03, 0.24), Vector2(0.016, 0.225),
		Vector2(0.014, 0.2), Vector2(0.024, 0.185), Vector2(0.024, 0.17), Vector2(0.013, 0.155),
		Vector2(0.012, 0.07), Vector2(0.03, 0.05), Vector2(0.062, 0.035), Vector2(0.07, 0.02),
		Vector2(0.072, 0.0), Vector2(0.0, 0.0),
	]
	root.add_child(_mi("Stand", _lathe(stand_profile, 12, metal)))

	# Свеча с оплывшим верхом.
	var candle_profile := [
		Vector2(0.0, 0.462), Vector2(0.008, 0.46), Vector2(0.018, 0.456), Vector2(0.023, 0.447),
		Vector2(0.024, 0.43), Vector2(0.024, 0.285), Vector2(0.0, 0.285),
	]
	root.add_child(_mi("Candle", _lathe(candle_profile, 12, wax)))

	var wick_mesh := CylinderMesh.new()
	wick_mesh.top_radius = 0.0018
	wick_mesh.bottom_radius = 0.0022
	wick_mesh.height = 0.02
	wick_mesh.radial_segments = 5
	wick_mesh.material = wick_mat
	root.add_child(_mi("Wick", wick_mesh, Vector3(0, 0.468, 0)))

	# Пламя (скрыто, пока свеча не зажжена).
	var flame_profile := [
		Vector2(0.0, 0.062), Vector2(0.008, 0.048), Vector2(0.014, 0.03), Vector2(0.015, 0.016),
		Vector2(0.011, 0.006), Vector2(0.0, 0.0),
	]
	var flame := _mi("Flame", _lathe(flame_profile, 8, flame_mat), Vector3(0, 0.476, 0))
	flame.visible = false
	root.add_child(flame)

	var light := OmniLight3D.new()
	light.name = "Light"
	light.position = Vector3(0, 0.54, 0)
	light.light_color = Color(1, 0.66, 0.34)
	light.light_energy = 0.45
	light.omni_range = 2.6
	light.visible = false
	root.add_child(light)

	_save(root, OUT_DIR + "candlestick.tscn")


# ---------------------------------------------------------------- табурет

func _build_stool() -> void:
	var root := StaticBody3D.new()
	root.name = "Stool"
	root.set_script(load("res://scenes/props/altar/altar_stool.gd"))
	root.collision_layer = 2
	root.collision_mask = 0

	var col := CollisionShape3D.new()
	col.name = "Col"
	col.position = Vector3(0, 0.23, 0)
	var box := BoxShape3D.new()
	box.size = Vector3(0.44, 0.46, 0.44)
	col.shape = box
	root.add_child(col)

	var wood: Material = load(WOOD)
	var wood_dark := _mat(Color(0.36, 0.24, 0.15), 0.0, 0.85)

	var seat_mesh := BoxMesh.new()
	seat_mesh.size = Vector3(0.44, 0.05, 0.44)
	seat_mesh.material = wood
	root.add_child(_mi("Seat", seat_mesh, Vector3(0, 0.435, 0)))

	var leg_mesh := CylinderMesh.new()
	leg_mesh.top_radius = 0.02
	leg_mesh.bottom_radius = 0.026
	leg_mesh.height = 0.41
	leg_mesh.radial_segments = 8
	leg_mesh.rings = 1
	leg_mesh.material = wood_dark
	var corners := [Vector2(-0.17, -0.17), Vector2(0.17, -0.17), Vector2(-0.17, 0.17), Vector2(0.17, 0.17)]
	for i in range(corners.size()):
		root.add_child(_mi("Leg%d" % (i + 1), leg_mesh, Vector3(corners[i].x, 0.205, corners[i].y)))

	var rail_x := CylinderMesh.new()
	rail_x.top_radius = 0.011
	rail_x.bottom_radius = 0.011
	rail_x.height = 0.34
	rail_x.radial_segments = 6
	rail_x.material = wood_dark
	root.add_child(_mi("RailX1", rail_x, Vector3(0, 0.14, -0.17), Vector3(0, 0, PI * 0.5)))
	root.add_child(_mi("RailX2", rail_x, Vector3(0, 0.14, 0.17), Vector3(0, 0, PI * 0.5)))
	root.add_child(_mi("RailZ1", rail_x, Vector3(-0.17, 0.14, 0), Vector3(PI * 0.5, 0, 0)))
	root.add_child(_mi("RailZ2", rail_x, Vector3(0.17, 0.14, 0), Vector3(PI * 0.5, 0, 0)))

	_save(root, OUT_DIR + "stool.tscn")


# ---------------------------------------------------------------- стакан с водой

func _build_water_glass() -> void:
	var root := RigidBody3D.new()
	root.name = "WaterGlass"
	root.set_script(load("res://scenes/interactions/pickup_item.gd"))
	root.mass = 0.4
	root.freeze = true
	root.set("item_id", "water")
	root.set("prompt_text", "Взять стакан")

	var col := CollisionShape3D.new()
	col.name = "Col"
	var shape := CylinderShape3D.new()
	shape.height = 0.13
	shape.radius = 0.046
	col.shape = shape
	root.add_child(col)

	var glass_mat := _mat(Color(0.75, 0.86, 0.92, 0.42), 0.0, 0.06, Color(0, 0, 0), 0.0, true)
	glass_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass_mat.metallic_specular = 1.0
	var water_mat := _mat(Color(0.55, 0.75, 0.88, 0.6), 0.0, 0.08, Color(0, 0, 0), 0.0, true)
	water_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	# Стакан: внешняя стенка, дно, внутренняя стенка.
	var glass_profile := [
		Vector2(0.048, 0.065), Vector2(0.045, 0.02), Vector2(0.041, -0.05), Vector2(0.039, -0.065),
		Vector2(0.0, -0.065),
		Vector2(0.0, -0.057), Vector2(0.033, -0.057), Vector2(0.035, -0.04), Vector2(0.039, 0.02),
		Vector2(0.043, 0.065),
	]
	root.add_child(_mi("Glass", _lathe(glass_profile, 12, glass_mat)))

	var water_mesh := CylinderMesh.new()
	water_mesh.top_radius = 0.036
	water_mesh.bottom_radius = 0.033
	water_mesh.height = 0.055
	water_mesh.radial_segments = 12
	water_mesh.rings = 1
	water_mesh.material = water_mat
	root.add_child(_mi("Water", water_mesh, Vector3(0, -0.028, 0)))

	_save(root, OUT_DIR + "water_glass.tscn")


# ---------------------------------------------------------------- утилиты

func _save(root: Node, path: String) -> void:
	_own(root, root)
	var ps := PackedScene.new()
	var err := ps.pack(root)
	if err != OK:
		push_error("pack failed %s: %d" % [path, err])
		root.free()
		return
	err = ResourceSaver.save(ps, path)
	if err != OK:
		push_error("save failed %s: %d" % [path, err])
	print("saved ", path)
	root.free()


func _own(node: Node, owner_node: Node) -> void:
	for c in node.get_children():
		c.owner = owner_node
		_own(c, owner_node)


func _mi(node_name: String, mesh: Mesh, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = mesh
	mi.position = pos
	mi.rotation = rot
	return mi


func _mat(color: Color, metallic: float = 0.0, roughness: float = 0.7, emission: Color = Color(0, 0, 0, 0), emission_energy: float = 0.0, cull_disabled: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metallic
	m.roughness = roughness
	if emission_energy > 0.0:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = emission_energy
	if cull_disabled:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## Тело вращения по профилю [(радиус, y), ...]. Профиль обходится от верхней
## точки к нижней (и обратно по внутренней стороне) — нормали считаются из касательной.
func _lathe(profile: Array, segments: int = 12, material: Material = null) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = profile.size()
	var normals: Array[Vector2] = []
	for i in range(n):
		var prev: Vector2 = profile[max(i - 1, 0)]
		var next: Vector2 = profile[min(i + 1, n - 1)]
		var dr: float = next.x - prev.x
		var dy: float = next.y - prev.y
		var nr: float = -dy
		var ny: float = dr
		var l: float = sqrt(nr * nr + ny * ny)
		if l > 0.00001:
			nr /= l
			ny /= l
		else:
			nr = 1.0
			ny = 0.0
		normals.append(Vector2(nr, ny))
	for i in range(n - 1):
		var r0: float = maxf(profile[i].x, 0.0)
		var y0: float = profile[i].y
		var r1: float = maxf(profile[i + 1].x, 0.0)
		var y1: float = profile[i + 1].y
		var n0: Vector2 = normals[i]
		var n1: Vector2 = normals[i + 1]
		var v0: float = float(i) / float(maxi(n - 1, 1))
		var v1: float = float(i + 1) / float(maxi(n - 1, 1))
		for s in range(segments):
			var a0: float = TAU * float(s) / float(segments)
			var a1: float = TAU * float(s + 1) / float(segments)
			var u0: float = float(s) / float(segments)
			var u1: float = float(s + 1) / float(segments)
			var p00 := Vector3(cos(a0) * r0, y0, sin(a0) * r0)
			var p01 := Vector3(cos(a1) * r0, y0, sin(a1) * r0)
			var p10 := Vector3(cos(a0) * r1, y1, sin(a0) * r1)
			var p11 := Vector3(cos(a1) * r1, y1, sin(a1) * r1)
			var n00 := Vector3(n0.x * cos(a0), n0.y, n0.x * sin(a0))
			var n01 := Vector3(n0.x * cos(a1), n0.y, n0.x * sin(a1))
			var n10 := Vector3(n1.x * cos(a0), n1.y, n1.x * sin(a0))
			var n11 := Vector3(n1.x * cos(a1), n1.y, n1.x * sin(a1))
			_vert(st, p00, n00, Vector2(u0, v0))
			_vert(st, p10, n10, Vector2(u0, v1))
			_vert(st, p01, n01, Vector2(u1, v0))
			_vert(st, p01, n01, Vector2(u1, v0))
			_vert(st, p10, n10, Vector2(u0, v1))
			_vert(st, p11, n11, Vector2(u1, v1))
	var mesh: ArrayMesh = st.commit()
	if material != null and mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, material)
	return mesh


func _vert(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2) -> void:
	st.set_normal(n)
	st.set_uv(uv)
	st.add_vertex(p)
