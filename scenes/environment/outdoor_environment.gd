@tool
extends Node3D
## Render-only terrain outside the fenced apron, plus restrained winter yard dressing.
## The authored yard floor, ironwork, bath and finale still own their gameplay.

const BAKED := preload("res://assets/models/mountain_terrain_runtime.res")
const SNOW := preload("res://assets/materials/grounds/snow.tres")
const GARDEN_WOOD := preload("res://assets/materials/grounds/yard_wood.tres")
const MINERAL := preload("res://assets/materials/grounds/yard_stone_grain.tres")
const SOIL := preload("res://assets/materials/grounds/yard_soil.tres")
const CANOPY := preload("res://scenes/environment/winter_canopy.gd")
# Exact author-built F/E LOD2 meshes, saved with their original material
# resources and LODs. Keep the existing per-ridge batches and avoid loading
# and instantiating the two full source GLTF scenes at every world entry.
const FAR_CROWNS: Array[Mesh] = [
	preload("res://assets/models/xmas_far_spruce_0.res"),
	preload("res://assets/models/xmas_far_spruce_1.res"),
]
const GROUND := -0.2
const CENTER := Vector2(2, 2)
const HALF := Vector2(26, 36)
# Render-only terrain shell. Overlap the old collision slab, then round and dip
# into a series of asymmetric gullies. The exact preexisting bake stays intact.
const SHELL := [-1.6, -0.45, 0.65, 2.7, 5.9, 9.4, 14.7, 21.9, 31.0, 44.0, 58.0]
const GRID := 52
const STEP := 116.0 / GRID
const BASE_ORIGIN := Vector2(-56, -48)
## Only the offline bake reads transform metadata (the Dummy renderer has no buffer).
var capture_bake_transforms := false
var _base: PackedFloat32Array
var _verts: PackedVector3Array
var _colors: PackedColorArray
var _turns: PackedFloat32Array
var _earth: ShaderMaterial
var _snow_vertex: ShaderMaterial
var _timber: MeshInstance3D
var _path_mat: ShaderMaterial
var _rock_mat: ShaderMaterial
var _brush_mat: ShaderMaterial


func _ready() -> void:
	_earth = SOIL
	_rock_mat = MINERAL
	_brush_mat = GARDEN_WOOD.duplicate() as ShaderMaterial
	_brush_mat.set_shader_parameter("inherit_vertex_color",true)
	_brush_mat.set_shader_parameter("relief_strength",.14)
	_snow_vertex = SNOW.duplicate() as ShaderMaterial
	_snow_vertex.set_shader_parameter("inherit_vertex_color", true)
	_close_tree_lighting()
	_index_bake()
	_perimeter()
	_windbreaks()
	_north_court_silhouettes()
	_cemetery_edge()
	_kitchen_garden()
	_porch_verge()
	if not Engine.is_editor_hint():
		GameState.state_changed.connect(_sync)
	_sync()


func _close_tree_lighting() -> void:
	# Existing standalone yard trees in the playable compound; no lookups or
	# changes to the ridge/woodline MultiMeshes, shapes, transforms or shadows.
	var dressing: Node = get_parent()
	var world: Node = dressing.get_parent() if dressing else null
	if not world:
		return
	var grove := world.get_node_or_null("Окружение/Лес и камни")
	if not grove:
		return
	for tree_name: String in ["SpruceA1", "SpruceA2", "SpruceA3", "SpruceA4", "SpruceB1", "SpruceB2", "SpruceB3", "PineA1", "PineA2"]:
		var tree := grove.get_node_or_null(NodePath(tree_name)) as MeshInstance3D
		if tree:
			tree.set_instance_shader_parameter(&"near_light_response", .84)


func _sync() -> void:
	if Engine.is_editor_hint():
		return
	# Keep the view from the workshop consistent with the repaired-looking section.
	_timber.visible = not GameState.yard_fence_is_intact()
	var cleaned: bool = GameState.current_tasks.get("clean_yard", false)
	_path_mat.set_shader_parameter("finish_roughness", .82 if cleaned and GameState.phase != GameState.Phase.NIGHT else .96)


func _index_bake() -> void:
	_base.resize((GRID + 1) * (GRID + 1))
	for p: Vector3 in BAKED.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var cell := ((Vector2(p.x, p.z) - BASE_ORIGIN) / STEP).round()
		_base[int(cell.y) * (GRID + 1) + int(cell.x)] = p.y


func _baked_at(p: Vector2) -> float:
	var q := (p - BASE_ORIGIN) / STEP
	if minf(q.x, q.y) < 0.0 or maxf(q.x, q.y) > GRID:
		return -30.0
	var i := Vector2i(q.floor()).clamp(Vector2i.ZERO, Vector2i(GRID - 1, GRID - 1))
	var f := q - Vector2(i)
	var j := i.y * (GRID + 1) + i.x
	var a := _base[j]
	var b := _base[j + 1]
	var c := _base[j + GRID + 1]
	var d := _base[j + GRID + 2]
	return a + (b - a) * f.x + (d - b) * f.y if f.x >= f.y else a + (c - a) * f.y + (d - c) * f.x


func _apron(theta: float) -> Vector2:
	var v := Vector2.from_angle(theta)
	return v / maxf(absf(v.x) / HALF.x, absf(v.y) / HALF.y)


func _perimeter() -> void:
	# Insert the exact corners into the angular samples so an apron edge never
	# peeks out at the join. The rectangular samples unwind into a rounded rim.
	for i in 104:
		_turns.append(TAU * i / 104.0)
	for corner: Vector2 in [HALF, -HALF, HALF * Vector2(-1, 1), HALF * Vector2(1, -1)]:
		_turns.append(fposmod(corner.angle(), TAU))
	_turns.sort()
	var n := _turns.size()
	_verts.resize(n * SHELL.size())
	_colors.resize(_verts.size())
	for r in SHELL.size():
		for i in n:
			var t := _turns[i]
			var d: float = SHELL[r]
			if r > 2:
				d += sin(t * 7.0 + r * 1.23) * .8 + sin(t * 17.0 - r) * .53
			var rect := _apron(t)
			var radial := Vector2.from_angle(t)
			var oval := radial / (radial / HALF).length()
			var p := CENTER + rect.lerp(oval, smoothstep(9, 36, d) * .76) + radial * d
			var v := _snow_height(p, d, t)
			# Leave room for the walkable northern valley.
			var mouth := smoothstep(5., 9., absf(p.x+14.))
			var valley := smoothstep(33.,47.,-p.y) * (1. - smoothstep(13.,26.,absf(p.x+11.)))
			v -= 11. * valley * lerpf(1.,smoothstep(36.,43.,-p.y),mouth)
			_verts[r * n + i] = Vector3(p.x, v, p.y)
			_colors[r * n + i] = _snow_color(p, d, t)
	var st := _surface()
	for r in SHELL.size() - 1:
		for i in n:
			var j := r * n + i
			var k := r * n + (i + 1) % n
			for v: int in [j, k + n, k, j, j + n, k + n]:
				st.set_color(_colors[v])
				st.add_vertex(_verts[v])
	_finish(st, "Rounded snow gullies and approach", _snow_vertex)
	_road_cut()

func _road_cut() -> void:
	# The glassy center is broken by two soft ruts along the first audible
	# stretch of road only. Keep the church's approach/prompt and snowdrift.
	var st := _surface()
	for i in 19:
		for lane in 4:
			var z := 28.8 + i * .48
			var l := -.99 + lane * .50
			for offset: Vector2 in [Vector2(0, 0), Vector2(.50, .48), Vector2(0, .48), Vector2(0, 0), Vector2(.50, 0), Vector2(.50, .48)]:
				var k := z + offset.y
				var x := l + offset.x
				var base := -.33 - .101 * pow(maxf(0.0, k - 29.0), 1.70)
				var tint := (1.0 - smoothstep(.18, .98, absf(x))) * smoothstep(28.8, 31.8, k) * (1.0 - smoothstep(35.7, 38, k))
				var wear := tint * (.24 + .08 * sin(k * 2.0 + x * 3.4))
				st.set_color(Color.WHITE.lerp(Color(.47, .52, .59), wear))
				st.add_vertex(Vector3(x + base, _seat(Vector2(x + base, k)) + .013, k))
	_finish(st, "Ploughed road before the bend", _snow_vertex)



func _snow_height(p: Vector2, d: float, t: float) -> float:
	if d <= .7:
		return GROUND + .008
	var bend := smoothstep(.9, 6.4, d)
	var wind := sin(t * 7.0 + .3) * 1.22 + sin(t * 3.0 - .6) * .69
	var rolls := cos(p.x * .29 + p.y * .24) * .41 + sin(p.x * .12 - p.y * .17) * .30
	var fall := .062 * pow(maxf(0.0, d - 1.8), 1.62)
	# Preserve the first switchback's road cut on the south shoulder; no
	# accessible continuation is created beyond RoadSouth's collision.
	var road_center := -.33 - .101 * pow(maxf(0.0, p.y - 29.0), 1.70)
	var road_strength := smoothstep(37.5, 39.0, p.y) * (1.0 - smoothstep(.8, 4.3, absf(p.x - road_center)))
	var relief := (wind + rolls) * bend * (1.0 - road_strength * .72)
	var safety := .10 + bend * .39
	return maxf(GROUND + .009 + relief - fall, _baked_at(p) + safety)


func _snow_color(p: Vector2, d: float, t: float) -> Color:
	var lobe := sin(t * 13.0 + d * .37) * .46 + cos(t * 8.0 - d * .61) * .38
	var dirt := smoothstep(2.7, 11, d) * smoothstep(-.29, .81, lobe) * .31
	var col := Color.WHITE.lerp(Color(.56, .63, .72), dirt + smoothstep(6, 36, d) * .27)
	if p.y > 36.5:
		var road_center := -.33 - .101 * pow(p.y - 29.0, 1.70)
		var road := (1.0 - smoothstep(.36, 2.32, absf(p.x - road_center))) * smoothstep(36.5, 40, p.y)
		col = col.lerp(Color(.56, .60, .65), road * .62)
	return col


func _seat(p: Vector2) -> float:
	# Feet use the same triangles actually drawn, not an uncoupled approximation.
	if absf(p.x - CENTER.x) < HALF.x - 1.55 and absf(p.y - CENTER.y) < HALF.y - 1.55:
		return GROUND
	var i := 0
	var angle := fposmod((p - CENTER).angle(), TAU)
	while i < _turns.size() - 1 and _turns[i + 1] < angle:
		i += 1
	var n := _turns.size()
	var up := Vector3(p.x, 20, p.y)
	var down := Vector3(p.x, -60, p.y)
	for r in SHELL.size() - 1:
		var j := r * n + i
		var k := r * n + (i + 1) % n
		for tri: Array in [[j, k, k + n], [j, k + n, j + n]]:
			var hit: Variant = Geometry3D.segment_intersects_triangle(up, down, _verts[tri[0]], _verts[tri[1]], _verts[tri[2]])
			if hit != null:
				return (hit as Vector3).y
	return maxf(GROUND, _baked_at(p))


func _windbreaks() -> void:
	# Long uneven stands follow the ridges rather than running parallel to the
	# fence. Rows specify trees per depth band and min/max crown height.
	# Keep the south road's bend and the view down to the bath as open snow.
	var stands := [
		[Vector2(-23, -36), Vector2(-9, -39), 6, 5.9, 8.8],
		[Vector2(-5, -43), Vector2(9, -39), 5, 5.5, 8.6],
		[Vector2(23, -37), Vector2(32, -32), 5, 5.5, 8.0],
		[Vector2(-28, -23), Vector2(-31, -5), 6, 5.1, 8.6],
		[Vector2(-29, 8), Vector2(-30, 28), 7, 5.8, 8.8],
		[Vector2(32, -30), Vector2(32, -13), 6, 5.3, 8.2],
		[Vector2(34, -4), Vector2(29, 14), 6, 6.4, 8.6],
		[Vector2(31, 23), Vector2(32, 38), 6, 5.8, 8.2],
		[Vector2(-5, 44), Vector2(9, 43), 7, 5.8, 9.1],
		[Vector2(-28, 43), Vector2(-19, 48), 6, 5.4, 8.1],
		[Vector2(-49, -35), Vector2(-15, -46), 7, 6.7, 10.2],
		[Vector2(-16, -48), Vector2(3, -53), 5, 6.5, 9.7],
		[Vector2(8, -49), Vector2(43, -44), 7, 6.3, 9.3],
		[Vector2(-41, -30), Vector2(-44, -1), 7, 6.2, 10.6],
		[Vector2(-44, 2), Vector2(-43, 32), 7, 7.2, 11.3],
		[Vector2(46, -39), Vector2(43, -5), 7, 6.8, 10.8],
		[Vector2(44, 0), Vector2(43, 39), 8, 6.9, 11.5],
		[Vector2(-47, 42), Vector2(-16, 51), 7, 6.3, 10.1],
		[Vector2(6, 51), Vector2(37, 47), 7, 6.8, 10.5],
	]
	var rng := RandomNumberGenerator.new()
	rng.seed = 871204
	var meshes: Array[Mesh] = []
	for path: String in ["res://scenes/props/spruce_a.tscn", "res://scenes/props/spruce_b.tscn"]:
		var sample := (load(path) as PackedScene).instantiate() as MeshInstance3D
		meshes.append(sample.mesh)
		sample.free()
	for ix in stands.size():
		var stand: Array = stands[ix]
		var a: Vector2 = stand[0]
		var b: Vector2 = stand[1]
		var count: int = stand[2]
		var along := a.direction_to(b)
		var back := along.orthogonal()
		if back.dot(a.lerp(b, .5) - CENTER) < 0.0:
			back = -back
		var bank := Node3D.new()
		bank.name = "Distant spruce stand %02d" % (ix + 1)
		add_child(bank)
		var copies := [[], [], [], []]
		for row in 2:
			for i in count + row:
				var t := (i + rng.randf_range(.12, .88)) / float(count + row)
				var p := a.lerp(b, t) + back * (row * 5.0 + sin(t * TAU * 1.12 + ix) * 2.8 + rng.randf_range(-2.0, 2.0))
				if p.y < -32 and absf(p.x+11) < 14:
					continue
				# Protect the road as it fades around the southwest bend.
				if p.y > 38.0 and absf(p.x + .33 + .101 * pow(p.y - 29.0, 1.7)) < 4.2:
					continue
				# Smaller saplings and stretches of negative space in the near
				# band break up the equal-height row behind the fence. The far
				# band remains a separate silhouette against the sky.
				var thin := .65 + .35*pow(absf(sin(t*3.8+ix*1.79)),.7)
				var ramp := (.77 + .23 * sin(t * PI)) * lerpf(thin,1.0,float(row)*.53)
				var height := rng.randf_range(stand[3], stand[4]) * ramp + row * .53
				var variant := rng.randi_range(0, 1)
				# First line around the road bend keeps denser source meshes.
				# Behind it, author-built F/E LOD2 reads as a 3D winter canopy
				# from playable roof heights, without widening the silhouette.
				var near_detail := row == 0 and ((ix < 10 and i == count / 2) or (ix == 8 and i < 5) or (ix in [0,2,3,5] and i in [1, count - 2]))
				var width := rng.randf_range(.78, 1.17)
				var tilt := Basis.from_euler(Vector3(rng.randf_range(-.062, .062), rng.randf() * TAU, rng.randf_range(-.07, .07)))
				var ground := Vector3(p.x, _seat(p) - .22, p.y)
				var bounds := (meshes[variant] if near_detail else FAR_CROWNS[variant]).get_aabb()
				var h := height / bounds.size.y
				var w := width * (h if near_detail else .70*height/maxf(bounds.size.x,bounds.size.z)) * (.91 if row == 0 else 1.0)
				var basis := tilt.scaled_local(Vector3(w,h,w))
				if not near_detail:
					ground -= basis*Vector3(0,bounds.position.y,0)
				copies[variant + (2 if near_detail else 0)].append(Transform3D(basis,ground))
		for variant in 4:
			if copies[variant].is_empty():
				continue
			var batch := MultiMesh.new()
			batch.transform_format = MultiMesh.TRANSFORM_3D
			batch.mesh = meshes[variant - 2] if variant >= 2 else FAR_CROWNS[variant]
			batch.instance_count = copies[variant].size()
			for i in batch.instance_count:
				batch.set_instance_transform(i, copies[variant][i])
			if capture_bake_transforms:
				batch.set_meta(&"bake_transforms", copies[variant])
			var draw := MultiMeshInstance3D.new()
			draw.name = "Crown LOD %d" % variant
			draw.multimesh = batch
			draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			# Use the source's authored mesh LODs for distant stands and
			# allow frustum culling by loose ridge segment, not a whole ring.
			draw.lod_bias = .20
			bank.add_child(draw)


# Deliberate foreground masses (ref 5847), not a repeated hedge behind the
# northern fence. The gate and snow lane between the compound and forest
# remain open; the trunks live beyond the apron/fence where nobody walks.
# No evergreen trunks in the oblique church-windows view, x≈-8 to -2.
func _north_court_silhouettes() -> void:
	var rooted: Array = []
	for site: Array in [
		[-21.75, -32.28, 6.3, 1.1, .19, 3], [-25.35, -34.9, 11.6, .98, 1.41, 2],
		[-25.62, -30.15, 6.82, .92, 2.64, 1], [-22.25, -33.88, 3.45, 1.12, .28, 0],
		[-24.25, -35.67, 9.42, 1.02, 2.13, 0], [-22.65, -39.93, 10.4, .96, 1.45, 1],
		[-1.05, -33.8, 8.15, .92, .81, 3], [.95, -34.43, 8.7, 1.02, 1.61, 0],
		[-8.2, -36.5, 3.95, .86, 2.66, 1], [3.10, -38.2, 11.2, .92, .52, 2],
		[1.36, -39.27, 7.6, 1.05, 1.39, 1], [5.67, -34.8, 4.7, 1.11, 1.41, 0],
		[12.45, -37.17, 5.6, 1.13, -.93, 3], [13.71, -38.91, 9.8, 1.04, 1.13, 0],
		[-26.25, -16.83, 6.65, 1.18, 1.2, 3], [-26.05, -18.5, 11.7, 1.06, 1.49, 2],
		[-28.37, -15.75, 6.1, 1.02, .51, 0], [-26.64, -19.55, 3.15, .91, 1.67, 1],
	]:
		var at := Vector2(site[0],site[1])
		rooted.append([Vector3(at.x, _seat(at) - .17, at.y), site[2], site[3], site[4], site[5]])
	CANOPY.plant(self, "NorthernGroveBehindFence", rooted, false, capture_bake_transforms)


func _cemetery_edge() -> void:
	var st := _surface()
	var elder := _surface()
	# Broken groups against the old wall, not a second rail or a tidy pebble stripe.
	for p: Vector4 in [
		Vector4(-19.20,-13.6,.223,.88), Vector4(-19.02,-12.87,.126,1.37),
		Vector4(-19.19,-9.76,.149,2.32), Vector4(-19.11,-8.95,.190,3.01),
		Vector4(-19.02,-5.42,.148,.20),
	]:
		_chip(st,Vector3(p.x,GROUND-.015,p.y),Vector3(.25,p.z,.39),Color("747f88"),p.w)
	for p: Vector3 in [Vector3(-19.03,GROUND,-12.47), Vector3(-18.83,GROUND,-6.01)]:
		_scrub(elder,p,.37,Color("74655a"))
	_finish(st,"Limestone spill by cemetery",_rock_mat)
	_finish(elder,"Dormant elder",_brush_mat)


func _kitchen_garden() -> void:
	var bed := _surface()
	var edging := _surface()
	for k in 2:
		var center := Vector3(21.26 + k * .28, GROUND, -2.1 + k * 4.05)
		_sleeper(bed, center, Vector3(.66, .052, 1.34), Color("565c61"))
		for side: float in [-1.0, 1.0]:
			_sleeper(edging, center + Vector3(side * .70, 0, 0), Vector3(.076, .117 + .019 * side, 1.51), Color("5a5149"))
			_sleeper(edging, center + Vector3(0, 0, side * 1.42), Vector3(.62, .100 - .018 * side, .075), Color("645a4e"))
		for j in 3:
			_chip(bed, center + Vector3(.42 * sin(j * 1.3 + k), .052, .54 + .44 * cos(j * 3.4 + k)), Vector3(.27, .035, .42), Color("a2adb5"), j * 2.2)
		for i in 5:
			_scrub(bed, center + Vector3(.33 * sin(i * 2.3), .064, -1.05 + .52 * i), .24 + .09 * cos(i * 2.71 + k), Color("62594f"))
	# Discarded short member is tucked by the workshop's outside side panel.
	var offcut := _surface()
	_stick(offcut, Vector3(22.56, GROUND, 8.65), Vector3(22.37, .8, 8.19), .081, Color("71614c"), 1.0)
	_timber = _finish(offcut, "Offcut by repair bench", GARDEN_WOOD)
	_finish(bed, "Dormant kitchen garden")
	_finish(edging, "Garden timber edging", GARDEN_WOOD)



func _porch_verge() -> void:
	var st := _surface()
	# Pressed and stepped-on snow, continuous with the textured apron. The
	# perimeter is buried by millimetres instead of being a freestanding slab.
	var n:=12
	var center:=Vector2(17.38,-20.53)
	for z in n-1:
		for x in n-1:
			for ij:Vector2i in [Vector2i(x,z),Vector2i(x+1,z),Vector2i(x,z+1),Vector2i(x+1,z),Vector2i(x+1,z+1),Vector2i(x,z+1)]:
				var local:=Vector2(ij)/float(n-1)*2.-Vector2.ONE
				var dist:=length_squared_winter(local)
				var blend:=1.-smoothstep(.22,.93,dist)
				var ruffle:=.86+.14*sin(ij.x*2.1+ij.y*1.35)
				var p:=Vector2(local.x*1.35,local.y*1.27).rotated(.31)+center
				st.set_color(Color.WHITE.lerp(Color(.70,.75,.79),blend*ruffle))
				st.add_vertex(Vector3(p.x,GROUND-.008+.024*blend*ruffle,p.y))
	var mat := _snow_vertex.duplicate() as ShaderMaterial
	_path_mat = mat
	_finish(st, "Packed snow beside woodpile", mat)
	var natural := _surface()
	for i in 3:
		var p := Vector3(-2.52 + i * .63, 0, -32.56 + sin(i * 2.01) * .42)
		p.y = _seat(Vector2(p.x, p.z)) - .11
		_chip(natural, p, Vector3(.62, .44 - i * .09, .62), Color("788593"), i * 2.2)
	var origin := Vector3(-7.1, _seat(Vector2(-7.1, -32.3)) -.1, -32.3)
	_finish(natural, "North boulders", _rock_mat)
	var snag := _surface()
	_stick(snag, origin, origin + Vector3(-.48, 3.45, -.55), .137, Color("575450"), .28)
	_stick(snag, origin + Vector3(-.38, 2.46, -.46), origin + Vector3(-1.18, 3.11, -.15), .044, Color("61564b"), .31)
	_stick(snag, origin + Vector3(-.28, 2.02, -.31), origin + Vector3(.34, 2.67, -.71), .052, Color("61564b"), .27)
	_finish(snag, "Broken snag", _brush_mat)


func length_squared_winter(local: Vector2) -> float:
	return local.length_squared() + sin(local.x * 6.7 + local.y * 5.2) * .09


func _scrub(st: SurfaceTool, p: Vector3, h: float, c: Color) -> void:
	var salt := p.x * .893 + p.z * .317
	for i in 4:
		var angle := salt + 2.399 * i
		var lean := Vector3(cos(angle), 0, sin(angle)) * h * (.22 + .13 * i)
		var top := p + lean + Vector3.UP * h * (.90 + .1 * cos(i * 2.6))
		_stick(st, p, top, .013 + .006 * (i % 2), c.darkened(i * .10), .24)
		_stick(st, p.lerp(top, .47), p.lerp(top, .7) + Vector3(-lean.z, h * .11, lean.x) * .51, .009, c, .31)


func _stick(st: SurfaceTool, a: Vector3, b: Vector3, width: float, col: Color, taper: float) -> void:
	var d := a.direction_to(b)
	var frame := Basis.looking_at(d, Vector3.BACK if absf(d.y) > .98 else Vector3.UP)
	for i in 5:
		var t := TAU * float(i) / 5.0
		var u := t + TAU / 5.0
		var x := (frame.x * cos(t) + frame.y * sin(t)) * width
		var y := (frame.x * cos(u) + frame.y * sin(u)) * width
		_quad(st, a + x, a + y, b + y * taper, b + x * taper, col.darkened(.056 * (i % 4)))
		_tri(st, b, b + x * taper, b + y * taper, col.lightened(.11))

func _sleeper(st: SurfaceTool, center: Vector3, half: Vector3, color: Color) -> void:
	var corners: Array[Vector3] = [
		center + Vector3(half.x, -.027, -half.z),
		center + Vector3(half.x, -.027, half.z),
		center + Vector3(-half.x, -.027, half.z),
		center + Vector3(-half.x, -.027, -half.z),
	]
	var upper: Array[Vector3] = []
	var shoulder: Array[Vector3] = []
	for i in 4:
		var corner := corners[i]
		var rise := Vector3.UP * (half.y + .027 + .006 * sin(center.z * .73 + i * 2.84))
		shoulder.append(corner + rise - Vector3.UP * minf(.018, half.y*.26))
		upper.append((corner + rise).lerp(center + rise, .075))
	for i in 4:
		var j := (i+1)%4
		_quad(st, corners[i], corners[j], shoulder[j], shoulder[i], color.darkened(.12 + .07 * (i % 2)))
		_quad(st, shoulder[i], shoulder[j], upper[j], upper[i], color.lightened(.08))
	_quad(st, upper[0], upper[1], upper[2], upper[3], color.lightened(.092))



func _chip(st: SurfaceTool, p: Vector3, size: Vector3, col: Color, spin: float) -> void:
	# Flattened angular forms: broad edges only, no fine speckle in PSX output.
	var ring: Array[Vector3] = []
	for i in 7:
		var t := TAU * i / 7.0 + spin
		var f := .85 + .14 * cos(i * 2.69 + spin * 9.0)
		ring.append(Vector3(cos(t) * size.x * f, 0, sin(t) * size.z * f))
	for i in 7:
		var a := ring[i]
		var b := ring[(i + 1) % 7]
		var c := a * .75 + Vector3.UP * size.y
		var d := b * .75 + Vector3.UP * size.y
		_quad(st, p + a, p + b, p + d, p + c, col.darkened(i % 3 * .092))
		_tri(st, p + c, p + d, p + Vector3.UP * size.y * 1.05, col.lightened(.13 + i % 2 * .08))


func _surface() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


func _finish(st: SurfaceTool, label: String, material: Material = null) -> MeshInstance3D:
	var draw := MeshInstance3D.new()
	draw.name = label
	st.generate_normals()
	draw.mesh = st.commit()
	draw.material_override = material if material else _earth
	draw.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(draw, true)
	return draw


func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	_tri(st, a, b, c, color)
	_tri(st, a, c, d, color)


func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	st.set_color(color)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

