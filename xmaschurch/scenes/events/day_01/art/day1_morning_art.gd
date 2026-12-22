extends Node3D
## Day 1-only set dressing and blocking. The morning director owns every trigger,
## dialogue, and player lock. Keep this art set usable from an isolated stage.
const STEAM := preload("res://scenes/events/day_01/art/day1_steam.gdshader")
const SPOON := preload("res://assets/world_rework_art/final_rooms/ladle.glb")
const TOAST := preload("res://assets/models/kitchen_props/toasted_toast.glb")
const TEASPOON := preload("res://assets/models/kitchen_props/spoon.glb")
const TEA_CUP := preload("res://assets/models/kitchen_props/empty_glass.glb")
const FABRIC := preload("res://assets/textures/psx_chapel_finish/linen.png")
const FABRIC_N := preload("res://assets/textures/psx_chapel_finish/linen_n.png")
const PAPER := preload("res://assets/textures/finish_library/paper.png")
const BREAKFAST_GLAZE := preload("res://assets/textures/refboard_world/shower_glaze_color_roughness.png")
const BREAKFAST_GLAZE_DETAIL := preload("res://assets/textures/refboard_world/shower_glaze_n.png")
const IRON := preload("res://assets/world_rework_art/final_rooms/pot_psx_house_steel_01.png")

@export var decorative_mug: Node3D
@export var use_schedule_glow: bool = true
var _cook_home: Vector3
var _cook_home_yaw: float
var _mug_was_visible: bool

@onready var _cook: Node3D = $Cook
@onready var _rear: Node3D = $Cook/Rear
@onready var _portrait: Node3D = $Cook/Portrait
@onready var _simmer: AudioStreamPlayer3D = $Simmer
@onready var _food: Node3D = $Breakfast
var _working: bool = false
var _washing: bool = false
var _schedule_lamp_on: bool = false
var _front: bool = false
var _kitchen_foley_timer := 0.15
var _last_stride := -1
var _oats: Node3D
var _rinds: Node3D
var _bread: Node3D
var _food_steam: Node3D
var _pot_steam: Node3D
var _rear_material: ShaderMaterial
var _bubbles: Array[MeshInstance3D] = []
var _hours: float = 0.0
var _cook_tween: Tween
var _dishes: Dictionary = {}
var _dish_transforms: Dictionary = {}
var _tea_contents: Node3D


func _ready() -> void:
	_cook_home = _cook.position
	_cook_home_yaw = _cook.rotation.y
	if decorative_mug:
		_mug_was_visible = decorative_mug.visible
	_calibrate_rear()
	_build_breakfast()
	_build_schedule()
	_build_simmer()
	visibility_changed.connect(_sync_visibility)
	_sync_visibility()


func _process(delta: float) -> void:
	if not (_working or _washing) or not is_visible_in_tree():
		return
	_hours += delta
	_kitchen_foley_timer -= delta
	if _kitchen_foley_timer <= 0.0:
		_kitchen_foley_timer = 5.8 if _working else 3.6
		_foley("spoon.ogg", _cook.global_position + Vector3.UP * .97, -19.0)
		if _working:
			_foley("cook_hum.wav", _cook.global_position + Vector3.UP * 1.47, -17.0)
	_rear_material.set_shader_parameter("clock", _hours)
	for i in range(_bubbles.size()):
		var t := fposmod(_hours * (0.82 + float(i) * 0.075) + float(i) * 0.38, 1.0)
		var bubble := _bubbles[i]
		bubble.scale = Vector3(.018,.010,.018) * (0.2 + sin(t * PI) * 0.72)
		bubble.position.y = 0.017 * sin(t * PI)


func set_morning_visible(active: bool) -> void:
	visible = active


func _sync_visibility() -> void:
	var active := is_visible_in_tree()
	if decorative_mug:
		decorative_mug.visible = _mug_was_visible and not active
	$ScheduleGlow.visible = active and _schedule_lamp_on and use_schedule_glow
	if active and _working:
		if not _simmer.playing:
			_simmer.play()
	else:
		_simmer.stop()


func prepare_kitchen() -> void:
	if _cook_tween and _cook_tween.is_running():
		_cook_tween.kill()
	_cook.position = _cook_home
	_cook.rotation.y = _cook_home_yaw
	_cook.show()
	_front = false
	_washing = false
	_rear.show()
	_rear.rotation.z = 0.0
	_rear.position.y = 0.0
	_rear_material.set_shader_parameter("activity", 1.0)
	_portrait.hide()
	_working = true
	_pot_steam.show()
	_oats.show()
	_rinds.hide()
	_bread.show()
	_food_steam.show()
	_tea_contents.show()
	_sync_visibility()


func turn_cook() -> void:
	if _front:
		return
	_front = true
	_rear_material.set_shader_parameter("activity", 0.0)
	_working = false
	_pot_steam.hide()
	if _simmer.playing:
		var fade_out := create_tween()
		fade_out.tween_property(_simmer, "volume_db", -34.0, 0.55)
		fade_out.tween_callback(_simmer.stop)
		fade_out.tween_callback(func() -> void: _simmer.volume_db = -16.0)
	var cam := get_viewport().get_camera_3d()
	var to_hero := Vector3(-1, 0, 0.3) if cam == null else cam.global_position - _cook.global_position
	var target := atan2(to_hero.x, to_hero.z)
	var travel := angle_difference(_cook.rotation.y, target)
	_cook_tween = create_tween()
	_cook_tween.tween_property(_cook, "rotation:y", _cook.rotation.y + travel * 0.63, 0.31).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await _cook_tween.finished
	# Cut at the shoulder, not by rotating the painted face through its back.
	_rear.hide()
	_portrait.billboard_mode = 2
	_portrait.show()
	_cook_tween = create_tween()
	_cook_tween.tween_property(_cook, "rotation:y", target, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await _cook_tween.finished
	_portrait.billboard_mode = 0
	_portrait.play_greeting()


func join_breakfast(seat_eye: Vector3) -> void:
	var seat: Marker3D = $CookTableSeat
	var walk_yaw := atan2(seat.position.x - _cook.position.x, seat.position.z - _cook.position.z)
	_portrait.hide()
	_rear.show()
	_cook.rotation.y += angle_difference(_cook.rotation.y, walk_yaw)
	_cook_tween = create_tween().set_parallel(true)
	_cook_tween.tween_property(_cook, "position", Vector3(seat.position.x, _cook_home.y, seat.position.z), 1.10)
	_cook_tween.tween_method(_walk_beat, 0.0, 13.0, 1.10)
	await _cook_tween.finished
	_rear.hide()
	_rear.position.y = 0.0
	var facing := seat_eye - _cook.global_position
	_cook.rotation.y = atan2(facing.x, facing.z)
	_portrait.show()
	_cook_tween = create_tween().set_trans(Tween.TRANS_SINE)
	_cook_tween.tween_property(_cook, "position:y", seat.position.y, .30)
	await _cook_tween.finished
	await _serve_breakfast()


func _serve_breakfast() -> void:
	var stage := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	for id: StringName in [&"plate", &"cup"]:
		var piece := dish(id)
		var rest := piece.position
		piece.position = rest + Vector3(.02, .055, -.23)
		stage.tween_property(piece, "position", rest, .46).set_delay(.10 if id == &"cup" else 0.0)
	await stage.finished
	_foley("spoon.ogg", _food.global_position, -19.0)


func start_washing() -> void:
	if not _cook.visible or _washing:
		return
	_portrait.hide()
	_rear.show()
	var sink := Vector3(10.65, _cook_home.y, -1.87)
	var direction := sink - _cook.global_position
	var facing := atan2(direction.x, direction.z)
	var walk := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE)
	walk.tween_property(_cook, "position", sink, 1.15)
	walk.tween_property(_cook, "rotation:y", _cook.rotation.y + angle_difference(_cook.rotation.y, facing), .2)
	walk.tween_method(_walk_beat, 0.0, 11.0, 1.15)
	await walk.finished
	_cook.rotation.y = PI
	_rear.position.y = 0.0
	_rear.rotation.z = 0.0
	_washing = true
	_rear_material.set_shader_parameter("activity", .79)
	_kitchen_foley_timer = .12


func pause_at_pavel() -> void:
	if not _cook.visible:
		return
	var posture := _rear.rotation.z
	var hesitation := create_tween().set_trans(Tween.TRANS_SINE)
	_rear_material.set_shader_parameter("activity", 0.0)
	_kitchen_foley_timer = 2.8
	hesitation.tween_property(_rear, "rotation:z", posture - .042, .22)
	hesitation.tween_interval(.5)
	hesitation.tween_property(_rear, "rotation:z", posture, .22)
	await hesitation.finished
	if _washing:
		_rear_material.set_shader_parameter("activity", .79)


func sip_tea(eye: Vector3) -> void:
	var tea := dish(&"cup")
	if tea == null:
		return
	var rest := tea.global_transform
	var raised := rest
	raised.origin = rest.origin.lerp(eye - Vector3(0, .19, .0), .80)
	raised.basis *= Basis(Vector3.RIGHT, -.23)
	var lift := create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	lift.tween_property(tea, "global_transform", raised, .36)
	lift.tween_callback(_tea_contents.hide)
	lift.tween_interval(.18)
	lift.tween_property(tea, "global_transform", rest, .37)
	await lift.finished


func dish(id: StringName) -> Node3D:
	return _dishes.get(id) as Node3D


func reset_dish(id: StringName) -> void:
	var item := dish(id)
	if item == null:
		return
	item.reparent(_food, false)
	item.transform = _dish_transforms[id]
	item.show()


func stack_dish(id: StringName) -> void:
	var item := dish(id)
	var sink := $SinkDrop as Marker3D
	if item == null:
		return
	item.reparent(sink, false)
	var offsets := {&"plate": Vector3(-.12, -.045, -.025), &"cup": Vector3(.12, -.052, .025), &"saucer": Vector3(-.12, .024, -.025)}
	item.position = offsets[id]
	item.rotation = Vector3.ZERO
	item.show()


func finish_breakfast() -> void:
	_oats.hide()
	_rinds.show()
	_bread.hide()
	_food_steam.hide()
	_tea_contents.hide()


func leave_kitchen(cross_side_exit := Callable()) -> void:
	if not _cook.visible:
		return
	_washing = false
	# Preserve continuity if started after a direct entry checkpoint, and leave
	# on foot, not by dissolving the face in the cleared breakfast shot.
	if _cook.position.y < _cook_home.y:
		_cook_tween = create_tween().set_trans(Tween.TRANS_SINE)
		_cook_tween.tween_property(_cook, "position:y", _cook_home.y, .28)
		await _cook_tween.finished
	_portrait.hide()
	_rear_material.set_shader_parameter("activity", 0.0)
	_rear.show()
	var corners: Array[Node3D] = [$CookExit01, $CookExit02, $CookExit03, $CookExit04, $CookExit05]
	for corner in corners:
		if corner == $CookExit04 and not cross_side_exit.is_null():
			cross_side_exit.call()
		var motion := corner.global_position - _cook.global_position
		var walk_yaw := atan2(motion.x, motion.z)
		_cook_tween = create_tween()
		_cook_tween.tween_property(_cook, "rotation:y", _cook.rotation.y + angle_difference(_cook.rotation.y, walk_yaw), 0.21).set_trans(Tween.TRANS_SINE)
		await _cook_tween.finished
		_cook_tween = create_tween().set_parallel(true)
		var duration := maxf(0.35, motion.length() / 2.05)
		_cook_tween.tween_property(_cook, "global_position", corner.global_position, duration)
		_cook_tween.tween_method(_walk_beat, 0.0, duration * 12.0, duration)
		await _cook_tween.finished
	_rear.position.y = 0.0
	_cook.hide()


func _foley(sample: String, point: Vector3, db: float) -> void:
	var path := sample if sample.begins_with("res://") else "res://assets/audio/day1_v2/" + sample
	if not ResourceLoader.exists(path):
		return
	var audio := AudioStreamPlayer3D.new()
	audio.stream = load(path) as AudioStream
	audio.volume_db = db
	audio.unit_size = 2.5
	audio.max_distance = 14.0
	add_child(audio)
	audio.global_position = point
	audio.finished.connect(audio.queue_free)
	audio.play()


func _walk_beat(beat: float) -> void:
	var step := floori(beat / PI)
	if step != _last_stride:
		_last_stride = step
		_foley("res://assets/audio/foley_b/step_wood_0%d.ogg" % (step % 3 + 1), _cook.global_position + Vector3.UP * .06, -24.0)
	_rear.position.y = absf(sin(beat)) * 0.018
	_rear.rotation.z = sin(beat) * 0.027


func apply_morning_finished() -> void:
	_working = false
	_washing = false
	_cook.hide()
	_pot_steam.hide()
	finish_breakfast()
	_sync_visibility()


func set_schedule_available(active: bool, present := false) -> void:
	_schedule_lamp_on = active
	$ScheduleGlow.position = $Schedule.position + Vector3(-.315,.393,.114)
	$ScheduleGlow.visible = is_visible_in_tree() and active and use_schedule_glow
	$Schedule.visible = present or active


func _paint(tint: Color, tex: Texture2D = null, normal: Texture2D = null, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.albedo_texture = tex
	m.roughness = 0.86
	m.metallic = metallic
	m.metallic_specular = 0.31
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	if normal:
		m.normal_enabled = true
		m.normal_texture = normal
		m.normal_scale = 0.29
	return m


func _model(at: Node3D, name_: String, mesh: Mesh, material: Material, p: Vector3) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = name_
	item.mesh = mesh
	item.material_override = material
	at.add_child(item)
	item.position = p
	return item


func _box(at: Node3D, name_: String, size: Vector3, p: Vector3, m: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _model(at, name_, mesh, m, p)


func _ellipsoid(at: Node3D, name_: String, size: Vector3, p: Vector3, m: Material, count: int = 12) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = count
	mesh.rings = 7
	var item := _model(at, name_, mesh, m, p)
	item.scale = size
	return item


func _ring(at: Node3D, name_: String, rings: Array[Vector4], m: Material, segments: int = 20, folds: float = 0.0) -> MeshInstance3D:
	# rings: x-radius, height, z-radius, local Z center. Closed profiles make
	# finished plate rims, glass/liquid and faceted cloth, not open cylinders.
	var builder := SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(rings.size() - 1):
		for i in range(segments):
			var points: Array[Vector2i] = [Vector2i(i,j),Vector2i(i,j+1),Vector2i(i+1,j),Vector2i(i+1,j),Vector2i(i,j+1),Vector2i(i+1,j+1)]
			for k in points:
				var u := float(k.x) / float(segments)
				var a := TAU * u
				var r := rings[k.y]
				var bump := 1.0 + folds * (0.6 * cos(a * 7.) + 0.4 * cos(a * 11. + .5 * r.y))
				builder.set_uv(Vector2(u, float(k.y) / float(rings.size() - 1)))
				builder.add_vertex(Vector3(sin(a)*r.x*bump, r.y, cos(a)*r.z*bump + r.w))
	builder.generate_normals()
	builder.generate_tangents()
	return _model(at, name_, builder.commit(), m, Vector3.ZERO)


func _calibrate_rear() -> void:
	# Feet stay on the same floor pivot as the approved front rig. The back
	# artwork is a separate cutout, never the reversed/mirrored front face.
	var sprite: Sprite3D = $Cook/Rear/Sprite
	preload("res://addons/sprite_rig/live/cutout.gd").attach(sprite, .42)
	sprite.pixel_size = 1.614 / float(sprite.texture.get_height())
	_rear_material = sprite.material_override.duplicate() as ShaderMaterial
	sprite.material_override = _rear_material
	preload("res://scenes/characters/profiles/apron.tres").bind_paper(_rear_material)


func _build_breakfast() -> void:
	var ceramic := _paint(Color(.77,.80,.72), BREAKFAST_GLAZE, BREAKFAST_GLAZE_DETAIL)
	ceramic.roughness = .91
	ceramic.roughness_texture = BREAKFAST_GLAZE
	ceramic.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_ALPHA
	ceramic.normal_scale = .17
	var edge := ceramic.duplicate() as StandardMaterial3D
	edge.albedo_color = Color(.39,.44,.39)
	edge.roughness = .97
	var crumbs := _paint(Color(.68,.52,.31), FABRIC)
	var pale := _paint(Color(.92,.765,.353))
	var cloth := _paint(Color(.42,.367,.277), FABRIC, FABRIC_N)
	var bowl := _ring(_food,"EnamelBowl",[Vector4(.008,0,.008,0),Vector4(.070,0,.07,0),Vector4(.086,.008,.086,0),Vector4(.109,.031,.109,0),Vector4(.122,.052,.122,0),Vector4(.123,.063,.123,0),Vector4(.116,.063,.116,0),Vector4(.109,.043,.109,0),Vector4(.078,.018,.078,0),Vector4(.005,.014,.005,0)],ceramic,28)
	bowl.position = Vector3(-.125,0.001,.115)
	var rim := _ring(bowl,"BowlRim",[Vector4(.121,.055,.121,0),Vector4(.124,.061,.124,0),Vector4(.122,.064,.122,0),Vector4(.116,.064,.116,0)],edge,28)
	rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_oats = Node3D.new()
	bowl.add_child(_oats)
	_ellipsoid(_oats,"Porridge",Vector3(.207,.028,.207),Vector3(0,.048,0),crumbs,22)
	var flake_colors: Array[StandardMaterial3D] = [_paint(Color(.79,.68,.48),FABRIC),_paint(Color(.65,.51,.32),FABRIC),_paint(Color(.73,.6,.41),FABRIC)]
	var rng := RandomNumberGenerator.new()
	rng.seed = 19246
	for i in range(35):
		var a := rng.randf_range(0.,TAU)
		var r := sqrt(rng.randf())*.093
		var flake := _ellipsoid(_oats,"Oat",Vector3(rng.randf_range(.009,.020),.003,.008),Vector3(sin(a)*r,.057 + .004*(1.-r/.095),cos(a)*r),flake_colors[i%3],7)
		flake.rotation.y = rng.randf_range(0.,TAU)
	_rinds = Node3D.new()
	_rinds.hide()
	bowl.add_child(_rinds)
	for i in range(5):
		var p := Vector3(rng.randf_range(-.048,.048),.017,rng.randf_range(-.048,.048))
		_ellipsoid(_rinds,"OatRemnant",Vector3(.012,.004,.008),p,crumbs,7)
	_food_steam = Node3D.new()
	_food_steam.position = Vector3(0,.085,0)
	bowl.add_child(_food_steam)
	_steam(_food_steam,Vector3(-.016,.09,0),Vector2(.102,.238),.188,0.9)
	_steam(_food_steam,Vector3(.017,.119,-.031),Vector2(.09,.28),.105,4.8)

	var plate := _ring(_food,"BreadSaucer",[Vector4(.001,0,.001,0),Vector4(.096,0,.096,0),Vector4(.114,.015,.114,0),Vector4(.114,.022,.114,0),Vector4(.101,.022,.101,0),Vector4(.079,.009,.079,0),Vector4(.001,.009,.001,0)],ceramic,24)
	plate.position = Vector3(.152,0,.10)
	_bread = Node3D.new()
	_bread.position = Vector3(-.004,.011,0.)
	_bread.rotation.y = .43
	plate.add_child(_bread)
	var toast := TOAST.instantiate() as Node3D
	_bread.add_child(toast)
	toast.scale = Vector3(.93,1.21,.97)
	toast.position.y = .013
	_box(_bread,"ButterPat",Vector3(.043,.006,.029),Vector3(.013,.029,-.006),pale).rotation.y = -.365
	var spoon := TEASPOON.instantiate() as Node3D
	_food.add_child(spoon)
	spoon.scale = Vector3.ONE * .80
	spoon.position = Vector3(-.303,.012,.095)
	spoon.rotation.y = -.18
	var napkin := _box(_food,"FoldedLinen",Vector3(.114,.005,.172),Vector3(-.317,.002,.097),cloth)
	napkin.rotation.y = -.128

	var tea := _build_tea(_food)
	tea.position = Vector3(.195,0,-.104)
	_dishes = {&"plate": bowl, &"cup": tea, &"saucer": plate}
	for id: StringName in _dishes:
		_dish_transforms[id] = (_dishes[id] as Node3D).transform
	$Schedule.hide()



func _build_tea(at: Node3D) -> Node3D:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(.56,.67,.62,.24)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = .20
	glass.metallic_specular = .50
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var tea := _paint(Color(.18,.090,.038))
	tea.roughness = .35
	var cup := Node3D.new()
	at.add_child(cup)
	cup.name = "TeaGlass"
	var imported_glass := TEA_CUP.instantiate() as Node3D
	cup.add_child(imported_glass)
	imported_glass.position.y = .058
	imported_glass.scale = Vector3(.92,1.16,.92)
	for shell in imported_glass.find_children("*", "MeshInstance3D", true, false):
		shell.material_override = glass
		shell.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tea_contents = Node3D.new()
	cup.add_child(_tea_contents)
	_ring(_tea_contents,"BlackTea",[Vector4(.003,.012,.003,0),Vector4(.036,.014,.036,0),Vector4(.039,.094,.039,0),Vector4(.038,.097,.038,0),Vector4(.001,.097,.001,0)],tea,16)
	var lemon := Node3D.new()
	_tea_contents.add_child(lemon)
	lemon.position = Vector3(.021,.100,-.020)
	lemon.rotation = Vector3(-.40,.14,-.21)
	_wedge(lemon,"LemonRind",.041,.012,_paint(Color(.86,.657,.104)), false)
	_wedge(lemon,"LemonFlesh",.035,.013,_paint(Color(.98,.816,.301)),true)
	var string_mat := _paint(Color(.71,.635,.44))
	_rod(cup,"TeaCordInside",Vector3(-.019,.061,.008),Vector3(-.016,.116,.036),.0015,string_mat)
	_rod(cup,"TeaCordOutside",Vector3(-.016,.116,.036),Vector3(-.024,.071,.052),.0014,string_mat)
	var flag := _box(cup,"TeaLabel",Vector3(.026,.021,.002),Vector3(-.024,.064,.053),_paint(Color(.54,.55,.35),PAPER))
	flag.rotation.z = -.2
	var bag := _box(cup,"TeaBag",Vector3(.026,.030,.012),Vector3(-.023,.072,.013),_paint(Color(.40,.32,.20),PAPER))
	bag.rotation.z = -.34
	return cup


func _wedge(at: Node3D, n: String, r: float, h: float, m: Material, seams: bool) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(10):
		var ax := PI * float(i)/10.
		var ay := PI * float(i+1)/10.
		var x := Vector2(r*cos(ax),r*sin(ax))
		var y := Vector2(r*cos(ay),r*sin(ay))
		for p in [Vector3(0,0,h),Vector3(y.x,y.y,h),Vector3(x.x,x.y,h),Vector3(0,0,0),Vector3(x.x,x.y,0),Vector3(y.x,y.y,0),Vector3(x.x,x.y,0),Vector3(y.x,y.y,0),Vector3(x.x,x.y,h),Vector3(y.x,y.y,0),Vector3(y.x,y.y,h),Vector3(x.x,x.y,h)]:
			surface.set_uv(Vector2(.5+p.x/(2.*r),p.y/r))
			surface.add_vertex(p)
		if seams and i%2==0 and i>0:
			_rod(at,"LemonPith",Vector3(0,0,h+.0005),Vector3(x.x,x.y,h+.0005),.00065,_paint(Color(.84,.765,.45)))
	surface.generate_normals()
	_model(at,n,surface.commit(),m,Vector3.ZERO)


func _build_schedule() -> void:
	var p := _paint(Color(.91,.85,.679),PAPER)
	var ink := _paint(Color(.39,.305,.241))
	var sheet := _box($Schedule,"SchedulePage",Vector3(.210,.002,.291),Vector3.ZERO,p)
	sheet.rotation.y = -.15
	for i in range(5):
		var width := .102 + .029 * sin(float(i)*5.)
		_box(sheet,"PencilWriting",Vector3(width,.0005,.0021),Vector3(-.018,.0013,-.085+float(i)*.034),ink)
	var fold := _box(sheet,"PaperCrease",Vector3(.205,.0007,.0011),Vector3(0,.0012,.038),_paint(Color(.70,.644,.53)))
	fold.rotation.y = .009
	var weight := _ellipsoid(sheet,"BrassPaperweight",Vector3(.057,.026,.057),Vector3(-.049,.014,-.093),_paint(Color(.39,.278,.13),IRON,null,.25))
	weight.rotation.z = .02


func _build_simmer() -> void:
	_pot_steam = Node3D.new()
	_pot_steam.position = $Pot.position + Vector3(0,.167*$Pot.scale.y,0)
	_simmer.position = _pot_steam.position
	var side_offset: Vector3 = $SidePot.position + Vector3(0,.167*$SidePot.scale.y,0) - _pot_steam.position
	add_child(_pot_steam)
	_steam(_pot_steam,Vector3(-.034,.167,.037),Vector2(.245,.43),.33,1.11)
	_steam(_pot_steam,Vector3(.076,.30,-.016),Vector2(.21,.51),.225,4.15)
	_steam(_pot_steam,side_offset + Vector3(-.039,.296,.011),Vector2(.116,.36),.205,2.42)
	var contents := Node3D.new()
	contents.position = _pot_steam.position
	add_child(contents)
	var liquid := _paint(Color(.26,.20,.134),FABRIC)
	liquid.roughness = .47
	_ellipsoid(contents,"Broth",Vector3(.275,.008,.275),Vector3(0,-.016,0),liquid,20)
	_ellipsoid(contents,"SideBroth",Vector3(.166,.007,.166),side_offset + Vector3(0,-.016,0),liquid,16)
	for i in range(9):
		var a := TAU * float(i)/9.
		var pos := Vector3(.11*sin(a),0,.11*cos(a))
		var holder := Node3D.new()
		holder.position = pos - Vector3(0,.014,0)
		contents.add_child(holder)
		_bubbles.append(_ellipsoid(holder,"SimmerBubble",Vector3(.018,.010,.018),Vector3.ZERO,liquid,7))
	_pot_steam.hide()


func _steam(at: Node3D, p: Vector3, extent: Vector2, strength: float, phase: float) -> void:
	var mesh := QuadMesh.new()
	mesh.size = extent
	var m := ShaderMaterial.new()
	m.shader = STEAM
	m.set_shader_parameter("wisp_phase",phase)
	m.set_shader_parameter("wisp_strength",strength)
	var wisp := _model(at,"SteamWisp",mesh,m,p)
	wisp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _rod(at: Node3D, n: String, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var shape := CylinderMesh.new()
	shape.height = a.distance_to(b)
	shape.top_radius = r
	shape.bottom_radius = r
	shape.radial_segments = 6
	shape.rings = 1
	var rod := _model(at,n,shape,m,(a+b)*.5)
	var direction := (b-a).normalized()
	var ref := Vector3.FORWARD if absf(direction.dot(Vector3.FORWARD)) < .88 else Vector3.RIGHT
	var side := direction.cross(ref).normalized()
	rod.basis = Basis(side,direction,side.cross(direction).normalized())
