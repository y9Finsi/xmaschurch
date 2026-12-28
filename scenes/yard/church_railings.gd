@tool
extends Node3D
## Church boundary: adapted MoLeFay solid 3D rails, piers and leaf. All physics
## except the moving gates is authored in yard_fence.tscn.
const TALL := preload("res://assets/models/molefay_church_fence/iron_rail_tall.glb")
const ARCH := preload("res://assets/models/molefay_church_fence/iron_rail_arch.glb")
const PLAIN := preload("res://assets/models/molefay_church_fence/iron_rail_plain.glb")
const LEAF := preload("res://assets/models/molefay_church_fence/hinged_leaf.glb")
const CAST_ENTRANCE := preload("res://assets/models/parish_fixture_2026/large_iron_gate/large_iron_gate_1k.gltf")
const PIER := preload("res://assets/models/molefay_church_fence/masonry_pier.glb")
const MAIN_PIER := preload("res://assets/models/molefay_church_fence/masonry_pier_entry.glb")
const PLINTH := preload("res://assets/models/molefay_church_fence/low_plinth.glb")
const FINISH := preload("res://assets/shaders/yard_atlas_finish.gdshader")
const GATE_STONE := preload("res://assets/textures/refboard_stone_reset/worn_sandstone_color.png")
const GATE_STONE_NORMAL := preload("res://assets/textures/refboard_stone_reset/worn_sandstone_gl.png")
const GATE_STONE_ARM := preload("res://assets/textures/refboard_stone_reset/worn_sandstone_arm.png")
const SURFACE_IRON := preload("res://assets/textures/finish_library/iron.png")
const SURFACE_IRON_NORMAL := preload("res://assets/textures/final_world/rusty_iron_n.png")

const GATE_HALF := 1.0
const MAIN_WIDTH := .68
const GATE_HINGE := GATE_HALF + MAIN_WIDTH * .50
const CORNER_WIDTH := .64
const PIER_WIDTH := .54
const REPAIR_Z0 := 14.90
const REPAIR_Z1 := 17.10
const GROUND := -.057
const PLINTH_H := .53

var _meshes := {}
var _cast_leaves := {}
var _groups := {}
var _gates: Array[Node3D] = []
var _closed := [false, false]
var _swings := [null, null]
var _settled := [true, true]
var _bolt: Node3D
signal gate_settled(gate_name: StringName, closed: bool)


func _ready() -> void:
	# Narrow approach bays frame the central gate before the longer stretches.
	# Match the front collider ends (x = -1 and 1) with the piers' inner edges.
	_run(Vector3(-GATE_HINGE,0,28),Vector3(-20,0,28),7,2.24,true)
	_run(Vector3(GATE_HINGE,0,28),Vector3(24,0,28),8,2.24,true)
	_run(Vector3(-20,0,-30),Vector3(-20,0,28),20,2.12)
	_run(Vector3(24,0,-30),Vector3(24,0,REPAIR_Z0),16,2.12,false,PIER_WIDTH)
	_run(Vector3(24,0,REPAIR_Z1),Vector3(24,0,28),4,2.12,false,CORNER_WIDTH,PIER_WIDTH)
	_run(Vector3(-20,0,-30),Vector3(-14-GATE_HINGE,0,-30),2,2.11,false,MAIN_WIDTH)
	_run(Vector3(-14+GATE_HINGE,0,-30),Vector3(24,0,-30),13,2.11,false,CORNER_WIDTH,MAIN_WIDTH)
	for x in [-GATE_HINGE,GATE_HINGE]:
		_pier(Vector3(-14+x,0,-30),MAIN_WIDTH,2.67,true)
	_gate("Main",Vector3(0,0,28))
	_gate("Churchyard",Vector3(-14,0,-30))
	if not Engine.is_editor_hint():
		add_to_group("church_railings")
		_sync_gates(true)
		GameState.state_changed.connect(_sync_gates)
	for x in [-GATE_HINGE,GATE_HINGE]:
		_pier(Vector3(x,0,28),MAIN_WIDTH,2.67,true)
	for corner in [Vector3(-20,0,-30),Vector3(24,0,-30),Vector3(-20,0,28),Vector3(24,0,28)]:
		_pier(corner,CORNER_WIDTH,2.45)
	_pier(Vector3(24,0,REPAIR_Z0),PIER_WIDTH,2.34)
	_pier(Vector3(24,0,REPAIR_Z1),PIER_WIDTH,2.34)
	# The original east collider is continuous, so the stone threshold must
	# be continuous too. A displaced rail, not a walkable hole, is the defect.
	_masonry(Vector3(24,0,REPAIR_Z0),Vector3(24,0,REPAIR_Z1),PIER_WIDTH,PIER_WIDTH,.46)
	_flush()
	call_deferred("_install_repair_rail")


func _run(a: Vector3,b: Vector3,count: int,height: float,front := false,end_pier := CORNER_WIDTH,
	start_pier := CORNER_WIDTH) -> void:
	var total := a.distance_to(b)
	var along := a.direction_to(b)
	var short_bay := 1.95
	var gap := (total-short_bay)/float(count-1) if front else total/float(count)
	for i in count:
		var offset0 := (short_bay + gap * (i-1) if i>0 else 0.0) if front else gap*i
		var offset1 := short_bay + gap*i if front else gap*(i+1)
		var first := a + along * offset0
		var last := a + along * offset1
		var left_w := (MAIN_WIDTH if front else start_pier) if i==0 else PIER_WIDTH
		var right_w := end_pier if i==count-1 else PIER_WIDTH
		_bay(first,last,left_w,right_w,height,front,i)
		if i>0:
			_pier(first,PIER_WIDTH,height+.23)
	_flush()


func _masonry(a: Vector3,b: Vector3,left: float,right: float,thickness: float) -> void:
	var along := a.direction_to(b)
	var start := a + along * (left*.5-.07)
	var finish := b - along * (right*.5-.07)
	_put(PLINTH,(start+finish)*.5+Vector3.UP*GROUND,_basis(along),
		Vector3(start.distance_to(finish),PLINTH_H,thickness))


func _bay(a: Vector3,b: Vector3,left: float,right: float,height: float,front: bool,index: int) -> void:
	var along := a.direction_to(b)
	var start := a + along * (left*.5-.055)
	var finish := b - along * (right*.5-.055)
	_masonry(a,b,left,right,.49 if front else .46)
	var profile := ARCH if front and index<4 else (TALL if front or index%5==0 else PLAIN)
	_put(profile,(start+finish)*.5+Vector3.UP*(GROUND+PLINTH_H-.025),_basis(along),
		Vector3(start.distance_to(finish),height-(GROUND+PLINTH_H-.025),.145 if profile==TALL else .115))


func _gate(label: String, at: Vector3) -> void:
	var gate := StaticBody3D.new()
	gate.name = label
	gate.position = at
	add_child(gate)
	_gates.append(gate)
	for side in [-1,1]:
		var hinge := Node3D.new()
		gate.add_child(hinge)
		hinge.position.x = side
		if label == "Main":
			_add_cast_entrance_leaf(hinge, side)
		else:
			_add_model(hinge,"Iron leaf",LEAF,Vector3(-side*.5,.1,0),Basis.IDENTITY,Vector3(.998,2.03,.11))
		hinge.rotation.y = -side * 1.68
	var barrier := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2,2.35,.24)
	barrier.shape = box
	barrier.position.y = 1.15
	barrier.disabled = true
	gate.add_child(barrier)
	if label == "Churchyard":
		_build_bolt(gate)


# Normalize the publisher's two distinct 3D leaves to the footprint of the
# original hinged gate. The hinge pivots, barrier, state and timings are
# untouched. Keep the rear gate and its playable bolt on the proven asset.
func _add_cast_entrance_leaf(hinge: Node3D, side: int) -> void:
	if _cast_leaves.is_empty():
		var model := CAST_ENTRANCE.instantiate()
		for m: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
			if not m.mesh or not str(m.name).ends_with("_door"):
				continue
			var mesh := m.mesh.duplicate() as Mesh
			for j in mesh.get_surface_count():
				var source := mesh.surface_get_material(j) as StandardMaterial3D
				if not source:
					continue
				var finish := source.duplicate() as StandardMaterial3D
				finish.resource_name = "Cast entrance / weathered iron"
				finish.albedo_color = Color("#a6a8aa")
				finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				finish.normal_scale = .40
				finish.roughness = .97
				finish.metallic = .48
				finish.metallic_specular = .26
				mesh.surface_set_material(j,finish)
			_cast_leaves[1 if "right" in str(m.name) else -1] = mesh
		model.free()
	var actual: Mesh = _cast_leaves.get(side)
	if not actual:
		_add_model(hinge,"Iron leaf",LEAF,Vector3(-side*.5,.1,0),Basis.IDENTITY,Vector3(.998,2.03,.11))
		return
	var view := MeshInstance3D.new()
	view.name = "Iron leaf"
	view.mesh = actual
	var bounds := actual.get_aabb()
	var dims := Vector3(.998,2.03,.11)
	var fit := dims / bounds.size
	view.transform = Transform3D(Basis.from_scale(fit),Vector3(-side*.5,.1+dims.y*.5,0)-bounds.get_center()*fit)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	hinge.add_child(view)


func _build_bolt(gate: Node3D) -> void:
	var iron := preload("res://assets/materials/finish_library/forged_iron.tres")
	var left := gate.get_child(0) as Node3D
	var right := gate.get_child(1) as Node3D
	_bolt = Node3D.new()
	_bolt.name = "Задвижка"
	left.add_child(_bolt)
	_bolt.position = Vector3(.74,1.08,.10)
	for part: Array in [[_bolt,Vector3(.34,.039,.035),Vector3.ZERO],[_bolt,Vector3(.035,.093,.042),Vector3(-.095,.038,.026)],[left,Vector3(.062,.086,.076),Vector3(.75,1.08,.083)],[right,Vector3(.063,.08,.076),Vector3(-.94,1.08,.083)]]:
		var view := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[1]
		box.material = iron
		view.mesh = box
		part[0].add_child(view)
		view.position = part[2]


func is_gate_settled(gate_name: StringName, closed: bool) -> bool:
	if gate_name != &"Main" and gate_name != &"Churchyard":
		return false
	var i := int(gate_name == &"Churchyard")
	return _settled[i] and _closed[i] == closed


func _gate_finished(i: int, closed: bool) -> void:
	_settled[i] = true
	_gates[i].get_child(2).set_deferred("disabled",not closed)
	gate_settled.emit(_gates[i].name,closed)


func _bolt_sound() -> void:
	var sound := AudioStreamPlayer3D.new()
	sound.name = "Щелчок скобы"
	sound.stream = preload("res://assets/audio/foley_b/latch_iron.ogg")
	sound.volume_db = -7.5
	sound.max_distance = 16.
	_bolt.add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()


func _sync_gates(instant := false) -> void:
	for i in 2:
		var closed := GameState.front_gate_closed() if i == 0 else (GameState.day == 0 or GameState.churchyard_latched)
		if not instant and _closed[i] == closed:
			continue
		_closed[i] = closed
		var gate := _gates[i]
		_settled[i] = instant
		# On opening the physical barrier only releases after the leaves clear. A closing
		# pair never applies an impulse: the static barrier switches on after the bolt.
		if instant:
			gate.get_child(2).set_deferred("disabled",not closed)
		if _swings[i]:
			_swings[i].kill()
		if not instant:
			_swings[i] = create_tween().set_parallel().set_trans(Tween.TRANS_SINE)
		var retract := .27 if i == 1 and not closed else 0.0
		if i == 1:
			var bolt_x := .955 if closed else .74
			if instant:
				_bolt.position.x = bolt_x
			else:
				var lag := 1.33 if closed else .0
				_swings[i].tween_property(_bolt,"position:x",bolt_x,.27).set_delay(lag)
				_swings[i].tween_callback(_bolt_sound).set_delay(lag+.20)
		for j in 2:
			var hinge := gate.get_child(j) as Node3D
			var angle := 0.0 if closed else -hinge.position.x * 1.68
			if instant:
				hinge.rotation.y = angle
			else:
				_swings[i].tween_property(hinge,"rotation:y",angle,1.05 + .28*j).set_delay(retract)
		if not instant:
			_swings[i].chain().tween_callback(_gate_finished.bind(i,closed))


func _pier(at: Vector3,width: float,height: float,main := false) -> void:
	_put(MAIN_PIER if main else PIER,at+Vector3.UP*GROUND,Basis.IDENTITY,Vector3(width,height,width))


func _install_repair_rail() -> void:
	var bay := get_node_or_null("../Walls/RepairBay") as Node3D
	if not bay:
		return
	var broken := bay.get_node_or_null("Broken") as Node3D
	var fixed := bay.get_node_or_null("Fixed") as Node3D
	if not broken or not fixed:
		return
	var basis := _basis(Vector3.BACK)
	var rail_w := REPAIR_Z1-REPAIR_Z0-PIER_WIDTH+.11
	# Same low stone course in both states; the bent panel is visibly off
	# upright, but the gap never advertises a usable exit into the forest.
	var center := Vector3(.15,GROUND+PLINTH_H-.025,0)
	_add_model(fixed,"Refastened iron panel",ARCH,center,basis,Vector3(rail_w,1.63,.13))
	_add_model(broken,"Dislodged iron panel",ARCH,center+Vector3(.10,.045,.02),
		Basis(Vector3.BACK,deg_to_rad(-13))*basis,Vector3(rail_w,1.52,.13))


func _basis(along: Vector3) -> Basis:
	return Basis(along,Vector3.UP,along.cross(Vector3.UP))


func _add_model(parent: Node3D,label: String,source: PackedScene,at: Vector3,basis: Basis,dims: Vector3) -> void:
	var view := MeshInstance3D.new()
	view.name = label
	view.mesh = _mesh(source)
	view.transform = Transform3D(basis*Basis.from_scale(dims),at)
	view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(view)


func _put(source: PackedScene,at: Vector3,basis: Basis,dims: Vector3) -> void:
	var mesh := _mesh(source)
	if not _groups.has(mesh):
		_groups[mesh]=[]
	_groups[mesh].append(Transform3D(basis*Basis.from_scale(dims),at))


func _mesh(source: PackedScene) -> Mesh:
	if _meshes.has(source):
		return _meshes[source]
	var temporary := source.instantiate()
	var first := temporary if temporary is MeshInstance3D else temporary.find_children("*","MeshInstance3D",true,false)[0]
	var mesh: Mesh = first.mesh.duplicate()
	temporary.free()
	for i in mesh.get_surface_count():
		var src := mesh.surface_get_material(i) as StandardMaterial3D
		if not src or not src.albedo_texture:
			continue
		var iron: bool = source in [TALL,ARCH,PLAIN,LEAF]
		var mat := ShaderMaterial.new()
		mat.shader = FINISH
		mat.set_shader_parameter("source_atlas",src.albedo_texture)
		mat.set_shader_parameter("tint",Color("#a9adb1") if iron else Color("#c9c6c3"))
		mat.set_shader_parameter("is_iron",iron)
		mat.set_shader_parameter("metallic_amount",.12 if iron else .0)
		mat.set_shader_parameter("finish_roughness",.88 if iron else .94)
		# Sweep the entire MoLeFay fence in one material family. The UV atlas
		# still preserves rail paint and cap shades. Color/NormalGL/rough of the
		# added layer all come from the same source at matching world pitch.
		mat.set_shader_parameter("registered_color", SURFACE_IRON if iron else GATE_STONE)
		mat.set_shader_parameter("registered_grain", .28 if iron else .82)
		mat.set_shader_parameter("packed_g_roughness", not iron)
		if not iron:
			mat.set_shader_parameter("registered_data", GATE_STONE_ARM)
		mat.set_shader_parameter("metric_grain", 2.7 if iron else .50)
		mat.set_shader_parameter("relief_map", SURFACE_IRON_NORMAL if iron else GATE_STONE_NORMAL)
		mat.set_shader_parameter("relief_strength", .19 if iron else .36)
		mat.set_shader_parameter("footing_wetness",0.0 if iron else .58)
		mat.set_shader_parameter("frost_amount",.035 if iron else .105)
		mat.set_shader_parameter("sky_bounce",.068 if iron else .106)
		mat.set_shader_parameter("near_physical_finish",true)
		mesh.surface_set_material(i,mat)
	_meshes[source]=mesh
	return mesh


func _flush() -> void:
	for mesh: Mesh in _groups:
		var batch := MultiMesh.new()
		batch.mesh = mesh
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.instance_count = _groups[mesh].size()
		for i in batch.instance_count:
			batch.set_instance_transform(i,_groups[mesh][i])
		var view := MultiMeshInstance3D.new()
		view.name = "Solid ironwork run"
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.multimesh = batch
		add_child(view)
	_groups.clear()

