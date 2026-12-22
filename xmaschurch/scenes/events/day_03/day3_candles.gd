extends Node3D
## Day 3 candle extinguishing registry.
## Covers only the 7 real, reachable candle stations in the church:
##   - Analoy candle ("Свеча на аналое")
##   - Two votive table candles ("Свеча слева", "Свеча справа")
##   - Two entry stands ("Свеча у входа слева", "Свеча у входа справа")
##   - Two tall chancel candelabras ("Канделябр слева", "Канделябр справа")
## No floating snuffer poles and no Night3Finale pillar candles are spawned
## during Day 3. Overhead crowns dim automatically once all 7 stations are out.

const P := preload("res://scenes/events/day_03/day3_props.gd")
const Target := preload("res://scenes/events/day_03/day3_target.gd")
const MATCH := preload("res://assets/audio/story_a/candle_match.wav")
const BREATH := preload("res://assets/audio/story_a/intro_breath.ogg")

const SNUFF_HOLD := 0.45
const REACH_DISTANCE := 2.9

var d: Node
var r: Dictionary
var groups: Dictionary = {}
var targets: Array[StaticBody3D] = []

var _wick_mat: StandardMaterial3D
var _drifting: Array[Node3D] = []
var _rests: Array[float] = []
var _phase := 0.0
var _captured: Dictionary = {}
var _layers: Dictionary = {}
var _crown_flames: Array[Node3D] = []
var _crown_lights: Array[Light3D] = []


func _remember(node: Node3D) -> void:
	if node and not _captured.has(node):
		_captured[node] = node.visible


func setup(story: Node, state: Dictionary) -> void:
	d = story
	r = state
	if not r.has("out") or not (r.out is Array):
		r.out = []

	var furn := d.world.get_node("Храм/Мебель") as Node3D
	_wick_mat = P.paint(Color("f6ab60"), 0.73, 0.0, 1.35)

	# 1. Native individual candles (analoy + votive table).
	for name_: String in ["Свеча на аналое", "Свеча слева", "Свеча справа"]:
		var candle = furn.find_child(name_, true, false)
		if not candle:
			continue
		var flame := candle.get_node_or_null("Flame") as Node3D
		var light := candle.get_node_or_null("Light") as Light3D
		if not flame or not light:
			continue
		var pos: Vector3 = flame.global_position
		_layers[candle] = candle.collision_layer
		var target_pos := Vector3(pos.x, pos.y - 0.08, pos.z)
		_register(name_, pos, target_pos, Vector3(0.46, 0.56, 0.46), [flame], [light], candle)

	# 2. Entry stands and chancel candelabras — target sits directly on the actual candles,
	#    with no floating snuffer props in front of the stands.
	var intro := d.world.get_node_or_null("Дни/День 0/Вступление/Flames") as Node3D
	for i in 4:
		var name_: String = ["Свеча у входа слева", "Свеча у входа справа", "Канделябр слева", "Канделябр справа"][i]
		var host := furn.get_node_or_null(name_) as Node3D
		if not host or not intro:
			continue
		var markers := intro.get_node("Columns" if i < 2 else "Side").get_children()
		var positions: Array[Vector3] = []
		for marker: Node3D in markers:
			if signf(marker.global_position.x) == signf(host.global_position.x):
				positions.append(marker.global_position)
		if positions.is_empty():
			continue
		var pos := Vector3.ZERO
		var flames: Array = []
		for where: Vector3 in positions:
			pos += where
			var flame := P.ball(self, "Flame_%s_%d" % [name_, flames.size()], to_local(where), 0.025, 0.092, _wick_mat)
			flames.append(flame)
			_drifting.append(flame)
			_rests.append(randf() * TAU)
		pos /= positions.size()
		var light := _light(pos, 0.42 if i < 2 else 0.78)
		var is_candelabra := i >= 2
		var target_pos := Vector3(pos.x, pos.y - (0.30 if is_candelabra else 0.22), pos.z)
		var box_size := Vector3(1.05, 0.95, 0.58) if is_candelabra else Vector3(0.56, 0.85, 0.56)
		_register(name_, pos, target_pos, box_size, flames, [light])

	# 3. Collect overhead crowns (they extinguish automatically when all 7 floor stations are out).
	var crowns: Node = d.world.find_child("CrownFlames", true, false)
	if crowns:
		for child in crowns.get_children():
			if child is Node3D:
				_remember(child)
				_crown_flames.append(child)
	for path: String in ["%Здание/Lighting/CrownFront", "%Здание/Lighting/CrownRear"]:
		var crown_light := d.world.get_node_or_null(path) as Light3D
		if crown_light:
			_remember(crown_light)
			_crown_lights.append(crown_light)

	var table := d.world.get_node_or_null("Храм/Мебель/Стол со свечами/VotiveLight") as Light3D
	var lectern := d.world.get_node_or_null("%Свет свечей") as Light3D
	if table:
		_remember(table)
	if lectern:
		_remember(lectern)

	# Drop any stale Night3Finale candle IDs saved in an older session.
	var cleaned_out: Array = []
	for id in r.out:
		if groups.has(id):
			cleaned_out.append(id)
	r.out = cleaned_out
	r.all_dark = extinguished()
	refresh()


func _light(where: Vector3, level: float) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = Color("ffaf68")
	l.omni_range = 3.4
	l.light_energy = level
	l.light_specular = 0.24
	add_child(l)
	l.global_position = where
	return l


func _register(id: String, position_g: Vector3, target_g: Vector3, dims: Vector3, flames: Array, lights: Array, native: Node = null) -> void:
	for o: Node3D in flames + lights:
		_remember(o)
	groups[id] = {"flames": flames, "lights": lights, "native": native, "source": position_g}
	var target := Target.attach(self, "Snuff%d" % groups.size(), to_local(target_g), dims, _prompt.bind(id), _toggle.bind(id), SNUFF_HOLD)
	target.within_reach = func() -> bool:
		return is_instance_valid(d) and is_instance_valid(d.player) and d.player.global_position.distance_to(Vector3(position_g.x, d.player.global_position.y, position_g.z)) <= REACH_DISTANCE
	targets.append(target)


func out_count() -> int:
	return r.get("out", []).size()


func total_count() -> int:
	return groups.size()


func extinguished() -> bool:
	return not groups.is_empty() and out_count() == total_count()


func _prompt(id: String) -> String:
	if not d.red_available() or not r.get("red_read", false):
		return ""
	if GameState.phase == GameState.Phase.NIGHT and r.get("route", "") != "gates":
		return ""
	if r.get("praise_started", false):
		return ""
	if id in r.out:
		return "[Удерживать E] Зажечь снова"
	return "[Удерживать E] Погасить свечи" if id.begins_with("Канделябр") else "[Удерживать E] Погасить свечу"


func _toggle(id: String) -> void:
	if not groups.has(id):
		return
	var was_out: bool = id in r.out
	if was_out:
		r.out.erase(id)
	else:
		r.out.append(id)

	var pos: Vector3 = groups[id].source
	P.sound(self, MATCH if was_out else BREATH, pos, -18.0 if was_out else -21.0, 1.12 if was_out else 1.05)

	if not was_out:
		_spawn_smoke(pos, 5 if id.begins_with("Канделябр") else 3)

	r.candle_total = total_count()
	r.candle_out = out_count()
	var now_dark := extinguished()
	var just_finished := now_dark and not bool(r.get("all_dark", false))
	r.all_dark = now_dark

	if just_finished:
		_dim_crowns(true)
		if d and is_instance_valid(d.player):
			d.player.show_temp_hint("Все свечи погашены (%d/%d). В храме стало темно…" % [r.candle_out, r.candle_total], 3.2)
	elif not was_out and d and is_instance_valid(d.player):
		d.player.show_temp_hint("Свечи погашены: %d/%d" % [r.candle_out, r.candle_total], 2.0)
	elif was_out and d and is_instance_valid(d.player):
		d.player.show_temp_hint("Свеча снова горит (%d/%d погашено)" % [r.candle_out, r.candle_total], 2.0)

	refresh()
	d.updated()


func _spawn_smoke(pos: Vector3, puffs: int) -> void:
	var smoke := Node3D.new()
	add_child(smoke)
	smoke.global_position = pos
	var fog := P.paint(Color(0.55, 0.56, 0.60, 0.36))
	fog.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fog.cull_mode = BaseMaterial3D.CULL_DISABLED
	for j in puffs:
		var spread := (j - (puffs - 1) * 0.5) * 0.045
		var puff := P.ball(smoke, "Wisp%d" % j, Vector3(spread, 0.04 + j * 0.032, 0.0), 0.019 + j * 0.005, 0.068, fog)
		puff.rotation.z = 0.14 * j
	var rise := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	rise.tween_property(smoke, "position", smoke.position + Vector3(0.08, 0.30, 0.04), 0.95)
	rise.tween_property(fog, "albedo_color:a", 0.0, 0.95)
	rise.chain().tween_callback(smoke.queue_free)


func _dim_crowns(dark: bool) -> void:
	for flame in _crown_flames:
		if is_instance_valid(flame):
			flame.visible = not dark
	for light in _crown_lights:
		if is_instance_valid(light):
			light.visible = not dark


func refresh() -> void:
	r.candle_total = total_count()
	r.candle_out = out_count()
	var old: bool = GameState.phase == GameState.Phase.NIGHT and r.get("route", "old") == "old"
	visible = not old

	for id: String in groups:
		var g: Dictionary = groups[id]
		var lit: bool = not old and id not in r.out
		if is_instance_valid(g.native):
			g.native.set_lit(lit)
			if d.red_available() and r.get("red_read", false) and not old:
				g.native.collision_layer = 0
			else:
				g.native.collision_layer = 2
		for v: Node3D in g.flames:
			if is_instance_valid(v):
				v.visible = lit
		for l: Light3D in g.lights:
			if is_instance_valid(l):
				l.visible = lit

	# Crowns go out automatically once all 7 floor stations are extinguished.
	_dim_crowns(old or extinguished())

	var ambient := d.world.get_node_or_null("Храм/Мебель/Стол со свечами/VotiveLight") as Light3D
	var lectern := d.world.get_node_or_null("%Свет свечей") as Light3D
	if lectern:
		lectern.visible = not old and "Свеча на аналое" not in r.out
	if ambient:
		ambient.visible = not old and ("Свеча слева" not in r.out or "Свеча справа" not in r.out)

	for t in targets:
		t.sync()


func restore() -> void:
	for key in _captured:
		if is_instance_valid(key) and not is_ancestor_of(key):
			key.visible = _captured[key]
	for wrapper in _layers:
		if is_instance_valid(wrapper):
			wrapper.collision_layer = _layers[wrapper]


func _process(dt: float) -> void:
	_phase += dt
	var draft: float = 1.0 if r.get("door_open", false) else 0.16
	for j in _drifting.size():
		var f := _drifting[j]
		if is_instance_valid(f) and f.visible:
			f.rotation.z = lerpf(f.rotation.z, (-0.17 + sin(_phase * 4.0 + _rests[j]) * 0.075) * draft, minf(dt * 3.0, 1.0))
