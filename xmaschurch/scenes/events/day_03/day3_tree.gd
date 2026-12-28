extends Node3D
## Day 3 Christmas tree decorating job:
## 1) Place 6 glass ornaments onto clearly marked branch hooks around the spruce.
## 2) Pick up the garland reel and snap 3 lit garland tiers (bottom -> middle -> top) with no fragile drop resets.

const P := preload("res://scenes/events/day_03/day3_props.gd")
const Target := preload("res://scenes/events/day_03/day3_target.gd")
const FIR := preload("res://scenes/props/spruce_a.tscn")
const TINK := preload("res://assets/audio/foley_b/pendant_impact.ogg")
const WOOD := preload("res://assets/audio/foley_b/stool_move.ogg")
const CLICK := preload("res://assets/audio/story_a/candle_match.wav")
const COLORS := ["a33033", "a7833d", "315968", "67425c", "b75338", "6b8154"]
const BOX := Vector3(1.06, 0.28, 0.90)
const SPANS := 3

var record: Dictionary
var story: Node
var points: Array[Vector3] = []
var targets: Array[StaticBody3D] = []
var pegs: Array[Node3D] = []
var attached: Array[Node3D] = []
var in_box: Array[Node3D] = []
var holders: Array[Vector3] = []
var clip_beacons: Array[MeshInstance3D] = []
var wires: Array[Node3D] = []
var lanterns: Array[StandardMaterial3D] = []
var _held: Node3D
var _loose_segments: Array[MeshInstance3D] = []
var _light: OmniLight3D
var _hot_hook := -1
var _hooks: Array[MeshInstance3D] = []
var _hook_targets: Array[Node3D] = []
var _aimed_brass: StandardMaterial3D
var _beacon_mat: StandardMaterial3D
var _hint: StandardMaterial3D
var _wood: StandardMaterial3D
var _green: StandardMaterial3D
var _reel_mesh: MeshInstance3D
var carried := -1
var wiring := false
var _presenting := false
var _finish_scheduled := false


static func ornament(id: int) -> Node3D:
	var base := Node3D.new()
	base.name = "Keepsake%d" % id
	var glass := P.paint(Color(COLORS[id % COLORS.size()]), 0.23, 0.37)
	var gild := P.paint(Color("beab70"), 0.39, 0.46)
	var radius := 0.062 if id % 3 != 1 else 0.052
	var height := 0.122 if id % 3 != 1 else 0.158
	P.ball(base, "BlownGlass", Vector3.DOWN * 0.066, radius, height, glass)
	for side in [-1, 1]:
		var arc := TorusMesh.new()
		arc.inner_radius = radius * 0.926
		arc.outer_radius = radius * 0.983
		arc.rings = 18
		arc.ring_segments = 6
		P.mesh(base, "GiltBand", arc, Vector3(0, -0.066 + side * height * 0.122, 0), gild)
	P.cyl(base, "Crimp", Vector3(0, 0.006, 0), 0.019, 0.022, gild)
	P.rod(base, "Hanger", Vector3(0, 0.018, 0), Vector3(0.005, 0.062, 0), 0.003, gild)
	return base


# Safe helpers so int/String dictionary keys after save/load never softlock the tree.
func _has_toy(branch_i: int) -> bool:
	return record.toys.has(branch_i) or record.toys.has(str(branch_i))


func _get_toy(branch_i: int) -> int:
	if record.toys.has(branch_i):
		return int(record.toys[branch_i])
	return int(record.toys.get(str(branch_i), -1))


func _set_toy(branch_i: int, toy_id: int) -> void:
	record.toys.erase(str(branch_i))
	record.toys[branch_i] = toy_id


func _erase_toy(branch_i: int) -> void:
	record.toys.erase(branch_i)
	record.toys.erase(str(branch_i))


func _placed_values() -> Array[int]:
	var out: Array[int] = []
	for v in record.toys.values():
		out.append(int(v))
	return out


func _placed_count() -> int:
	return record.toys.size()


func _wire_count() -> int:
	return clampi(int(record.get("wire", 0)), 0, SPANS)


func setup(owner_story: Node, state: Dictionary) -> void:
	story = owner_story
	record = state
	if not record.has("toys") or not (record.toys is Dictionary):
		record.toys = {}
	if not record.has("wire"):
		record.wire = 0

	_wood = P.paint(Color("765030"))
	_green = P.paint(Color("2e4430"), 0.88)
	_hint = P.paint(Color("c9ab67"), 0.42, 0.16)
	_hint.emission_enabled = true
	_hint.emission = Color("a6843f")
	_hint.emission_energy_multiplier = 0.25

	_aimed_brass = P.paint(Color("f0c97e"), 0.35, 0.22)
	_aimed_brass.emission_enabled = true
	_aimed_brass.emission = Color("e0a848")
	_aimed_brass.emission_energy_multiplier = 0.72

	_beacon_mat = P.paint(Color("ffd98a"), 0.25, 0.15)
	_beacon_mat.emission_enabled = true
	_beacon_mat.emission = Color("ffb84a")
	_beacon_mat.emission_energy_multiplier = 1.45

	var fir := FIR.instantiate() as Node3D
	fir.name = "DeliveredSpruce"
	fir.scale = Vector3(0.244, 0.186, 0.244)
	fir.position.y = 0.075
	add_child(fir)

	var trunk := StaticBody3D.new()
	trunk.name = "SolidTrunk"
	trunk.collision_layer = 1
	trunk.collision_mask = 0
	add_child(trunk)
	var collider := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.height = 2.26
	cylinder.radius = 0.21
	collider.shape = cylinder
	trunk.add_child(collider)
	collider.position.y = 1.13

	P.box(self, "CrossFoot1", Vector3(0, 0.054, 0), Vector3(0.97, 0.095, 0.14), _wood)
	var stand2 := P.box(self, "CrossFoot2", Vector3(0, 0.075, 0), Vector3(0.96, 0.10, 0.13), _wood)
	stand2.rotation.y = PI * 0.5
	P.cyl(self, "WaterPot", Vector3(0, 0.146, 0), 0.175, 0.23, P.paint(Color("47524b"), 0.64, 0.29))

	var wet := P.paint(Color(0.26, 0.29, 0.27, 0.48), 0.15)
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var pool := P.ball(self, "MeltWater", Vector3(-0.24, 0.018, 0.19), 0.37, 0.012, wet)
	pool.scale.z = 0.56
	for k in 17:
		var a := k * 2.399
		var pp := Vector3(cos(a) * (0.25 + 0.019 * k), 0.023, sin(a) * (0.28 + 0.018 * k))
		P.rod(self, "Needle", pp, pp + Vector3(0.03 * cos(a + 0.6), 0.002, 0.034 * sin(a + 0.6)), 0.003, _green)

	# Opened cardboard ornament tray.
	var kraft := P.paint(Color("9d7951"), 0.96)
	P.box(self, "CardboardBottom", BOX - Vector3.UP * 0.20, Vector3(0.62, 0.032, 0.45), kraft)
	for side in [-1, 1]:
		P.box(self, "CartonWall", BOX + Vector3(side * 0.30, -0.12, 0), Vector3(0.018, 0.19, 0.45), kraft)
		P.box(self, "CartonEnd", BOX + Vector3(0, -0.12, side * 0.215), Vector3(0.60, 0.19, 0.019), kraft)
		var flap := P.box(self, "OpenFlap", BOX + Vector3(side * 0.375, -0.024, 0), Vector3(0.16, 0.012, 0.42), kraft)
		flap.rotation.z = side * -0.31

	# 6 ornament hooks arranged comfortably around the spruce branches.
	for i in 6:
		var angle := TAU * i / 6.0 + 0.24
		var radius: float = [0.68, 0.60, 0.66, 0.54, 0.64, 0.48][i]
		var height_y: float = [0.88, 1.32, 1.04, 1.50, 0.96, 1.62][i]
		var pt := Vector3(sin(angle) * radius, height_y, cos(angle) * radius)
		points.append(pt)
		var hook_ring := TorusMesh.new()
		hook_ring.inner_radius = 0.022
		hook_ring.outer_radius = 0.036
		hook_ring.rings = 14
		hook_ring.ring_segments = 6
		var peg := P.mesh(self, "BranchHook%d" % i, hook_ring, pt, _hint)
		peg.rotation.x = PI * 0.5
		pegs.append(peg)
		attached.append(null)
		var b := ornament(i)
		add_child(b)
		b.position = BOX + Vector3((i % 3 - 1) * 0.16, -0.111, (floori(i / 3.0) - 0.5) * 0.16)
		in_box.append(b)
		var branch := Target.attach(self, "Branch%d" % i, pt, Vector3(0.44, 0.46, 0.44), _branch_text.bind(i), _branch.bind(i))
		_register_hook(branch, peg)
		targets.append(branch)

	targets.append(Target.attach(self, "ToyCarton", BOX, Vector3(0.72, 0.52, 0.56), _carton_text, _carton))

	# Reworked garland: 3 clear snap anchors (bottom, middle, top tiers).
	# Picking up the reel lets the player snap tier 1 -> 2 -> 3 with generous reach and immediate glow.
	for j in SPANS:
		var a := 0.55 + TAU * j / float(SPANS)
		var r := 0.80 - 0.11 * j
		var y := 0.72 + j * 0.34
		var pt := Vector3(cos(a) * r, y, sin(a) * r)
		holders.append(pt)
		var eye := TorusMesh.new()
		eye.inner_radius = 0.032
		eye.outer_radius = 0.052
		eye.rings = 16
		eye.ring_segments = 6
		var beacon := P.mesh(self, "GarlandAnchor%d" % j, eye, pt, _beacon_mat)
		beacon.rotation.x = PI * 0.5
		beacon.rotation.y = -a
		clip_beacons.append(beacon)
		var clip := Target.attach(self, "GarlandTier%d" % j, pt, Vector3(0.48, 0.48, 0.48), _wire_text.bind(j), _wire_clip.bind(j))
		_register_hook(clip, beacon)
		targets.append(clip)

	_reel_mesh = P.cyl(self, "CardboardReel", BOX + Vector3(-0.56, -0.12, 0.04), 0.12, 0.14, _green)
	targets.append(Target.attach(self, "WireReel", BOX + Vector3(-0.56, -0.08, 0.04), Vector3(0.50, 0.50, 0.50), _reel_text, _reel))

	_light = OmniLight3D.new()
	_light.name = "GarlandWarmBounce"
	_light.light_color = Color("ffb878")
	_light.omni_range = 4.8
	_light.light_energy = 0.0
	add_child(_light)
	_light.position = Vector3.UP * 1.35

	for j in SPANS:
		_build_span(j)

	# Build a readable 3D segmented cord from the last anchor to the player's hand.
	for s in 10:
		var seg := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.009
		cyl.bottom_radius = 0.009
		cyl.height = 1.0
		cyl.radial_segments = 6
		cyl.material = _green
		seg.mesh = cyl
		seg.visible = false
		add_child(seg)
		_loose_segments.append(seg)

	story.player.hand_occupancy_changed.connect(_on_hand_occupancy_changed)
	refresh()


func _register_hook(target: Node3D, ring: MeshInstance3D) -> void:
	target.set_meta(&"fir_hook", _hooks.size())
	_hooks.append(ring)
	_hook_targets.append(target)
	target.within_reach = func():
		return is_instance_valid(story) and is_instance_valid(story.player) and reachable_from(target, story.player.global_position)


func reachable_from(target: Node3D, feet: Vector3) -> bool:
	if not target.has_meta(&"fir_hook"):
		return true
	# Generous reach around the tree so walls/pews or slight camera angles never block decorating.
	return target.global_position.distance_to(feet + Vector3.UP * 1.35) <= 2.65


func _focus_hook() -> void:
	var requested := -1
	if is_open() and is_instance_valid(story.player) and (carried >= 0 or wiring):
		var hit: Variant = story.player.raycast.get_collider()
		if is_instance_valid(hit) and hit is Node3D and hit.get_parent() == self and hit.has_meta(&"fir_hook") and not hit.get_prompt().is_empty():
			requested = hit.get_meta(&"fir_hook")
	if _hot_hook == requested:
		return
	if _hot_hook >= 0 and _hot_hook < _hooks.size():
		_hooks[_hot_hook].material_override = _beacon_mat if _hot_hook >= 6 else _hint
		_hooks[_hot_hook].scale = Vector3.ONE
	_hot_hook = requested
	if _hot_hook >= 0 and _hot_hook < _hooks.size():
		_hooks[_hot_hook].material_override = _aimed_brass
		_hooks[_hot_hook].scale = Vector3.ONE * 1.28


func is_open() -> bool:
	return is_instance_valid(story) and story.jobs_open() and not bool(record.get("tree_done", false))


func _carton_text() -> String:
	if not is_open() or wiring or not story.player.hands_available(self):
		return ""
	if carried >= 0:
		return "[E] Вернуть игрушку в коробку"
	return "[E] Взять игрушку (%d/6)" % _placed_count() if _placed_count() < 6 else ""


func _carton() -> void:
	if _carton_text().is_empty():
		return
	if carried >= 0:
		_set_hand(-1)
	else:
		var used := _placed_values()
		for id in 6:
			if id not in used:
				_set_hand(id)
				break
	P.sound(self, WOOD, to_global(BOX), -26.0, 1.28)
	refresh()


func _branch_text(i: int) -> String:
	if not is_open() or wiring or not story.player.hands_available(self):
		return ""
	if _has_toy(i):
		return "[E] Снять игрушку" if carried < 0 else ""
	return "[E] Повесить игрушку" if carried >= 0 else ""


func _branch(i: int) -> void:
	if _branch_text(i).is_empty():
		return
	if _has_toy(i):
		if carried >= 0:
			return
		var toy := _get_toy(i)
		_erase_toy(i)
		_set_hand(toy)
	elif carried >= 0:
		_set_toy(i, carried)
		_set_hand(-1)
	P.sound(self, TINK, to_global(points[i]), -18.0, 1.10 + 0.035 * i)
	refresh()
	if is_instance_valid(attached[i]):
		attached[i].rotation.z = -0.22
		var swing := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		for angle in [0.14, -0.09, 0.048, -0.016, 0.0]:
			swing.tween_property(attached[i], "rotation:z", angle, 0.22)
	_progress()


func _set_hand(id: int) -> void:
	var player: Node = story.player
	if id >= 0 and not player.claim_scripted_hands(self):
		return
	carried = id
	_clear_held_model()
	if id >= 0:
		_held = ornament(id)
		player.hand_slot.add_child(_held)
		_held.position = Vector3(-0.035, 0.025, -0.10)
	else:
		player.release_scripted_hands(self)


func _clear_held_model() -> void:
	if is_instance_valid(_held):
		_held.hide()
		_held.queue_free()
	_held = null


func _exit_tree() -> void:
	_clear_held_model()
	if is_instance_valid(story) and is_instance_valid(story.player):
		story.player.release_scripted_hands(self)


func _reel_text() -> String:
	if not is_open() or _placed_count() < 6 or carried >= 0 or not story.player.hands_available(self) or _wire_count() >= SPANS:
		return ""
	return "[E] Положить гирлянду" if wiring else "[E] Взять гирлянду"


func _reel() -> void:
	if _reel_text().is_empty():
		return
	if wiring:
		story.player.release_scripted_hands(self)
	elif not story.player.claim_scripted_hands(self):
		return
	wiring = not wiring
	P.sound(self, CLICK, to_global(BOX + Vector3(-0.56, -0.08, 0.04)), -20.0, 1.05)
	refresh()


func _wire_text(j: int) -> String:
	if not is_open() or not wiring or j != _wire_count():
		return ""
	return "[E] Закрепить гирлянду (%d/%d)" % [j + 1, SPANS]


func _wire_clip(j: int) -> void:
	if j != _wire_count() or not wiring:
		return
	record.wire = j + 1
	P.sound(self, CLICK, to_global(holders[j]), -18.0, 1.08 + j * 0.08)
	_light_span(j)
	if record.wire >= SPANS:
		wiring = false
		story.player.release_scripted_hands(self)
		record.tree_done = true
		_presenting = true
		_illuminate()
	refresh()
	_progress()


func _progress() -> void:
	if bool(record.get("tree_done", false)):
		if _finish_scheduled:
			return
		_finish_scheduled = true
		await get_tree().create_timer(1.2, false).timeout
		_presenting = false
		if is_instance_valid(story):
			story.finish_job("decorate_tree")
	else:
		GameState.report_task_progress("decorate_tree", (_placed_count() + _wire_count()) / 9.0)


func _curve(j: int, t: float) -> Vector3:
	# Full visible garland wrap around tier j (bottom, middle, top).
	var a0 := 0.55 + TAU * j / float(SPANS)
	var a := a0 + TAU * 0.92 * t
	var radius := (0.80 - 0.11 * j) - 0.04 * t
	var y := 0.72 + j * 0.34 + 0.14 * t - sin(PI * t * 2.0) * 0.055
	return Vector3(cos(a) * radius, y, sin(a) * radius)


func _build_span(j: int) -> void:
	var s := Node3D.new()
	s.name = "WiredSpan%d" % j
	add_child(s)
	wires.append(s)
	for k in 18:
		P.rod(s, "Flex", _curve(j, k / 18.0), _curve(j, (k + 1) / 18.0), 0.011, _green)
	for k in 8:
		var pt := _curve(j, (k + 0.5) / 8.0)
		var lightmat := P.paint(Color(["e8b468", "cf5a50", "e6d58a", "d48c58"][(j * 2 + k) % 4]), 0.24, 0.20)
		lanterns.append(lightmat)
		P.ball(s, "GlassBulb", pt - Vector3.UP * 0.028, 0.028, 0.072, lightmat)


func _light_span(j: int) -> void:
	var per := 8
	for k in per:
		var idx := j * per + k
		if idx < lanterns.size():
			var mat := lanterns[idx]
			mat.emission_enabled = true
			mat.emission = mat.albedo_color
			mat.emission_energy_multiplier = 1.65
	_light.light_energy = maxf(_light.light_energy, 0.28 + 0.24 * (j + 1))


func _illuminate() -> void:
	var tw := create_tween()
	for mat in lanterns:
		tw.tween_callback(func():
			mat.emission_enabled = true
			mat.emission = mat.albedo_color
			mat.emission_energy_multiplier = 1.95
		)
		tw.tween_interval(0.03)
	tw.parallel().tween_property(_light, "light_energy", 1.05, 0.65)


func refresh() -> void:
	var used := _placed_values()
	for i in 6:
		in_box[i].visible = (i != carried) and (i not in used)
		if _has_toy(i) and not is_instance_valid(attached[i]):
			var o := ornament(_get_toy(i))
			add_child(o)
			o.position = points[i] - Vector3.UP * 0.055
			attached[i] = o
		elif not _has_toy(i) and is_instance_valid(attached[i]):
			attached[i].queue_free()
			attached[i] = null
		pegs[i].visible = (carried >= 0) and not _has_toy(i)

	var done_wires := _wire_count()
	for j in SPANS:
		wires[j].visible = done_wires > j
		clip_beacons[j].visible = wiring and j == done_wires
		if done_wires > j:
			_light_span(j)

	if is_instance_valid(_reel_mesh):
		_reel_mesh.material_override = _beacon_mat if (is_open() and _placed_count() >= 6 and not wiring and done_wires < SPANS) else _green

	if bool(record.get("tree_done", false)) and not _presenting:
		_light.light_energy = 1.05
		for mat in lanterns:
			mat.emission_enabled = true
			mat.emission = mat.albedo_color
			mat.emission_energy_multiplier = 1.95
	_sync_hand_targets()


func _on_hand_occupancy_changed() -> void:
	_sync_hand_targets.call_deferred()


func _sync_hand_targets() -> void:
	for target in targets:
		if is_instance_valid(target):
			target.sync()


func _process(delta: float) -> void:
	_focus_hook()
	# Gentle pulse on the active garland snap ring so the player sees it instantly.
	var done_wires := _wire_count()
	if wiring and done_wires < clip_beacons.size():
		var pulse := 1.0 + 0.16 * sin(Time.get_ticks_msec() * 0.006)
		clip_beacons[done_wires].scale = Vector3.ONE * pulse
		clip_beacons[done_wires].rotation.z += delta * 0.8

	if not wiring or not is_instance_valid(story) or not is_instance_valid(story.player):
		for seg in _loose_segments:
			seg.hide()
		return

	var start: Vector3 = holders[clampi(done_wires - 1, 0, SPANS - 1)] if done_wires > 0 else (BOX + Vector3(-0.56, -0.06, 0.04))
	var end := to_local(story.player.hand_slot.global_position)
	_update_loose_cord(start, end)


func _update_loose_cord(start: Vector3, end: Vector3) -> void:
	# One continuous cord, attached to its reel / last anchor and the player's hand.
	var v0 := Vector2(start.x, start.z)
	var v1 := Vector2(end.x, end.z)
	var delta_angle := angle_difference(v0.angle(), v1.angle())
	var radius0 := v0.length()
	var radius1 := v1.length()
	var clearance := smoothstep(PI * 0.25, PI * 0.35, absf(delta_angle))
	var a := start
	for i in _loose_segments.size():
		var t := float(i + 1) / float(_loose_segments.size())
		var b := end
		if i + 1 < _loose_segments.size():
			var sag := sin(PI * t)
			b = start.lerp(end, t) - Vector3.UP * sag * 0.16
			if clearance > 0.0:
				# Apply the branch clearance in the span, never push its endpoints out.
				var radius := lerpf(radius0, radius1, t)
				var arc := Vector2.from_angle(v0.angle() + delta_angle * t) * lerpf(radius, maxf(0.84, radius), sag)
				var xz := Vector2(b.x, b.z).lerp(arc, clearance)
				b.x = xz.x
				b.z = xz.y
		_fit_cord_segment(_loose_segments[i], a, b)
		a = b


static func _fit_cord_segment(seg: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var diff := b - a
	var length := diff.length()
	if length < 0.001:
		seg.hide()
		return
	var up := diff / length
	var ref := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x_axis := up.cross(ref).normalized()
	var z_axis := x_axis.cross(up).normalized()
	# Unit-height cylinder: scaling its Y axis in the basis preserves both endpoints.
	seg.transform = Transform3D(Basis(x_axis, diff, z_axis), (a + b) * 0.5)
	seg.show()
