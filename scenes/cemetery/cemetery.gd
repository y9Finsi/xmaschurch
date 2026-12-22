@tool
extends Node3D
## Station 36 is the cemetery threshold. Negative stations extend the approach
## south, leaving burial plots, lights and both paths in the same coordinates.
const GATE := -48
const SENTINEL := preload("sentinel.gd")
const DAY2_STORY := preload("res://scenes/events/day_02/day2_cemetery_story.gd")
const ALT_GAP := 61 # west, past the family crypts
const BREACHES := [{"station":61,"side":-1.,"label":"Дальний ивовый угол"},{"station":47,"side":1.,"label":"Восточная лампадка"}]
var _alt_closed: StaticBody3D
var _main_closed: StaticBody3D
var _alt_breach: Node3D
var _active_gap: int = GAP
var _east_marks: Node3D
const CANOPY := preload("res://scenes/environment/winter_canopy.gd")
var _angels: Array[StaticBody3D] = []
var _armed := false
var _blocked := false
var _warned := false
var _turn_heard := false
var _inside_breach := false
var _escaped := false
var _returned := false
var _forest_scare := false
const CUES := preload("res://scripts/game_cues.gd")
const GAP := 47
const JUNCTION := -9
const PACK := "res://assets/models/winter_cemetery/"
const PINE := preload("res://scenes/props/pine_a.tscn")
const ROCK := preload("res://assets/retroworld/3D_Retro_World 0.01/GLTF/Rocks/Rock_01.glb")
const SPRUCE_A := preload("res://scenes/props/spruce_a.tscn")
const SPRUCE_B := preload("res://scenes/props/spruce_b.tscn")
const ROCK_B := preload("res://assets/retroworld/3D_Retro_World 0.01/GLTF/Rocks/Rock_03.glb")
const LAMP := preload(PACK + "Lamp_Post_01.glb")
const DEAD := preload(PACK + "Tree_Dead_01.glb")
const FENCE := preload(PACK + "Fence_Iron_2m_01.glb")
const CRYPT := preload(PACK + "Crypt_01.glb")
const CROSS := preload(PACK + "Gravestone_Cross_01.glb")
const SPADE := preload(PACK + "Shovel_Dirt_01.glb")
const ANGEL := preload(PACK + "angel.glb")
const BROKEN := preload(PACK + "angel_broken.glb")
const MEMORIALS := preload("res://scenes/environment/yard_memorials.gd")
const WATCHER := preload("res://scenes/environment/grave_angel.gd")
const WINTER_ROCK := preload("res://assets/materials/grounds/winter_rock.tres")
const RIME := preload("rime.gdshader")
const DEAD_BARK := preload("dead_bark.gdshader")
const DEAD_BARK_NORMAL := preload("res://assets/textures/close_finishes/dead_bark_n.png")
const DEAD_BARK_ROUGH := preload("res://assets/textures/close_finishes/dead_bark_r.png")
const LOCAL_AIR := preload("res://scenes/environment/atmosphere_reset/local_scatter.gd")
const TRAIL := preload("trail_snow.tres")
const TIMBER := preload("res://assets/materials/grounds/yard_wood.tres")
var _rng := RandomNumberGenerator.new()
var _body := StaticBody3D.new()
var _models := {}
var _trees := {}
var _memorial_materials := {}
var _batches := {}

func _ready() -> void:
	_rng.seed = 2412
	add_child(_body)
	_terrain()
	_forest()
	_pass()
	_burial_ground()
	_stage_descent()
	_flush()
	_grove_layers()
	_prepare_day2_breaches()
	if not Engine.is_editor_hint():
		var story := DAY2_STORY.new()
		story.name = "Day2CemeteryStory"
		story.cemetery = self
		add_child(story)

func _point(d: float, x := 0.) -> Vector3:
	var travel := d-GATE
	var east := sin(PI*clampf((travel-4.)/40.,0.,1.))
	var west := sin(PI*clampf((travel-44.)/40.,0.,1.))
	var height := -.2-6.*smoothstep(6.,36.-GATE,travel)
	# Overlap the yard by two metres, rising gently through its snow surface.
	height += .036*smoothstep(2.,4.,travel)*(1.-smoothstep(4.,8.,travel))
	return Vector3(-14.+9.*east*east-6.*west*west+x,height,-30.-travel)

# The old track disappears under snow. This contour reserves a walkable
# route among the trees, with clearings and short dead ends at the bends.
func _woodline(d: float) -> float:
	return 2.24 + 11.*smoothstep(-10,4,d) - 1.75*smoothstep(4,10,d) + 8.*smoothstep(10,21,d) - 3.*smoothstep(21,28,d) + 6.5*smoothstep(28,39,d)


func _terrain_bank(d: float, x: float) -> float:
	var branch := minf(absf(x-_woodline(d)),absf(x-west_track(d))) if d>=JUNCTION-3 else 100.
	return smoothstep(2,6,minf(absf(x),branch))*smoothstep(GATE+4,GATE+12,d)*(1.-smoothstep(30,36,d))


func _terrain_vertex(d: float, x: float, bank: float) -> Vector3:
	var p := _point(d,x)
	p.y += bank*(1.2+.6*sin(d*.43+x*.18))
	p.y -= 8.*smoothstep(27 if x>0 else 22,34,absf(x)) + 9.*smoothstep(72,86,d)
	return p


func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for d in range(GATE+2,87):
		for x in range(-34,35):
			var bank := _terrain_bank(d,x)
			var p := _terrain_vertex(d,x,bank)
			st.set_color(Color.WHITE*(1.-bank*.34))
			st.set_uv(Vector2(x,d))
			st.set_uv2(Vector2(x-(west_track(d) if x<0 else _woodline(d)),d-GATE))
			st.add_vertex(p)
			if d>GATE+2 and x>-34:
				var i := (d-GATE-2)*69+x+34
				for index in [i-70,i-1,i,i-70,i,i-69]:
					st.add_index(index)
	st.generate_normals()
	var view := MeshInstance3D.new()
	view.mesh = st.commit()
	view.material_override = TRAIL
	add_child(view)
	view.create_trimesh_collision()


func west_track(d: float) -> float:
	return -2.24 - 17.52*smoothstep(JUNCTION-1.,35.,d) - .92*sin(d*.16)*smoothstep(0.,25.,d)


func day2_breach_station() -> int:
	return _active_gap


func day2_breach_info(id: int = -1) -> Dictionary:
	var index := (0 if _active_gap == ALT_GAP else 1) if id < 0 else clampi(id,0,1)
	var desc: Dictionary = BREACHES[index]
	return {"id":index,"station":desc.station,"side":desc.side,"label":desc.label,
		"interior":_point(desc.station,desc.side*17.15),"outside":_point(desc.station,desc.side*19.25)}


func set_day2_breach(alternate: bool) -> void:
	if not is_instance_valid(_alt_closed): return
	_active_gap = ALT_GAP if alternate else GAP
	_alt_closed.visible = not alternate
	_alt_closed.set_deferred("collision_layer", 0 if alternate else 1)
	_main_closed.visible = alternate
	_main_closed.set_deferred("collision_layer", 1 if alternate else 0)
	_alt_breach.visible = alternate
	_east_marks.visible = not alternate


func _prepare_day2_breaches() -> void:
	for i in 2:
		var gate := day2_breach_info(i)
		var side: float = gate.side
		var station: int = gate.station
		var panel := StaticBody3D.new()
		panel.name = "Секция у пролома %s" % station
		panel.position = _point(station,side*18.)
		panel.collision_mask = 0
		add_child(panel)
		var block := BoxShape3D.new()
		block.size = Vector3(.31,2.45,2.04)
		var collision := CollisionShape3D.new()
		collision.shape = block
		collision.position.y = 1.22
		panel.add_child(collision)
		var intact := FENCE.instantiate() as Node3D
		intact.rotation.y = PI*.5
		panel.add_child(intact)
		var marks := Node3D.new()
		marks.name = gate.label
		marks.position = panel.position
		add_child(marks)
		var loose := FENCE.instantiate() as Node3D
		loose.position = Vector3(side*1.72,.04,1.18)
		loose.rotation = Vector3(-PI*.49,.19*side,0)
		marks.add_child(loose)
		var iron := preload("res://assets/materials/finish_library/forged_iron.tres")
		for edge: float in [-1.,1.]:
			for h: float in [.36,.84]:
				var bar := MeshInstance3D.new()
				var mesh := BoxMesh.new()
				mesh.size = Vector3(.05,.055,.39)
				mesh.material = iron
				bar.mesh = mesh
				bar.position = Vector3(side*.08,h,edge*.94)
				bar.rotation = Vector3(edge*.34,side*edge*.52,.2)
				marks.add_child(bar)
		var glow := OmniLight3D.new()
		glow.name = "Свет удалённой лампадки"
		glow.position = Vector3(-side*.47,.38,.94)
		glow.light_color = Color("ef9b58")
		glow.light_energy = .90
		glow.omni_range = 3.3
		marks.add_child(glow)
		var glass := CylinderMesh.new()
		glass.height = .20
		glass.top_radius = .068
		glass.bottom_radius = .081
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color("883522")
		mat.emission_enabled = true
		mat.emission = Color("d8511d")
		mat.emission_energy_multiplier = .54
		glass.material = mat
		var lamp := MeshInstance3D.new()
		lamp.name = "Качающаяся лампадка"
		lamp.mesh = glass
		lamp.position = glow.position
		marks.add_child(lamp)
		if not Engine.is_editor_hint():
			var swing := lamp.create_tween().set_loops().set_trans(Tween.TRANS_SINE)
			swing.tween_property(lamp,"rotation:z",.13,1.14)
			swing.tween_property(lamp,"rotation:z",-.13,1.06)
		if i == 0:
			_alt_closed = panel
			_alt_breach = marks
		else:
			_main_closed = panel
			_east_marks = marks
	set_day2_breach(false)

func _block(p: Vector3, size: Vector3, yaw := 0.) -> void:
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	col.shape = box
	col.position = p + Vector3.UP*size.y*.5
	col.rotation.y = yaw
	_body.add_child(col)

func _forest() -> void:
	# The churchyard, windbreaks and cemetery all use the same imported meshes.
	for tree: PackedScene in [SPRUCE_A,SPRUCE_B,PINE]:
		var sample := tree.instantiate() as MeshInstance3D
		_trees[tree] = sample.mesh
		_batches[sample.mesh] = []
		sample.free()
	for side in [-1.,1.]:
		for d in range(GATE+6,36,3):
			if side>0 and d>=JUNCTION-4:
				continue
			_conifer(_point(d,side*_rng.randf_range(5.6,8.8)),_rng.randf_range(6.,11.))
			if d%2:
				_conifer(_point(d,side*_rng.randf_range(10,14)),_rng.randf_range(11.,17.))
		for d in range(34,73,3):
			if side>0 and d<52:
				continue
			_conifer(_point(d+_rng.randf(),side*_rng.randf_range(20.,22.)),_rng.randf_range(6.,14.))
			if d%2:
				_conifer(_point(d,side*24.5)-Vector3.UP*1.4,_rng.randf_range(12.,18.))
	_escape_woods()
	# An entirely separate western route leads from the far crypt to the original
	# descent at its left-hand timber opening; the shelf never reaches the world edge.
	for d in range(JUNCTION,ALT_GAP+1,2):
		var left := _point(d,west_track(d)-2.55)
		var next := _point(d+2,west_track(d+2)-2.55)
		var edge := next-left
		_block((next+left)*.5-Vector3.UP*.4,Vector3(.35,3.3,edge.length()+.14),atan2(edge.x,edge.z))
		if d%6 == 1: _conifer(left-Vector3(.55,0.,0.),8.8)
	_block(_point(ALT_GAP+1.5,-20.25),Vector3(4.7,2.5,.32))
	for x in range(-20,21,3):
		_conifer(_point(_rng.randf_range(71.4,73.),x),_rng.randf_range(7.,13.))
		if x%2:
			_conifer(_point(76,x+1.2)-Vector3.UP*1.6,_rng.randf_range(13.,18.))


func _escape_woods() -> void:
	# The outside ridge wraps around the far end of the breach. Keep
	# navigation and collision on the same height profile as the snow.
	for d in range(-14,50,2):
		var line := _woodline(d)
		var width := 4.3+.86*sin(.52*d)
		var outer := _point(d,line+width)
		var next := _point(d+2,_woodline(d+2)+4.3+.86*sin(.52*(d+2)))
		var edge := next-outer
		_block((outer+next)*.5-Vector3.UP,Vector3(.44,4.2,edge.length()+.5),atan2(edge.x,edge.z))
		_conifer(_seat_escape_ornament(outer),_rng.randf_range(8.,15.))
		_conifer(_seat_escape_ornament(outer+Vector3(1.7,-.36,1.)),_rng.randf_range(10.,18.))
		var rock_origin := outer-Vector3.UP*.53
		var rock_size := _rng.randf_range(.52,.93)
		if d == 40:
			# The oversized rock and the trunk otherwise share the same
			# staging point. Keep both outside the route, separated along
			# the downhill shoulder and seated on the real snow.
			rock_origin += Vector3(3.15,0.,-1.18)
			rock_size *= .49
		_put_escape_rock(ROCK if d%4 else ROCK_B,rock_origin,rock_size,d)
		if d<36:
			for x in range(5,roundi(line-2.6),3):
				var tree := _point(d,x+_rng.randf_range(-.56,.56))
				_conifer(tree,_rng.randf_range(6.,14.))
				_block(tree,Vector3(.58,3.5,.58))
		if d>=-2 and d<43 and d%6==0:
			var tree := _point(d,line+(2.3 if d%12 else -2.4))
			_conifer(tree,_rng.randf_range(6.,10.))
			_block(tree,Vector3(.62,3.2,.62))
	for end in [-14,50]:
		var start := 18. if end==50 else 2.24
		var span := _woodline(end)+4.3+.86*sin(.52*end)-start
		_block(_point(end,start+span*.5),Vector3(span+.42,3.6,.45))
		for x in range(ceili(start)+1,ceili(start+span)+1,2):
			_conifer(_point(end,x),_rng.randf_range(8.,13.))
			# Keep boulders at the shoulder, never in the rail or iron bars.
			if end == -14 and x == 3:
				_put_rock_on_snow(ROCK,_point(end,x+1.03),.69*.65,x)
			elif end == 50 and x in [19,21]:
				_put_rock_on_snow(ROCK,_point(end,x+1.28),.69*.68,x)
			else:
				_put(ROCK,_point(end,x)-Vector3.UP*.33,.69,x)


# Outer escape ornaments used the longitudinal path height, but the east
# terrain falls away after column 27. Seat only render-only trees/rocks on
# that exact same tessellation; keep blockers and width on the original path.
func _seat_escape_ornament(point: Vector3, sink := 0.) -> Vector3:
	var station := float(GATE) - 30. - point.z
	var d := floori(station)
	var center := lerpf(_point(d).x,_point(d+1).x,station-d)
	var x := floori(point.x-center)
	if d < 34 or x < 27:
		return point
	var height := _terrain_surface_y(point)
	if not is_nan(height) and point.y > height+.1:
		return Vector3(point.x,height-sink,point.z)
	return point


func _terrain_surface_y(point: Vector3) -> float:
	var station := float(GATE) - 30. - point.z
	var d := floori(station)
	var center := lerpf(_point(d).x,_point(d+1).x,station-d)
	var x := floori(point.x-center)
	if d < GATE+2 or d >= 86 or x < -34 or x >= 34:
		return NAN
	var a := _terrain_vertex(d,x,_terrain_bank(d,x))
	var b := _terrain_vertex(d+1,x,_terrain_bank(d+1,x))
	var c := _terrain_vertex(d+1,x+1,_terrain_bank(d+1,x+1))
	var e := _terrain_vertex(d,x+1,_terrain_bank(d,x+1))
	for tri: Array in [[a,b,c],[a,c,e]]:
		var hit = Geometry3D.segment_intersects_triangle(point+Vector3.UP*2.,point-Vector3.UP*9.,tri[0],tri[1],tri[2])
		if hit != null:
			return hit.y
	return NAN


func _put_escape_rock(source: PackedScene, point: Vector3, scale_by: float, yaw: float) -> void:
	var record := _model(source)
	var placement: Transform3D = Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale_by),point)*record[1]
	# Rock_03 uses an offset sculpt pivot. Seat below the visible center of
	# the rock rather than trusting the placement origin to be its footing.
	var bounds: AABB = placement*record[0].get_aabb()
	var bottom := Vector3(bounds.get_center().x,bounds.position.y,bounds.get_center().z)
	placement.origin.y += _seat_escape_ornament(bottom,.28).y-bottom.y
	_batches[record[0]].append(placement)


func _put_rock_on_snow(source: PackedScene, point: Vector3, scale_by: float, yaw: float) -> void:
	var record := _model(source)
	var tr: Transform3D = Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale_by),point)*record[1]
	var bounds: AABB = tr*record[0].get_aabb()
	var height := _terrain_surface_y(bounds.get_center())
	if not is_nan(height):
		tr.origin.y += height - .23 - bounds.position.y
	_batches[record[0]].append(tr)


func _conifer(at: Vector3, height: float) -> void:
	var d := GATE - 30. - at.z
	if d >= JUNCTION-3 and d <= ALT_GAP+1 and absf(at.x - _point(d,west_track(d)).x) < 1.38:
		return
	var kind := PINE if height>12. and _rng.randf()<.53 else (SPRUCE_A if _rng.randf()<.5 else SPRUCE_B)
	var mesh: Mesh = _trees[kind]
	var h := height/mesh.get_aabb().size.y
	var w := h*_rng.randf_range(.76,1.09)
	var tilt := Vector3(_rng.randf_range(-.06,.06),_rng.randf()*TAU,_rng.randf_range(-.07,.07))
	_batches[mesh].append(Transform3D(Basis.from_euler(tilt).scaled_local(Vector3(w,h,w)),at-Vector3.UP*.23))


# Compose three readings of the descent without changing the rail collision,
# footpath or sentinel sight-lines. The cluster masses sit on the outer banks:
# a near west shoulder announces the turn, a second pocket breaks up the
# parallel forest rows, and the last low group frames the burial threshold.
# Keep the east/south gap toward the church open for the walk back.
func _stage_descent() -> void:
	var prior_seed_state := _rng.state
	_rng.seed = 74659
	for tree: Vector3 in [
		Vector3(-38., -5.1, 7.4), Vector3(-35.7, -6.3, 4.2), Vector3(-38.9, -8.4, 9.6),
		Vector3(-27.1, 5.4, 5.2), Vector3(-28.7, 7.3, 8.8), Vector3(-30.6, 9.4, 7.4),
		Vector3(-6.8, -5.2, 5.7), Vector3(-9.1, -7.4, 9.1), Vector3(-4.7, -8.6, 7.5),
		Vector3(22.8, -6.8, 4.6), Vector3(25.1, -8.4, 8.5),
	]:
		_conifer(_descent_shoulder(tree.x, tree.y) + Vector3.UP * 0.1, tree.z)
	for rock: Vector4 in [
		Vector4(-39.3, -4.9, .43, .7), Vector4(-37.4, -5.2, .26, 1.3),
		Vector4(-27.9, 5.1, .37, 2.1), Vector4(-26.7, 5.8, .22, 2.7),
		Vector4(-8.9, -4.9, .34, -.44), Vector4(23.6, -5.4, .29, .5),
	]:
		_put(ROCK_B if rock.z > .35 else ROCK, _descent_shoulder(rock.x, rock.y) - Vector3.UP * .35, rock.z, rock.w)
	_rng.state = prior_seed_state


# Deepen both sides without losing the gated corridor and return vista:
# tall off-axis crowns behind shorter growth plus a few lifted bare limbs.
func _grove_layers() -> void:
	var trees: Array = []
	for site: Array in [
		[-35.1, -4.91, 6.7, .93, .47, 3], [-31.9, -5.65, 2.45, .94, 2.68, 1],
		[-34.72, -9.3, 11.1, .91, 2.64, 2], [-40.16, -10.12, 7.38, 1.05, 1.56, 0],
		[-30.55, 4.82, 6.8, .95, 1.49, 1], [-29.36, 5.57, 2.75, 1.11, -.63, 0],
		[-29.81, 9.57, 11.5, .99, -.39, 2], [-24.34, 4.84, 4.6, 1.01, 2.26, 3],
		[-23.51, -5.21, 3.2, .99, -.91, 1], [-25.21, -8.32, 8.2, 1.04, 2.23, 0],
		[-17.57, -4.85, 5.2, 1.02, 2.09, 1], [-15.13, -6.62, 10.8, 1.02, 1.28, 2],
		[-11.65, -5.55, 2.8, .83, 1.82, 0], [-5.85, -8.93, 10.7, 1.09, 2.44, 2],
		[-3.4, -5.47, 5.3, 1.03, .65, 3], [1.35, -5.67, 3.28, .98, 2.03, 1],
		[10.25, -6.55, 11.45, .92, .41, 2], [14.35, -4.84, 4.8, 1.07, -.46, 1],
		[22.83, -6.15, 7., .93, -.89, 3], [25.57, -8.77, 10.85, .96, 1.37, 0],
		[29.2, -6.72, 4.2, 1.02, 1.55, 1], [34.35, -8.23, 8.45, .98, -.36, 0],
		[40.2, -19.47, 12.1, .97, 1.4, 1], [42.72, -21.1, 9.7, 1.08, .61, 0],
		[49.28, -19.5, 6.5, .94, .72, 3], [53.49, -19.25, 11.7, .82, 1.41, 2],
		[62.88, 19.6, 8.25, .95, 2.69, 0], [68.34, 20.87, 10., 1.06, -.81, 1],
	]:
		# East of the junction is an actual return route: no new silhouettes
		# there except far outside the last fenced-in rows.
		var d: float = site[0]
		var x: float = site[1]
		var root := _descent_shoulder(d, x) - Vector3.UP * .13
		trees.append([root, site[2], site[3], site[4], site[5]])
	CANOPY.plant(self, "StagedCemeteryGrove", trees)


func _descent_shoulder(d: float, x: float) -> Vector3:
	# These tight groups are away from the sculpted outer edge, so they need
	# the same bank rise (but not the distant falloff) as the snow vertices.
	var p := _point(d, x)
	var bank := _terrain_bank(d, x)
	p.y += bank * (1.2 + .6 * sin(d * .43 + x * .18))
	return p


func _pass() -> void:
	var wood := BoxMesh.new()
	wood.size = Vector3.ONE
	var weathered := TIMBER.duplicate() as ShaderMaterial
	weathered.set_shader_parameter("tint",Color("684e40"))
	weathered.set_shader_parameter("grain_strength",3.5)
	weathered.set_shader_parameter("repeats_per_metre",Vector2(.55,1.8))
	wood.material = weathered
	var iron := BoxMesh.new()
	iron.size = Vector3.ONE
	iron.material = preload("res://assets/materials/finish_library/forged_iron.tres")
	_batches[iron] = []
	_batches[wood] = []
	for side: float in [-1.,1.]:
		for d in range(GATE,36,2):
			if d>=JUNCTION-3 and d<JUNCTION+3:
				continue
			var a := _point(d,side*2.24)
			var b := _point(d+2,side*2.24)
			_rail(a,b,wood,iron,d>=GATE+2)
			if d>=GATE+6 and (side<0 or d<JUNCTION-5 or d>2):
				var rock := ROCK if _rng.randf()<.5 else ROCK_B
				var inset := _rng.randf_range(2.2,3.2)
				var prominence := _rng.randf()
				var yaw := _rng.randf()*TAU
				# A rock model is 4–6 m across unscaled. Favor interrupted
				# patches, not a full-height rock wall along both handrails.
				# Consume the same four draws even at an empty station.
				var pocket := (d - GATE + (2 if side > 0.0 else 0)) % 10
				if pocket in [2,6]:
					continue
				var shoulder := side * (2.24 + inset + (.75 if pocket == 0 else .35))
				var scale_by := lerpf(.17, .34, prominence)
				if pocket == 0:
					scale_by += .12
				var at := _descent_shoulder(d, shoulder) - Vector3.UP * .37
				_put(rock, at, scale_by, yaw)
		for d in range(36,70,2):
			var opening := (side < 0 and d+1 == ALT_GAP) or (side > 0 and d+1 == GAP)
			if not opening:
				_put(FENCE,_point(d+1,side*18),1,PI*.5)
				_block(_point(d+1,side*18),Vector3(.27,2.45,2.02))
		_block(_point(36,side*10),Vector3(16.2,2.45,.28))
		for x in range(3,18,2):
			_put(FENCE,_point(36,side*x))
	_gateposts(iron)
	_lamp(_point(37.2,-1.55), 1.0, 1.0, true)
	_block(_point(70),Vector3(36,2.45,.3))
	# Break up the old line of oversized boulders. Keep six accents, all
	# beyond the fence, so the back grave plots and iron silhouette read.
	var edge_rocks := [
		Vector3(-15.30,75.20,.52), Vector3(-8.35,74.80,.49),
		Vector3(-3.90,76.90,.61), Vector3(4.05,74.30,.43),
		Vector3(9.40,75.25,.56), Vector3(15.70,76.05,.53),
	]
	for x in range(-17,18,2):
		_put(FENCE,_point(70,x))
		if x%3 == 0:
			var site: Vector3 = edge_rocks[int((x+15)/6.0)]
			_put_rock_on_snow(ROCK,_point(site.y,site.x),1.3*site.z,x)
	for d in [-45,-34,-23,-12,1,10,20,31,49,60,66]:
		var side := 1.0 if d % 2 else -1.0
		# Keep the first turn legible and the grave threshold distinct; the
		# other lanterns mark direction without making a runway of equal pools.
		var focus := 0.94 if d in [-45,-23,10,60] else (0.65 if d in [-34,1,31,49] else 0.79)
		_lamp(_point(d,side * 1.68), focus, -side, d == -45)

func _gateposts(iron: Mesh) -> void:
	# The plinth fills the narrow throat between the masonry uprights.
	var stone := BoxMesh.new()
	var masonry := preload("res://assets/materials/grounds/yard_stone_grain.tres").duplicate() as ShaderMaterial
	# The source albedo is masonry, not the unrelated paving slab atlas used
	# by the shared yard resource. Match its original OpenGL relief locally.
	masonry.set_shader_parameter("relief_map", preload("res://assets/LoafbrrAssets/GothicLikeStructures/textures/Wall_Brick_A/Wall_Brick_A_Normal_1K.png"))
	masonry.set_shader_parameter("relief_strength",.15)
	masonry.set_shader_parameter("tint",Color("717078"))
	masonry.set_shader_parameter("grain_strength",2.4)
	masonry.set_shader_parameter("repeats_per_metre",Vector2(.64,.64))
	stone.material = masonry
	var snow := BoxMesh.new()
	snow.material = preload("res://assets/materials/grounds/snow.tres")
	_batches[stone] = []
	_batches[snow] = []
	for side in [-1.,1.]:
		var p := _point(36,side*1.64)
		_block(p,Vector3(.84,2.5,.82))
		_batches[stone].append(Transform3D(Basis.from_scale(Vector3(.70,1.89,.68)),p+Vector3.UP*.95))
		_batches[stone].append(Transform3D(Basis.from_scale(Vector3(.84,.32,.82)),p+Vector3.UP*.16))
		_batches[stone].append(Transform3D(Basis.from_scale(Vector3(.85,.15,.83)),p+Vector3.UP*1.91))
		_batches[snow].append(Transform3D(Basis.from_scale(Vector3(.87,.061,.845)),p+Vector3.UP*2.01))
		for high in [.37,1.78]:
			_batches[iron].append(Transform3D(Basis.from_scale(Vector3(.72,.052,.7)),p+Vector3.UP*high))
		_batches[iron].append(Transform3D(Basis.from_scale(Vector3(.061,.49,.044)),p+Vector3.UP*2.27))
		_batches[iron].append(Transform3D(Basis.from_scale(Vector3(.312,.054,.045)),p+Vector3.UP*2.36))

func _breach(iron: Mesh) -> void:
	# Cut rails are bent outwards. A torn-off panel lies flat in the snow.
	for side in [-1.,1.]:
		var base := _point(GAP+side*.94,18.)
		for h in [.26,1.07]:
			var bent := Basis.from_euler(Vector3(side*.35,side*.69,.15))
			_batches[iron].append(Transform3D(bent.scaled_local(Vector3(.058,.06,.63)),base+Vector3(.2,h,side*.22)))
		var snapped := Basis(Vector3.FORWARD,.49)
		_batches[iron].append(Transform3D(snapped.scaled_local(Vector3(.068,.85,.068)),base+Vector3(.19,.34,0)))
	var model := _model(FENCE)
	var flat := Basis.from_euler(Vector3(-PI*.49,.19,0))
	_batches[model[0]].append(Transform3D(flat,_point(45.4,19.6)+Vector3.UP*.04)*model[1])
	# A single guttering votive picks out the torn iron from the graves.
	var ember := OmniLight3D.new()
	ember.position = _point(GAP-1.24,17.62)+Vector3.UP*.32
	ember.omni_range = 3.4
	ember.light_energy = 1.52
	ember.light_color = Color("ff7b40")
	add_child(ember)

func _rail(a: Vector3,b: Vector3,wood: Mesh,iron: Mesh,visible_rail := true) -> void:
	var mid := a.lerp(b,.5)
	var along := Vector2(b.x-a.x,b.z-a.z)
	_block(mid-Vector3.UP,Vector3(.22,4.,along.length()+.22),atan2(along.x,along.y))
	if visible_rail:
		_batches[wood].append(Transform3D(Basis.from_scale(Vector3(.15,1.26,.15)),a+Vector3.UP*.49))
		_batches[iron].append(Transform3D(Basis.from_scale(Vector3(.168,.09,.168)),a+Vector3.UP*1.04))
		var rail := Basis.looking_at(b-a)*Basis.from_scale(Vector3(.12,.13,a.distance_to(b)+.15))
		_batches[wood].append(Transform3D(rail,mid+Vector3.UP*.92))

func _lamp(p: Vector3, focus: float, inward: float, contact: bool) -> void:
	_put(LAMP,p)
	_block(p,Vector3(.25,2.5,.25))
	# The hood stops uplight. The source sits under its lip, clear of the
	# batched iron housing, so the near snow and rail can receive a soft shadow.
	var light := SpotLight3D.new()
	light.position = p + Vector3(inward*.15,2.14,0.)
	light.basis = Basis.looking_at(Vector3(inward*.30,-1.,0.), Vector3.FORWARD)
	light.light_color = Color("ffd5a0")
	light.light_energy = 2.5 * focus
	light.light_specular = .23
	light.spot_range = 6.45
	light.spot_angle = 66.
	light.spot_angle_attenuation = .67
	light.spot_attenuation = 1.19
	light.shadow_enabled = contact
	light.shadow_bias = .047
	light.shadow_blur = 1.65
	light.distance_fade_enabled = true
	light.distance_fade_begin = 25.
	light.distance_fade_shadow = 12.
	light.distance_fade_length = 7.
	add_child(light)
	if contact or focus > .72:
		LOCAL_AIR.install(self, &"PathLampAir", light.position-Vector3.UP*.075,
			light.position-light.basis.z*2.48, Vector2(.09,.10),Vector2(.69,.64),
			Color(.88,.69,.45),.163*focus,.118,Vector2(15.,28.))

func _burial_ground() -> void:
	for side in [-1.,1.]:
		for d in [38,52,63]:
			var p := _point(d,side*(2.96 if d==38 else 4.1))
			var model := _model(BROKEN if d==52 and side>0 else ANGEL)
			var angel := SENTINEL.new()
			angel.name = "Ангел %d %d" % [side,d]
			angel.position = p
			angel.setup(model[0],model[1],-side*.53)
			add_child(angel)
			_angels.append(angel)
		for d in [41,49,58,67]:
			var tree := _point(d,side*_rng.randf_range(14,16))
			_put(DEAD,tree,_rng.randf_range(1.4,2.1),d)
			_block(tree,Vector3(.46,2,.46))
		for d in [43,54,65]:
			for x in [11.1,12.9]:
				_put(CROSS,_point(d,side*x),_rng.randf_range(.8,1.3),_rng.randf_range(-.28,.28))
				_block(_point(d,side*x),Vector3(.44,1,.25))
		for d in [41,53,62]:
			var row := MEMORIALS.new()
			# Leave a clear aisle to the torn fence.
			var start: int = 39 if side>0 and d==41 else d
			row.position = _point(start,side*7.6) + Vector3(16.8,.2,5)
			row.name = "Memorials %d %d" % [side,d]
			row.material_cache = _memorial_materials
			row.include_family = d==41 and side<0
			add_child(row)
	for x in [-11,0,11]:
		var p := _point(66,x)
		var size := 1.78 if x==0 else 1.21
		_put(CRYPT,p,size)
		_block(p,Vector3(2,2.9,2.49)*size)
	_put(SPADE,_point(47,4.5))
	_lamp(_point(50,-6.1), .79, 1.0, false)
	# A few red glass votives around the vaults and at the old family plot.
	var glass := CylinderMesh.new()
	glass.top_radius = .065
	glass.bottom_radius = .076
	glass.height = .18
	glass.radial_segments = 8
	var ruby := StandardMaterial3D.new()
	ruby.albedo_color = Color("73182a")
	ruby.emission_enabled = true
	ruby.emission = Color("e73911")
	ruby.emission_energy_multiplier = .17
	glass.material = ruby
	var wick := SphereMesh.new()
	wick.radius = .026
	wick.height = .092
	wick.radial_segments = 6
	wick.rings = 3
	var flame := ruby.duplicate() as StandardMaterial3D
	flame.emission = Color("ffb34f")
	flame.emission_energy_multiplier = 3.1
	wick.material = flame
	var rim := CylinderMesh.new()
	rim.top_radius = .071
	rim.bottom_radius = .072
	rim.height = .037
	rim.radial_segments = 8
	rim.material = preload("res://assets/materials/finish_library/patinated_bronze.tres")
	_batches[rim] = []
	_batches[glass] = []
	_batches[wick] = []
	for pos in [_point(GAP-1.26,17.32),_point(49.6,-8.2),_point(63.3,.95),_point(64.,-10.45),_point(64.,11.52),_point(37.,-2.56)]:
		for i in 3:
			var base: Vector3 = pos+Vector3(.19*i,.09,.18*sin(i*2.4))
			_batches[glass].append(Transform3D(Basis.IDENTITY,base))
			_batches[rim].append(Transform3D(Basis.IDENTITY,base+Vector3.UP*.08))
			_batches[wick].append(Transform3D(Basis.IDENTITY,base+Vector3.UP*.111))
	var watcher := WATCHER.new()
	watcher.name = "Stone angel at the family plot"
	watcher.position = _point(59,-3.4)
	watcher.rotation.y = .65
	watcher.pose_changed.connect(_first_turn)
	add_child(watcher)

func _put(source: PackedScene, p: Vector3, scale_by := 1., yaw := 0.) -> void:
	var record := _model(source)
	_batches[record[0]].append(Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*scale_by),p)*record[1])

func _model(source: PackedScene) -> Array:
	if not _models.has(source):
		var root := source.instantiate()
		var part := root.find_children("*","MeshInstance3D",true,false)[0] as MeshInstance3D
		var mesh := part.mesh.duplicate() as Mesh
		var basis := part.transform.basis
		for i in mesh.get_surface_count():
			var original := mesh.surface_get_material(i) as StandardMaterial3D
			if source in [ROCK,ROCK_B]:
				mesh.surface_set_material(i,WINTER_ROCK)
			elif original and original.albedo_texture:
				var mat := ShaderMaterial.new()
				mat.shader = DEAD_BARK if source == DEAD else RIME
				mat.set_shader_parameter("atlas",original.albedo_texture)
				if source == DEAD:
					mat.set_shader_parameter("bark_normal", DEAD_BARK_NORMAL)
					mat.set_shader_parameter("bark_roughness", DEAD_BARK_ROUGH)
				else:
					mat.set_shader_parameter("snow",.18 if source in [LAMP,FENCE] else .56)
					mat.set_shader_parameter("lamp",source==LAMP)
				mesh.surface_set_material(i,mat)
		var box := Transform3D(basis,Vector3.ZERO)*mesh.get_aabb()
		_models[source] = [mesh,Transform3D(basis,Vector3.DOWN*box.position.y)]
		_batches[mesh] = []
		root.free()
	return _models[source]

func _flush() -> void:
	for mesh: Mesh in _batches:
		if _batches[mesh].is_empty():
			continue
		var batch := MultiMesh.new()
		batch.mesh = mesh
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.instance_count = _batches[mesh].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i,_batches[mesh][i])
		var view := MultiMeshInstance3D.new()
		view.multimesh = batch
		if _trees.values().has(mesh):
			view.lod_bias = .26
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif mesh in [_models[ROCK][0],_models[ROCK_B][0],_models[FENCE][0]]:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint() or GameState.day<1 or (GameState.day == 2 and GameState.day2_story_active):
		return
	var cam := get_viewport().get_camera_3d()
	if not cam or not cam.get_parent().is_in_group("player"):
		return
	var eye := cam.global_position
	var gate := to_global(_point(36))
	var station := 36.+gate.z-eye.z
	var lateral := eye.x-to_global(_point(station)).x
	if not _escaped and absf(station-GAP)<1.4 and lateral>15. and lateral<18.:
		_inside_breach = true
	if _inside_breach and not _escaped and absf(station-GAP)<1.4 and lateral>18.3:
		_escaped = true
		cam.get_parent().show_temp_hint("Где-то за деревьями должен быть храм…",2.9,true)
	if _escaped and not _returned:
		_returned = station < JUNCTION + 4. and lateral < 2.24
		cam.get_parent().set_cemetery_objective("" if _returned else "Найдите дорогу к храму")
	elif _blocked and not _escaped and station>=36.:
		cam.get_parent().set_cemetery_objective("Найдите выход с кладбища")
	if _escaped and not _returned and not _forest_scare and station<28. and station>0. and lateral>6.:
		var ahead := to_global(_point(station-4.,_woodline(station-4.)))
		var target := ahead+Vector3.UP*1.65
		if cam.is_position_in_frustum(target) and get_world_3d().direct_space_state.intersect_ray(
				PhysicsRayQueryParameters3D.create(eye,target,1,[cam.get_parent().get_rid()])).is_empty():
			_forest_scare = true
			_forest_flash(ahead,eye)
	if gate.distance_squared_to(eye)>42.*42.:
		return
	var planes := cam.get_frustum()
	var depth := gate.z-eye.z
	if depth>=23. and absf(eye.x-gate.x)<18.:
		_armed = true
	var guardian := _angels[0]
	if _armed and not _blocked and depth>5. and guardian.hidden_from(planes,gate) and guardian.hidden_from(planes,guardian.global_position):
		guardian.seal(gate)
		_blocked = true
		cam.get_parent().show_temp_hint("За спиной что-то скрежетнуло…", 2.2, true)
	for angel in _angels:
		if angel!=guardian or not _blocked:
			var prior: int = angel.pose
			angel.watch(planes,eye)
			if prior!=angel.pose:
				_first_turn()
	if _blocked and not _warned and depth>0. and eye.distance_to(gate)<8. and cam.is_position_in_frustum(gate+Vector3.UP*2.):
		_warned = true
		cam.get_parent().show_temp_hint("Он загородил ворота… Должен быть другой выход.",5.,true)

func _first_turn() -> void:
	if not _turn_heard:
		_turn_heard = true
		CUES.turn(self)

func _forest_flash(at: Vector3, eye: Vector3) -> void:
	var model := _model(ANGEL)
	var ghost := MeshInstance3D.new()
	ghost.mesh = model[0]
	var face := eye-at
	var yaw := atan2(face.x,face.z)-PI*.5
	# Hide the stone plinth under the snow so the figure seems to stand on the path.
	ghost.transform = Transform3D(Basis(Vector3.UP,yaw).scaled(Vector3.ONE*.82),to_local(at)-Vector3.UP*1.84)*model[1]
	ghost.set_instance_shader_parameter("pose",1.)
	add_child(ghost)
	var light := OmniLight3D.new()
	light.position = to_local(at)+Vector3.UP*2.+Vector3(face.x,0,face.z).normalized()*1.35
	light.omni_range = 4.8
	light.light_color = Color("b1ccff")
	light.light_energy = 3.4
	add_child(light)
	CUES.scare(self,.89)
	var fade := create_tween()
	fade.tween_interval(.24)
	fade.tween_property(light,"light_energy",0.,.21)
	fade.tween_callback(ghost.queue_free)
	fade.tween_callback(light.queue_free)
