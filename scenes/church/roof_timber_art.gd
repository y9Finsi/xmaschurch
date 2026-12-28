@tool
extends Node3D
## Original roof silhouettes and authored wood finish. Routes, interaction volumes,
## work lights and moving beam node all belong to RoofRoute.
const WALL_A := [-12.0293, -12.0293, -12.07625, -12.14157, -12.1500]
const WALL_B := [-12.1285, -12.1285, -12.1285, -12.1285, -12.1500]
const ROOF_FEET := [
	Vector3(2.05, 15.95, -11.9), Vector3(2.05, 15.95, -8.8), Vector3(2.05, 15.95, -5.35),
	Vector3(1.663506, 16.336, -3.5), Vector3(.996748, 17.003, -.55), Vector3(.375193, 17.625, 2.2),
]
const SILL_STONE := preload("res://assets/materials/grounds/well_limestone.tres")
const METAL_FITTING := preload("res://assets/materials/finish_library/forged_iron.tres")
static var _grain: StandardMaterial3D
static var _ends: StandardMaterial3D
static var _iron: Material
static var _nail: Material
var _surfaces: Array[SurfaceTool]
var _used_surfaces: Array[bool] = [false, false, false, false]


func _ready() -> void:
	if not _grain:
		_grain = _wood_finish(false)
		_ends = _wood_finish(true)
		_iron = METAL_FITTING.duplicate()
		_iron.set_shader_parameter(&"tint", Color("#8d7a6f"))
		_iron.set_shader_parameter(&"repeats_per_metre", Vector2(6.2,6.2))
		_iron.set_shader_parameter(&"roughness_floor", .89)
		_iron.set_shader_parameter(&"relief_strength", .13)
		_nail = _iron.duplicate()
		_nail.set_shader_parameter(&"tint", Color("#625952"))
		_nail.set_shader_parameter(&"repeats_per_metre", Vector2(15.0,15.0))
	_draw_ladder()
	_draw_ladder_feet()
	_draw_roof()


func _wood_finish(end_cut: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var path := "res://assets/textures/refboard_rebuild/timber_%s_" % ("end" if end_cut else "face")
	m.albedo_texture = load(path + "color.png")
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.roughness = 1.0
	m.roughness_texture = load(path + "roughness.png")
	m.normal_enabled = true
	m.normal_scale = 0.43 if end_cut else 0.51
	m.normal_texture = load(path + "normal_gl.png")
	m.metallic_specular = 0.31
	m.texture_repeat = not end_cut
	if not end_cut:
		m.resource_name = "Parish roof timber / oak longitudinal"
		m.albedo_texture = preload("res://assets/textures/parish_detail_2026/parish_oak_color_rough.png")
		m.albedo_color = Color("#d2c3b4")
		m.roughness_texture = m.albedo_texture
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
		m.normal_texture = preload("res://assets/textures/parish_detail_2026/parish_oak_normal.png")
		m.normal_scale = .36
	return m


func _begin() -> void:
	_surfaces.clear()
	_used_surfaces.fill(false)
	for mat: Material in [_grain, _ends, _iron, _nail]:
		var s := SurfaceTool.new()
		s.begin(Mesh.PRIMITIVE_TRIANGLES)
		s.set_material(mat)
		_surfaces.append(s)


func _commit(target: MeshInstance3D) -> void:
	var mesh := ArrayMesh.new()
	for i in _surfaces.size():
		if not _used_surfaces[i]:
			continue
		var surface := _surfaces[i]
		if i < 2:
			surface.generate_tangents()
		surface.index()
		surface.commit(mesh)
	target.mesh = mesh


func _quad(slot: int, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	_used_surfaces[slot] = true
	var surface := _surfaces[slot]
	# Godot's visible face is clockwise.
	var normal := (c - a).cross(b - a).normalized()
	for v: Array in [[a, ua], [b, ub], [c, uc], [a, ua], [c, uc], [d, ud]]:
		surface.set_normal(normal)
		surface.set_uv(v[1])
		surface.add_vertex(v[0])


## Eight-flat profile. Small irregularities affect only art, never a collider.
## U follows the length on top, edges and bottom whether a beam is X/Y/Z-aligned.
func _piece(a: Vector3, b: Vector3, across: Vector3, w: float, d: float, seed: int, wear := .012, slot := 0, cuts := 1) -> void:
	var axis := a.direction_to(b)
	var v := axis.cross(across).normalized()
	var u := v.cross(axis).normalized()
	var hw := w * 0.5
	var hd := d * 0.5
	var e := minf(minf(w * .16, d * .16), .031)
	var profile := PackedVector2Array([
		Vector2(-hw + e,-hd),Vector2(hw - e,-hd),Vector2(hw,-hd + e),Vector2(hw,hd - e),
		Vector2(hw - e,hd),Vector2(-hw + e,hd),Vector2(-hw,hd - e),Vector2(-hw,-hd + e),
	])
	var points := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var bias := rng.randf()
	for k in cuts + 1:
		var t := float(k) / cuts
		var p := a.lerp(b, t)
		var sway := rng.randf_range(-wear, wear)
		for q: Vector2 in profile:
			var chip := rng.randf_range(-wear, wear) if k == 0 or k == cuts else 0.0
			var drop := rng.randf_range(-wear * .52, wear * .05)
			points.append(p + u * (q.x + sway) + v * (q.y + drop) + axis * chip)
	var repeat := a.distance_to(b) * .72
	for k in cuts:
		var u0 := bias + float(k) / cuts * repeat
		var u1 := bias + float(k + 1) / cuts * repeat
		for j in 8:
			var n := (j + 1) % 8
			var v0 := fposmod(bias + j * .173, 1)
			var v1 := v0 + profile[j].distance_to(profile[n]) * 2.4
			_quad(slot, points[8*k+j], points[8*(k+1)+j], points[8*(k+1)+n], points[8*k+n],
				Vector2(u0,v0),Vector2(u1,v0),Vector2(u1,v1),Vector2(u0,v1))
	# Two fan caps, with end-grain coordinates rather than long wood stripes.
	var cap_slot := 1 if slot == 0 else slot
	_used_surfaces[cap_slot] = true
	var s := _surfaces[cap_slot]
	for top: bool in [false, true]:
		var off := 8 * cuts if top else 0
		for j in range(1, 7):
			for k: int in [0, j + 1, j] if top else [0, j, j + 1]:
				s.set_normal(axis if top else -axis)
				s.set_uv(profile[k] / Vector2(w, d) + Vector2(.5,.5))
				s.add_vertex(points[off + k])


func _stud(p: Vector3, dir: Vector3, size: float) -> void:
	_piece(p, p + dir * .022, Vector3.RIGHT if absf(dir.x) < .8 else Vector3.UP, size, size, 61, 0, 3)


func _metal(a: Vector3, b: Vector3, w: float, d: float) -> void:
	_piece(a, b, Vector3.RIGHT, w, d, 20, 0, 2)


func _draw_ladder() -> void:
	_begin()
	for x: float in [1.61, 2.49]:
		_piece(Vector3(x,-.235,-13.48),Vector3(x,9.58,-13.48),Vector3.RIGHT,.142,.15,107 + int(x*10),.009,0,7)
		_piece(Vector3(x,9.52,-13.478),Vector3(x,18.79,-13.478),Vector3.RIGHT,.142,.151,129 + int(x*10),.012,0,7)
		_metal(Vector3(x,-.215,-13.48),Vector3(x,.025,-13.48),.181,.191)
		_metal(Vector3(x,9.32,-13.554),Vector3(x,9.78,-13.554),.107,.033)
		for j in 5:
			var y := 1.18 + float(j) * 3.08
			# The first left rays hit a recessed glazing surface. Both
			# stays land on the stone pier there, with vertically split pads.
			var joins_pier := x < 2 and j < 3
			var ax := 2.49 if joins_pier else x
			var ay := y - .27 if joins_pier else y
			var wall: float = WALL_A[j] if x < 2 and not joins_pier else WALL_B[j]
			_metal(Vector3(x,y,-13.49),Vector3(ax,ay,wall+.026),.083,.071)
			_metal(Vector3(ax,ay-.125,wall-.013),Vector3(ax,ay+.126,wall-.013),.181,.054)
			if not joins_pier:
				_metal(Vector3(x,y,-13.20),Vector3(ax,ay-.33,wall+.003),.06,.06)
			for dy: float in [-.073,.081]:
				_stud(Vector3(ax,ay+dy,wall-.038),Vector3.FORWARD,.044)
				_stud(Vector3(x,y+dy,-13.55),Vector3.FORWARD,.032)
		# No masonry at 16.58. The last ties land on the actual roof slope.
		var eave_y := 18.0 - x
		_metal(Vector3(x,16.58,-13.47),Vector3(x,eave_y-.048,-11.83),.103,.094)
		_metal(Vector3(x,eave_y-.020,-12.01),Vector3(x,eave_y-.020,-11.67),.19,.10)
		_metal(Vector3(x,18.20,-13.48),Vector3(x,18.20,-13.18),.12,.084)
		for j in 51:
			if j % 2 == 0 or j > 45:
				_stud(Vector3(x,.14 + j * .37,-13.551),Vector3.FORWARD,.030)
	for j in 51:
		var rise := .14 + j * .37
		var wobble := sin(float(j)*2.91)*.011
		# Tenons run into both stiles and do not leave a floating rung gap.
		_piece(Vector3(1.578,rise+wobble,-13.470),Vector3(2.522,rise-wobble,-13.47 + wobble),
			Vector3.BACK,.105 + wobble * .51,.081 + wobble * .55,235+j,.010)
	_commit(get_node("../Ladder/Timber"))
	_begin()
	for y: float in [.52, 1.13]:
		_piece(Vector3(-.64,0,0),Vector3(.64,0,0),Vector3.BACK,.13,.154,411+int(y*100))
	var target := get_node("../Gate/BarLow") as MeshInstance3D
	_commit(target)
	var upper := get_node("../Gate/BarHigh") as MeshInstance3D
	upper.mesh = target.mesh


func _draw_ladder_feet() -> void:
	# The stiles terminate in steel shoes on sunken individual stone pads,
	# not on the weathered snow plane. Keep the actual climb line open.
	for i in 2:
		var at := Vector3(1.61 + .88 * i,-.211,-13.48)
		var pad := StaticBody3D.new()
		pad.name = "LadderBearing%d" % i
		add_child(pad)
		pad.position = at
		var shape := BoxShape3D.new()
		shape.size = Vector3(.232,.212,.310)
		var col := CollisionShape3D.new()
		col.shape = shape
		pad.add_child(col)
		var slab := BoxMesh.new()
		slab.size = shape.size
		slab.material = SILL_STONE
		var visual := MeshInstance3D.new()
		visual.mesh = slab
		pad.add_child(visual)


func _draw_roof() -> void:
	for item: Array in [["BeamA",1.0,8.58,401],["BeamB",.90,9.298785,443],["CrossFooting",1.06,1.08,487]]:
		var width: float = item[1]
		var length: float = item[2]
		var seed: int = item[3]
		_begin()
		_piece(Vector3(0,0,-length/2),Vector3(0,0,length/2),Vector3.RIGHT,width-.018,.25,
			seed,.024 if length>3.0 else .015,0,maxi(1,roundi(length/.83)))
		if length > 3.0:
			# Old supporting straps are fixed to the moved mesh, not independent colliders.
			for z: float in [-length*.37, length*.31]:
				for side: float in [-1.0,1.0]:
					var x := side*(width*.5-.016)
					_piece(Vector3(x,-.158,z),Vector3(x,.04,z),Vector3.BACK,.076,.032,seed,0.0,2)
					_stud(Vector3(x,-.021,z),Vector3.RIGHT*side,.023)
				# Each strap curls over the edge of its own beam; it is thin
				# enough to remain inside the already authored route envelope.
				for side: float in [-1.0,1.0]:
					var x := side*(width*.5-.066)
					_piece(Vector3(x-side*.064,.121,z),Vector3(x+side*.046,.121,z),
						Vector3.BACK,.073,.011,seed,0.0,2)
					_stud(Vector3(x-side*.035,.123,z),Vector3.UP,.023)
		for z: float in [-length/2+.16, length/2-.17]:
			for x: float in [-width*.28,width*.31]:
				_stud(Vector3(x,.114,z),Vector3.UP,.033)
		_commit(get_node("../Walk/%s/Mesh" % item[0]))
	_begin()
	for i in ROOF_FEET.size():
		var foot: Vector3 = ROOF_FEET[i]
		var head := Vector3(foot.x,18.13,foot.z)
		_piece(foot - Vector3.UP * .035,head,Vector3.BACK,.118,.141,508+i,.010)
		_metal(foot + Vector3(0,-.038,-.165),foot + Vector3(0,-.038,.17),.22,.065)
		if foot.y < 17.1:
			var offset := .38
			_piece(foot + Vector3(0,-.028,-offset),head + Vector3(0,-.065,0),
				Vector3.RIGHT,.087,.093,541+i,.008)
	# A narrow transverse bearing spans the scarf of the two different runs;
	# it is under the original tread and does not widen the walking surface.
	_piece(Vector3(1.47,18.045,-5.10),Vector3(2.64,18.045,-5.10),Vector3.BACK,.214,.19,503,.006)
	_piece(Vector3(1.73,17.92,-5.50),Vector3(1.93,18.08,-4.91),Vector3.RIGHT,.114,.108,591,.006)
	_commit(get_node("../Walk/Supports"))
