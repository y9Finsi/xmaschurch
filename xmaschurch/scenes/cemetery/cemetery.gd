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
const LAMP := preload("res://assets/models/polyhaven_street_lamp_01/street_lamp_01.glb")
const FENCE_DIR := "res://assets/models/molefay_church_fence/"
const FENCE := preload(FENCE_DIR + "iron_rail_tall.glb")
const FENCE_ARCH := preload(FENCE_DIR + "iron_rail_arch.glb")
const FENCE_PLAIN := preload(FENCE_DIR + "iron_rail_plain.glb")
const FENCE_STONE := preload(FENCE_DIR + "low_plinth.glb")
const FENCE_PIER := preload(FENCE_DIR + "masonry_pier.glb")
const FENCE_ENTRY := preload(FENCE_DIR + "masonry_pier_entry.glb")
const FENCE_FINISH := preload("res://assets/shaders/yard_atlas_finish.gdshader")
const FENCE_IRON_TEXTURE := preload("res://assets/textures/finish_library/iron.png")
const FENCE_IRON_NORMAL := preload("res://assets/textures/final_world/rusty_iron_n.png")
const FENCE_STONE_TEXTURE := preload("res://assets/textures/refboard_stone_reset/worn_sandstone_color.png")
const FENCE_STONE_NORMAL := preload("res://assets/textures/refboard_stone_reset/worn_sandstone_gl.png")
const FENCE_STONE_DATA := preload("res://assets/textures/refboard_stone_reset/worn_sandstone_arm.png")
const LAMP_SCALE := .73
const ANGEL := preload(PACK + "angel.glb")
const DEAD_PATH := PACK + "Tree_Dead_01.glb"
const INTERIOR_PATH := "res://scenes/cemetery/cemetery_interior.gd"
# World z=-55 lies 59 m before the graveyard gate and several bends before
# the plots. This fallback covers debug jumps or a very slow disk, never
# adding a temporary blocking wall or delaying any Day 2 story beat.
const APPROACH_GUARD_Z := -55.0
const WINTER_ROCK := preload("res://assets/materials/grounds/winter_rock.tres")
const RIME := preload("rime.gdshader")
const POST_FINISH := preload("post_finish.tres")
const LOCAL_AIR := preload("res://scenes/environment/atmosphere_reset/local_scatter.gd")
const TRAIL := preload("trail_snow.tres")
var _rng := RandomNumberGenerator.new()
var _body := StaticBody3D.new()
var _models := {}
var _trees := {}
var _memorial_materials := {}
var _batches := {}
var _views := {}
var _near_gate_statues: Dictionary[int, StaticBody3D] = {}
var _burial_model_defs: Dictionary = {}
var _interior_ready := false
static var _interior_ticket := false
const CANOPY_CONTACT_CELL := 5.0
var _canopy_floor: MeshInstance3D
var _canopy_anchors: Dictionary = {}
# One local circuit. The hand-held lamps at the story breaches have their own cues.
var _path_sources: Array[Light3D] = []
var _path_energy: Array[float] = []
var _path_haze: Array[MeshInstance3D] = []
var _path_glass: ShaderMaterial
var _path_bulb: ShaderMaterial
var _path_power := 1.0
var _path_target := -1.0
var _path_fade: Tween

func _ready() -> void:
	_rng.seed = 2412
	add_child(_body)
	_terrain()
	_forest()
	_pass()
	var stream_initial_interior := not Engine.is_editor_hint() and GameState.day == 0
	if stream_initial_interior:
		# Keep the real silhouette from the approach; insert these same
		# instances into the original sentinel array when the rest arrives.
		for side in [-1, 1]:
			_near_gate_statues[side] = _make_sentinel(side, 38, ANGEL)
	else:
		_install_interior(true, false)
	_stage_descent()
	_flush()
	_grove_layers()
	_bake_canopy_floor_contact()
	_prepare_day2_breaches()
	if not Engine.is_editor_hint():
		_sync_path_circuit(true)
		GameState.state_changed.connect(_sync_path_circuit)
		GameState.state_changed.connect(_ensure_interior_for_story)
		var story := DAY2_STORY.new()
		story.name = "Day2CemeteryStory"
		story.cemetery = self
		add_child(story)

func _ensure_interior_for_story() -> void:
	# The original Story reads its six statue references during its first
	# _sync(), including when debugging into another period without reloading.
	if GameState.day >= 1 and not _interior_ready:
		_install_interior(true, true)


func _poll_interior() -> void:
	if _interior_ready or SceneHandoff.busy:
		return
	var camera := get_viewport().get_camera_3d()
	# The intro temporarily owns a different camera. Begin in its revealed
	# frames too; alternate-camera states must never starve the request.
	if camera != null and camera.global_position.z <= APPROACH_GUARD_Z:
		_install_interior(true, true)
		return
	if not _interior_ticket:
		var result := ResourceLoader.load_threaded_request(INTERIOR_PATH, "GDScript")
		if result == OK:
			_interior_ticket = true
		else:
			_install_interior(true, true)
		return
	var status := ResourceLoader.load_threaded_get_status(INTERIOR_PATH)
	if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_install_interior(status != ResourceLoader.THREAD_LOAD_LOADED, true)


func _install_interior(allow_blocking: bool, publish_geometry: bool) -> void:
	if _interior_ready:
		return
	var payload: Script
	if _interior_ticket:
		var status := ResourceLoader.load_threaded_get_status(INTERIOR_PATH)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not allow_blocking:
			return
		if status != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			payload = ResourceLoader.load_threaded_get(INTERIOR_PATH) as Script
		_interior_ticket = false
	if payload == null and allow_blocking:
		payload = ResourceLoader.load(INTERIOR_PATH, "GDScript") as Script
	if payload == null:
		push_error("[Cemetery] Authored burial interior could not be loaded.")
		return
	# _stage_descent restores its own RNG state, and canopy layering consumes
	# none of this generator's draws, so the burial layout remains identical.
	_burial_model_defs = payload.get_script_constant_map()
	_burial_ground()
	_burial_model_defs.clear()
	_interior_ready = true
	if publish_geometry:
		_flush()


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
	_canopy_floor = view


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
		# The intact escape bay must match the neighboring perimeter. Keep its
		# visual base within the exact existing collision, not across the breach.
		var crosswise := Basis(Vector3.UP, PI*.5)
		_fence_view(panel, "Iron gate infill", FENCE, Vector3.UP*.28, crosswise, Vector3(1.98,2.1,.14))
		_fence_view(panel, "Stone threshold", FENCE_STONE, Vector3.DOWN*.06, crosswise, Vector3(2.0,.38,.28))
		var marks := Node3D.new()
		marks.name = gate.label
		marks.position = panel.position
		add_child(marks)
		_fence_view(marks, "Torn iron bay", FENCE, Vector3(side*1.72,.04,1.18),
			Basis.from_euler(Vector3(-PI*.49,.19*side,0)), Vector3(1.98,2.1,.14))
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
	_add_canopy_anchor(at, height)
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
		if int(site[5]) < 3:
			_add_canopy_anchor(root, float(site[2]))
	CANOPY.plant(self, "StagedCemeteryGrove", trees, true)


func _add_canopy_anchor(foot: Vector3, height: float) -> void:
	var cell := Vector2i(floori(foot.x / CANOPY_CONTACT_CELL), floori(foot.z / CANOPY_CONTACT_CELL))
	if not _canopy_anchors.has(cell):
		_canopy_anchors[cell] = PackedVector3Array()
	var anchors: PackedVector3Array = _canopy_anchors[cell]
	anchors.append(Vector3(foot.x, clampf(height * .20, 1.35, 3.8), foot.z))
	_canopy_anchors[cell] = anchors


func _bake_canopy_floor_contact() -> void:
	if not is_instance_valid(_canopy_floor) or _canopy_floor.mesh == null:
		return
	var arrays := _canopy_floor.mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	for i in vertices.size():
		var p := vertices[i]
		var cell := Vector2i(floori(p.x / CANOPY_CONTACT_CELL), floori(p.z / CANOPY_CONTACT_CELL))
		var contact := 0.0
		for dx in range(-1, 2):
			for dz in range(-1, 2):
				var key := cell + Vector2i(dx, dz)
				if not _canopy_anchors.has(key):
					continue
				for root: Vector3 in _canopy_anchors[key]:
					var distance := Vector2(p.x - root.x, p.z - root.z).length() / root.y
					contact = maxf(contact, 1.0 - smoothstep(.22, 1.0, distance))
		var tint := colors[i]
		tint.g = tint.r * (1.0 - .27 * contact)
		colors[i] = tint
	arrays[Mesh.ARRAY_COLOR] = colors
	var same_ground := ArrayMesh.new()
	same_ground.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Only replace the render mesh: original collision was created before this bake.
	_canopy_floor.mesh = same_ground
	_canopy_anchors.clear()


func _descent_shoulder(d: float, x: float) -> Vector3:
	# These tight groups are away from the sculpted outer edge, so they need
	# the same bank rise (but not the distant falloff) as the snow vertices.
	var p := _point(d, x)
	var bank := _terrain_bank(d, x)
	p.y += bank * (1.2 + .6 * sin(d * .43 + x * .18))
	return p


func _pass() -> void:
	var iron := BoxMesh.new()
	iron.size = Vector3.ONE
	iron.material = preload("res://assets/materials/finish_library/forged_iron.tres")
	_batches[iron] = []
	for side: float in [-1.,1.]:
		for d in range(GATE,36,2):
			if d>=JUNCTION-3 and d<JUNCTION+3:
				continue
			var a := _point(d,side*2.24)
			var b := _point(d+2,side*2.24)
			_rail(a,b,d,side,d>=GATE+2)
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
				_boundary_bay(_point(d+1,side*18),PI*.5, FENCE)
				_block(_point(d+1,side*18),Vector3(.27,2.45,2.02))
			if d % 4 == 0 and not (d == 60 and side < 0. or d == 46 and side > 0.):
				_fence_piece(FENCE_PIER,_point(d,side*18)-Vector3.UP*.06,Basis.IDENTITY,Vector3(.31,2.48,.31))
		_block(_point(36,side*10),Vector3(16.2,2.45,.28))
		for x in range(3,18,2):
			_boundary_bay(_point(36,side*x),0.,FENCE_ARCH if x < 6 else FENCE)
			if x % 4 == 1:
				_fence_piece(FENCE_PIER,_point(36,side*(x-1))-Vector3.UP*.05,Basis.IDENTITY,Vector3(.36,2.53,.36))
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
		_boundary_bay(_point(70,x),0.,FENCE)
		if x % 4 == 3:
			_fence_piece(FENCE_PIER,_point(70,x+1)-Vector3.UP*.05,Basis.IDENTITY,Vector3(.31,2.47,.31))
		if x%3 == 0:
			var site: Vector3 = edge_rocks[int((x+15)/6.0)]
			_put_rock_on_snow(ROCK,_point(site.y,site.x),1.3*site.z,x)
	for d in [-45,-34,-23,-12,1,10,20,31,49,60,66]:
		var side := 1.0 if d % 2 else -1.0
		# Keep the first turn legible and the grave threshold distinct; the
		# other lanterns mark direction without making a runway of equal pools.
		var focus := 0.94 if d in [-45,-23,10,60] else (0.65 if d in [-34,1,31,49] else 0.79)
		_lamp(_point(d,side * 1.68), focus, -side, d == -45)

# All chosen imported modules are normalized to unit width, height and depth.
# Skew only the rail's span along a bank; vertical pickets stay upright.
func _fence_piece(source: PackedScene, p: Vector3, basis: Basis, size: Vector3) -> void:
	var record := _model(source)
	_batches[record[0]].append(Transform3D(basis.scaled_local(size),p)*record[1])

func _fence_view(parent: Node3D, label: String, source: PackedScene, p: Vector3, basis: Basis, size: Vector3) -> void:
	var record := _model(source)
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = record[0]
	view.transform = Transform3D(basis.scaled_local(size),p)*record[1]
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)

func _boundary_bay(p: Vector3, yaw: float, source: PackedScene) -> void:
	var basis := Basis(Vector3.UP,yaw)
	_fence_piece(FENCE_STONE,p-Vector3.UP*.06,basis,Vector3(2.01,.38,.28))
	_fence_piece(source,p+Vector3.UP*.28,basis,Vector3(1.98,2.10,.14))

func _gateposts(iron: Mesh) -> void:
	for side in [-1.,1.]:
		var p := _point(36,side*1.64)
		_block(p,Vector3(.84,2.5,.82))
		_fence_piece(FENCE_ENTRY,p-Vector3.UP*.05,Basis.IDENTITY,Vector3(.84,2.12,.82))
		# Keep the original thin iron crosses atop the entry columns.
		_batches[iron].append(Transform3D(Basis.from_scale(Vector3(.061,.49,.044)),p+Vector3.UP*2.27))
		_batches[iron].append(Transform3D(Basis.from_scale(Vector3(.312,.054,.045)),p+Vector3.UP*2.36))

func _rail(a: Vector3,b: Vector3,station: int,_side: float,visible_rail := true) -> void:
	var mid := a.lerp(b,.5)
	var along := Vector2(b.x-a.x,b.z-a.z)
	_block(mid-Vector3.UP,Vector3(.22,4.,along.length()+.22),atan2(along.x,along.y))
	if not visible_rail: return
	var tangent := (b-a).normalized()
	var crosswise := Vector3(tangent.z,0.,-tangent.x).normalized()
	var rail_basis := Basis(tangent,Vector3.UP,-crosswise)
	# Four short arcs at the bends and threshold echo the taller graveyard
	# entrance. In the straight descent the simpler low iron keeps the view
	# open. Stone uprights every four metres reinforce the retaining edge.
	var arch := station in [-40,-38,-26,-24,24,26,32,34]
	var taller := 1.16 if arch else 1.03
	_fence_piece(FENCE_ARCH if arch else FENCE_PLAIN,mid+Vector3.UP*.17,rail_basis,Vector3(a.distance_to(b)+.01,taller-.17,.13))
	_fence_piece(FENCE_STONE,mid-Vector3.UP*.08,rail_basis,Vector3(a.distance_to(b)+.025,.27,.25))
	if station % 4 == 0 or station in [-6,34]:
		_fence_piece(FENCE_PIER,a-Vector3.UP*.08,Basis.IDENTITY,Vector3(.29,taller+.17,.30))
	if station == 34:
		_fence_piece(FENCE_PIER,b-Vector3.UP*.08,Basis.IDENTITY,Vector3(.29,taller+.17,.30))

func _lamp(p: Vector3, focus: float, inward: float, contact: bool) -> void:
	_put(LAMP,p,LAMP_SCALE)
	_block(p,Vector3(.25,2.5,.25))
	# The hood stops uplight. The source sits under its lip, clear of the
	# batched iron housing, so the near snow and rail can receive a soft shadow.
	var light := SpotLight3D.new()
	# The cast-iron Poly Haven original (pre-scale) has its actual pane at
	# x/z ±.174 m and bulb y=3.227–3.302m. Match the outside pane after scale.
	light.position = p + Vector3(inward*.185,3.264,0.)*LAMP_SCALE
	light.basis = Basis.looking_at(Vector3(inward*.30,-1.,0.), Vector3.FORWARD)
	light.light_color = Color("ffd5a0")
	var pool_energy := 2.24 * focus
	light.light_energy = pool_energy * _path_power
	light.light_volumetric_fog_energy = .42
	light.light_size = .08
	light.light_specular = .23
	light.spot_range = 6.45
	light.spot_angle = 65.
	light.spot_angle_attenuation = .91
	light.spot_attenuation = 1.19
	light.shadow_enabled = contact
	light.shadow_bias = .047
	light.shadow_blur = 1.65
	light.distance_fade_enabled = true
	light.distance_fade_begin = 25.
	light.distance_fade_shadow = 12.
	light.distance_fade_length = 7.
	add_child(light)
	_path_sources.append(light)
	_path_energy.append(pool_energy)
	light.visible = _path_power > .001
	if contact or focus > .72:
		var mist := LOCAL_AIR.install(self, &"PathLampAir", light.position-Vector3.UP*.075,
			light.position-light.basis.z*2.48, Vector2(.09,.10),Vector2(.69,.64),
			Color(.87,.75,.59),.123*focus,.095,Vector2(15.,28.))
		_path_haze.append(mist)
		mist.set_instance_shader_parameter(&"strength",_path_power)
		mist.visible = light.visible


func _sync_path_circuit(instant := false) -> void:
	# Day 0 opens on the authored night. Do not touch the chase beacons,
	# angel reveal or a story-owned candle when switching the outdoor lamps.
	var target: float = 1.0 if GameState.day == 0 else [0.0, .66, 1.0][GameState.phase]
	if is_equal_approx(target, _path_target):
		return
	_path_target = target
	if _path_fade:
		_path_fade.kill()
	if instant:
		_set_path_power(target)
	else:
		_path_fade = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		_path_fade.tween_method(_set_path_power, _path_power, target, 4.0)


func _set_path_power(power: float) -> void:
	_path_power = power
	var on := power > .001
	for i in _path_sources.size():
		_path_sources[i].light_energy = power * _path_energy[i]
		_path_sources[i].visible = on
	for mist in _path_haze:
		mist.set_instance_shader_parameter(&"strength", power)
		mist.visible = on
	if _path_glass:
		_path_glass.set_shader_parameter(&"power", power)
	if _path_bulb:
		_path_bulb.set_shader_parameter(&"power", power)

func _make_sentinel(side: int, station: int, source: PackedScene) -> StaticBody3D:
	var model := _model(source)
	var angel := SENTINEL.new()
	angel.name = "Ангел %d %d" % [side, station]
	angel.position = _point(station, side * (2.96 if station == 38 else 4.1))
	angel.setup(model[0], model[1], -side * .53)
	add_child(angel)
	return angel


func _burial_ground() -> void:
	for side in [-1,1]:
		for d in [38,52,63]:
			var angel: StaticBody3D = _near_gate_statues.get(side) if d == 38 else null
			if angel == null:
				var source: PackedScene = _burial_model_defs.BROKEN if d == 52 and side > 0 else ANGEL
				angel = _make_sentinel(side, d, source)
			_angels.append(angel)
		for d in [41,49,58,67]:
			var tree := _point(d,side*_rng.randf_range(14,16))
			_put(_burial_model_defs.DEAD,tree,_rng.randf_range(1.4,2.1),d)
			_block(tree,Vector3(.46,2,.46))
		for d in [43,54,65]:
			for x in [11.1,12.9]:
				var height := _rng.randf_range(.8,1.3)
				var yaw := _rng.randf_range(-.28,.28)
				var marker: PackedScene = [_burial_model_defs.MARKER_ROUND,_burial_model_defs.MARKER_CROSS,_burial_model_defs.MARKER_WORN][posmod(d + int(x) + side*2,3)]
				# Stagger silhouettes rather than one identical cross per slot.
				# The memorial position, original collision, viewing lane and
				# story angel remain exactly fixed.
				_fence_piece(marker,_point(d,side*x)-Vector3.UP*.025,Basis(Vector3.UP,yaw*.65),Vector3(.48,height*.84,.24))
				_block(_point(d,side*x),Vector3(.44,1,.25))
		for d in [41,53,62]:
			var row: Node3D = _burial_model_defs.MEMORIALS.new()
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
		_put(_burial_model_defs.CRYPT,p,size)
		_block(p,Vector3(2,2.9,2.49)*size)
	_put(_burial_model_defs.SPADE,_point(47,4.5))
	_near_gate_statues.clear()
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
	var family_votives := _point(49.6,-8.2)
	for pos in [_point(GAP-1.26,17.32),family_votives,_point(63.3,.95),_point(64.,-10.45),_point(64.,11.52),_point(37.,-2.56)]:
		for i in 3:
			var base: Vector3 = pos+Vector3(.19*i,.09,.18*sin(i*2.4))
			_batches[glass].append(Transform3D(Basis.IDENTITY,base))
			_batches[rim].append(Transform3D(Basis.IDENTITY,base+Vector3.UP*.08))
			var flame_at := base+Vector3.UP*.111
			_batches[wick].append(Transform3D(Basis.IDENTITY,flame_at))
			if i == 1 and pos == family_votives:
				# One small pool at the central wick. Descent lanterns still own
				# the path; nothing follows the camera or spotlights the angel.
				var pool := OmniLight3D.new()
				pool.name = "FamilyVotiveWick"
				pool.position = flame_at
				pool.light_color = Color("ffc083")
				pool.light_energy = .41
				pool.omni_range = 1.26
				pool.omni_attenuation = 1.30
				pool.light_size = .035
				pool.light_specular = .20
				pool.light_volumetric_fog_energy = .08
				pool.distance_fade_enabled = true
				pool.distance_fade_begin = 8.0
				pool.distance_fade_length = 4.0
				add_child(pool)
	var watcher: Node3D = _burial_model_defs.WATCHER.new()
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
			elif source == LAMP:
				var finish := POST_FINISH.duplicate() as ShaderMaterial
				var role := 1 if original and "glass" in original.resource_name.to_lower() else (2 if original and "bulb" in original.resource_name.to_lower() else 0)
				finish.set_shader_parameter(&"surface_role",role)
				finish.set_shader_parameter(&"power", _path_power)
				if role == 1: _path_glass = finish
				if role == 2: _path_bulb = finish
				mesh.surface_set_material(i, finish)
			elif source in [FENCE,FENCE_ARCH,FENCE_PLAIN,FENCE_STONE,FENCE_PIER,FENCE_ENTRY] and original and original.albedo_texture:
				var is_metal := source in [FENCE,FENCE_ARCH,FENCE_PLAIN]
				var finish := ShaderMaterial.new()
				finish.shader = FENCE_FINISH
				finish.set_shader_parameter(&"source_atlas",original.albedo_texture)
				finish.set_shader_parameter(&"is_iron",is_metal)
				finish.set_shader_parameter(&"tint",Color("999b9b") if is_metal else Color("bcb8b5"))
				finish.set_shader_parameter(&"registered_color",FENCE_IRON_TEXTURE if is_metal else FENCE_STONE_TEXTURE)
				finish.set_shader_parameter(&"registered_data",FENCE_STONE_DATA)
				finish.set_shader_parameter(&"registered_grain",.38 if is_metal else .76)
				finish.set_shader_parameter(&"packed_g_roughness",not is_metal)
				finish.set_shader_parameter(&"relief_map",FENCE_IRON_NORMAL if is_metal else FENCE_STONE_NORMAL)
				finish.set_shader_parameter(&"relief_strength",.19 if is_metal else .35)
				finish.set_shader_parameter(&"metric_grain",2.7 if is_metal else .5)
				finish.set_shader_parameter(&"finish_roughness",.88 if is_metal else .94)
				finish.set_shader_parameter(&"metallic_amount",.15 if is_metal else .0)
				finish.set_shader_parameter(&"frost_amount",.07 if is_metal else .16)
				finish.set_shader_parameter(&"sky_bounce",.04)
				finish.set_shader_parameter(&"near_physical_finish",true)
				mesh.surface_set_material(i, finish)
			elif original and original.albedo_texture:
				var mat := ShaderMaterial.new()
				mat.shader = _burial_model_defs.DEAD_BARK if source.resource_path == DEAD_PATH else RIME
				mat.set_shader_parameter("atlas",original.albedo_texture)
				if source.resource_path == DEAD_PATH:
					mat.set_shader_parameter("bark_normal", _burial_model_defs.DEAD_BARK_NORMAL)
					mat.set_shader_parameter("bark_roughness", _burial_model_defs.DEAD_BARK_ROUGH)
				else:
					mat.set_shader_parameter("snow",.56)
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
		var resident: MultiMeshInstance3D = _views.get(mesh)
		if resident and resident.multimesh.instance_count == _batches[mesh].size():
			continue
		var batch := MultiMesh.new()
		batch.mesh = mesh
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.instance_count = _batches[mesh].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i,_batches[mesh][i])
		if resident:
			resident.multimesh = batch
			continue
		var view := MultiMeshInstance3D.new()
		view.multimesh = batch
		_views[mesh] = view
		if _trees.values().has(mesh):
			view.set_instance_shader_parameter(&"forest_contact_strength", 0.88)
			view.lod_bias = .26
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif mesh in [_models[ROCK][0],_models[ROCK_B][0],_models[FENCE][0],_models[FENCE_ARCH][0],_models[FENCE_PLAIN][0],_models[FENCE_STONE][0],_models[FENCE_PIER][0],_models[FENCE_ENTRY][0]]:
			view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(view)

func _process(_delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_poll_interior()
	if not _interior_ready or GameState.day<1 or (GameState.day == 2 and GameState.day2_story_active):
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
