extends Node3D
## Apartment-only choreography. Flow owns scene progression and exact dialogue.
const FITTINGS := preload("res://scenes/dreams/dream_0/door_fittings.gd")
const OPAQUE_FINISH := preload("res://scenes/dreams/dream_opaque_finish.gd")
const ACTOR := preload("res://scenes/dreams/snow_road/tableau_actor.gd")
const CRT := preload("res://scenes/dreams/dream_0/apartment_crt.gdshader")
const HAND_FINISH := preload("res://scenes/dreams/dream_0/handcrafted_finish.gdshader")
const DETAIL_FAMILIES := {
	"wood": [preload("res://assets/textures/finish_library/wood.png"), preload("res://assets/textures/final_world/dark_wood_n.png"), Vector2(2.8,5.0), 0.16, 0.86, 0.0],
	"cloth": [preload("res://assets/textures/psx_chapel_finish/linen.png"), preload("res://assets/textures/psx_chapel_finish/linen_n.png"), Vector2(4.2,4.2), 0.14, 0.95, 0.0],
	"leather": [preload("res://assets/textures/finish_library/leather.png"), preload("res://assets/textures/final_world/leather_n.png"), Vector2(4.2,4.2), 0.13, 0.88, 0.0],
	"mat": [preload("res://assets/textures/refboard_world/vestibule_woven_mat_color.png"), preload("res://assets/textures/refboard_world/vestibule_woven_mat_n.png"), Vector2(2.35,2.35), 0.26, 0.97, 0.0],
	"paper": [preload("res://assets/textures/finish_library/paper.png"), null, Vector2(6.5,6.5), 0.0, 0.97, 0.0],
	"paint": [preload("res://assets/textures/refboard_world/shower_glaze_color_roughness.png"), preload("res://assets/textures/refboard_world/shower_glaze_n.png"), Vector2(6.6,6.6), 0.075, 0.78, 0.0],
	"metal": [preload("res://assets/textures/finish_library/tin.png"), preload("res://assets/textures/final_world/tin_n.png"), Vector2(7.0,7.0), 0.095, 0.74, 0.16],
}
const PHOTO := preload("res://scenes/dreams/dream_0/faded_photo.gdshader")
const BILL := preload("res://assets/dream1_apartment/fictional_note.png")
const BLOCKS := [
	preload("res://assets/dream1_apartment/toy_red_cube.glb"),
	preload("res://assets/dream1_apartment/toy_yellow_roof.glb"),
	preload("res://assets/dream1_apartment/toy_blue_arch.glb")
]
@onready var _wife: Node3D = $Family/Wife
@onready var _wife_path: Path3D = $WifePath
@onready var _tv_key: SpotLight3D = $TV/TVFill
@onready var _tv_spill: OmniLight3D = $TV/ScreenEdge
@onready var _rug_bounce: OmniLight3D = $RoomBounce
var _walking_tween: Tween
var _tv_clock := 0.0
var _detail_materials: Dictionary = {}


func _ready() -> void:
	_build_actor_attached(_wife, 0)
	var child: Node3D = $Family/Child
	_build_actor_attached(child, 1)
	_light_crt()
	_finish_dresser_lamp()
	FITTINGS.padded_47($ExitDoor/DoorModel)
	_bill_face()
	_accessories()


func _build_actor_attached(actor: Node3D, kind: int) -> void:
	# The authored marker is separate from its visual rig, so tools/flow can
	# address it without depending on the individual animated limbs.
	var rig := ACTOR.new()
	rig.name = "Actor"
	rig.apartment_pose = "liza_neutral" if kind == 0 else "girl_home"
	if kind == 1:
		rig.scale = Vector3.ONE * 1.30
	rig.stage_locked_facing = false
	actor.add_child(rig)


func play_wife_entrance() -> Tween:
	if _walking_tween and _walking_tween.is_valid():
		_walking_tween.kill()
	_wife.show()
	_wife.get_node("Actor").set("gesture_body", .015)
	_move_wife(0.0)
	_walking_tween = create_tween()
	_walking_tween.tween_method(_move_wife, 0.0, 1.0, 2.48).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_walking_tween.finished.connect(func() -> void:
		var actor := _wife.get_node("Actor")
		actor.set("gesture_body",0.0)
		actor.set("gait_weight",0.0)
	)
	return _walking_tween


func _move_wife(ratio: float) -> void:
	_wife.get_node("Actor").set("gait_weight",smoothstep(0.,.16,ratio)*(1.-smoothstep(.72,1.,ratio)))
	var span := _wife_path.curve.get_baked_length()
	var family := _wife.get_parent_node_3d()
	# Convert the curve from its own local frame into the actor's parent.
	# A layout edit to Apartment, WifePath or Family must move both together.
	_wife.position = family.to_local(_wife_path.to_global(_wife_path.curve.sample_baked(ratio * span)))
	var next := family.to_local(_wife_path.to_global(_wife_path.curve.sample_baked(minf(1.0, ratio + .045) * span)))
	var route := next - _wife.position
	var toward := family.to_local($SofaView.global_position) - _wife.position
	var approach_yaw := atan2(route.x, route.z) if route.length_squared() > .00001 else atan2(toward.x, toward.z)
	_wife.rotation.y = lerp_angle(approach_yaw, atan2(toward.x, toward.z), smoothstep(.68, 1.0, ratio))


func wife_gesture() -> void:
	var actor := _wife.get_node("Actor")
	var gesture := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	gesture.tween_property(actor,"gesture_arm",.12,.28)
	gesture.tween_property(actor,"look_beat",.036,.18)
	gesture.chain().tween_property(actor,"gesture_arm",0.0,.46).set_trans(Tween.TRANS_SINE)
	gesture.parallel().tween_property(actor,"look_beat",0.0,.32).set_delay(.09)


func _finish_dresser_lamp() -> void:
	# Do not edit the external mesh or its shared rectory palette.
	for mesh: MeshInstance3D in $DresserReadingLamp.find_children("*","MeshInstance3D",true,false):
		for i in mesh.mesh.get_surface_count():
			var source := mesh.get_active_material(i) as BaseMaterial3D
			if source and source.albedo_texture:
				var lamp := ShaderMaterial.new()
				lamp.shader = preload("res://scenes/dreams/dream_0/dresser_lamp.gdshader")
				lamp.set_shader_parameter("original",source.albedo_texture)
				lamp.set_shader_parameter("fabric", preload("res://assets/textures/dream_opaque/Fabric036.png"))
				mesh.set_surface_override_material(i,lamp)


func _light_crt() -> void:
	var body: MeshInstance3D = $TV/CabinetModel as MeshInstance3D
	if not body:
		for candidate in $TV/CabinetModel.find_children("*", "MeshInstance3D", true, false):
			if candidate.mesh:
				_enable_crt(candidate)
		return
	_enable_crt(body)


func _enable_crt(body: MeshInstance3D) -> void:
	if not body.mesh:
		return
	for i in body.mesh.get_surface_count():
		var material := body.get_active_material(i)
		if material and "screen_crt" in material.resource_name.to_lower():
			var new_mat := ShaderMaterial.new()
			new_mat.shader = CRT
			body.set_surface_override_material(i, new_mat)


func _bill_face() -> void:
	var pile := $Cash as StaticBody3D
	# Offset individual paper cuts around the band, but leave CashTarget,
	# printed denomination and detection point on the fitted scene anchor.
	$Cash/StackBottom.hide()
	$Cash/StackTop.hide()
	var cream := OPAQUE_FINISH.note_edge(Color("#bcb293"))
	var brown := OPAQUE_FINISH.note_edge(Color("#998e71"))
	for i in 5:
		var leaf := MeshInstance3D.new()
		leaf.name = "PaperEdge%d" % i
		var cut := BoxMesh.new()
		cut.size = Vector3(.117-.0018*i,.0029,.183-.0022*i)
		cut.material = brown if i%2 == 0 else cream
		leaf.mesh = cut
		leaf.position = Vector3(.003+.0024*sin(i*1.58), -.0275+.00345*i, .0022*cos(i*1.49))
		leaf.rotation.y = .029*cos(i*1.69) if i < 4 else 0.0
		pile.add_child(leaf)
	var shadow := MeshInstance3D.new()
	shadow.name = "PaperContact"
	var patch := QuadMesh.new()
	patch.size = Vector2(.16,.224)
	var fade := GradientTexture2D.new()
	fade.gradient = Gradient.new()
	fade.gradient.colors = PackedColorArray([Color(.14,.08,.04,.53),Color(.14,.08,.04,0.)])
	fade.gradient.offsets = PackedFloat32Array([.44,1.0])
	fade.fill = GradientTexture2D.FILL_RADIAL
	fade.fill_from = Vector2(.5,.5)
	fade.fill_to = Vector2(.98,.5)
	var shade := StandardMaterial3D.new()
	shade.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	shade.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shade.albedo_texture = fade
	patch.material = shade
	shadow.mesh = patch
	shadow.rotation.x = -PI*.5
	shadow.position = Vector3(0,-.0304,0)
	shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pile.add_child(shadow)

	var face := MeshInstance3D.new()
	face.name = "PrintedPaper"
	var quad := QuadMesh.new()
	quad.size = Vector2(.109,.173)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = BILL
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	mat.roughness = .97
	mat.metallic_specular = .17
	mat.albedo_color = Color(1.07,1.03,.97)
	quad.material = mat
	face.mesh = quad
	$Cash.add_child(face)
	face.position = Vector3(.003,-.0118,0)
	face.rotation.x = -PI*.5


func _accessories() -> void:
	var rug := $Rug as Node3D
	var toys := Node3D.new()
	toys.name = "WoodenBlocks"
	rug.get_parent().add_child(toys)
	toys.position = Vector3(.28,.016,-.38)
	var offsets := [Vector3(-.147,0,.096), Vector3(.061,0,-.17), Vector3(-.177,0,-.15)]
	for i in BLOCKS.size():
		var piece := BLOCKS[i].instantiate() as Node3D
		piece.name = "Toy%d" % i
		toys.add_child(piece)
		piece.position = offsets[i]
		piece.rotation.y = -.16 + float(i) * .48
		OPAQUE_FINISH.painted_toy(piece)
	var pale := Color("#ada28d")
	_small_box(self,"WallSocket",Vector3(.110,.072,.012),Vector3(-1.63,.36,-2.082),pale)
	_small_box(self,"HallSwitch",Vector3(.012,.098,.084),Vector3(4.114,1.29,-1.47),pale)
	for i in range(2):
		_small_box(self,"WallSocketHole%d" % i,Vector3(.012,.012,.006),Vector3(-1.65+.032*i,.36,-2.072),Color("#443932"))
	_small_box(self,"FamilyFrame",Vector3(.277,.324,.047),Vector3(-1.52,1.52,-2.066),Color("#564436"))
	_small_box(self,"PhotoPaper",Vector3(.205,.256,.008),Vector3(-1.52,1.52,-2.036),Color("#b7a48e"))
	_hang_photo()
	_small_box(self,"CalendarCard",Vector3(.209,.286,.011),Vector3(.54,1.37,-2.076),Color("#c1ab8b"))
	_small_box(self,"CalendarBanner",Vector3(.187,.064,.008),Vector3(.54,1.47,-2.063),Color("#a36c60"))
	for i in range(4):
		_small_box(self,"CalendarRule%d" % i,Vector3(.146,.003,.007),Vector3(.54,1.381-float(i)*.029,-2.062),Color("#8b795f"))
	for i in range(2):
		_set_shoe(i,Vector3(3.98,.0,.73+.24*i),-.4+.7*i)


	# The bookshelf, TV lead and worn jackets collect around places of use.
	var walnut := Color("523827")
	for j in 2:
		_small_box(self,"Shelf",Vector3(1.32,.048,.25),Vector3(-1.85,.68+j*.44,-1.948),walnut)
		_small_box(self,"SidePanel",Vector3(.046,1.14,.25),Vector3(-2.49+j*1.28,.57,-1.948),walnut)
	_small_box(self,"LowerDoors",Vector3(1.24,.625,.23),Vector3(-1.85,.33,-1.946),Color("714930"))
	var bindings := [Color("65433a"),Color("38423b"),Color("a0835f"),Color("4d5058")]
	for i in 11:
		var height := .21+.026*(i%4)
		var at := Vector3(-2.405+i*.056,.705+height*.5,-1.92)
		var lean := -.15 if i == 10 else 0.0
		_small_box(self,"Volume",Vector3(.053,height,.16),at,bindings[i%4],Vector3(0,0,lean))
		var stamp := Vector3(.037,.009,.004) if i%3 == 0 else Vector3(.027,.019,.004)
		_small_box(self,"Foil",stamp,at+Vector3(0,.043+.021*(i%3),.082),pale.darkened(.11*(i%3)),Vector3(0,0,lean))
	for i in 3:
		_small_box(self,"Cassette",Vector3(.213,.028,.126),Vector3(-1.44,.72+i*.03,-1.916),Color("292830"),Vector3(0,.11*i,0))
	_small_box(self,"CassetteLabel",Vector3(.144,.002,.061),Vector3(-1.44,.797,-1.916),Color("#878277"),Vector3(0,.22,0))
	for side in [-1,1]:
		_small_box(self,"CassetteSpool",Vector3(.027,.002,.018),Vector3(-1.44+.043*side,.799,-1.914),Color("#3b3934"),Vector3(0,.22,0))
	_small_box(self,"TVLead",Vector3(.66,.013,.013),Vector3(-.22,.14,-2.054),Color("27231f"))
	_small_box(self,"LeadDrop",Vector3(.013,.28,.013),Vector3(.11,.274,-2.054),Color("27231f"))
	_small_box(self,"Outlet",Vector3(.088,.08,.026),Vector3(.11,.406,-2.064),pale)
	# Pleated curtains and entryway runner.
	for side in [-1,1]:
		for i in 8:
			_small_box(self,"Curtain",Vector3(.036,2.19,.083),Vector3(-2.30+.033*(i%2),1.27,-.18+side*(.67+.063*i)),Color("7c6451").darkened(.14*(i%2)),Vector3(0,.51*side,0))
	_small_box(self,"CurtainRod",Vector3(.046,.046,2.48),Vector3(-2.30,2.4,-.18),walnut)
	_small_box(self,"DoorMat",Vector3(.84,.012,.55),Vector3(3.36,.008,1.48),Color("463c34"))
	for i in 7:
		_small_box(self,"WovenStripe",Vector3(.79,.003,.017),Vector3(3.36,.015,1.26+i*.069),Color("715644"))
	_small_box(self,"KeyShelf",Vector3(.18,.036,.56),Vector3(4.025,1.49,.03),walnut)
	for i in 3:
		_small_box(self,"Hook",Vector3(.06,.088,.023),Vector3(4.07,1.43,-.14+i*.16),pale)
	for i in 2:
		_small_box(self,"Scarf",Vector3(.046,.69-.1*i,.104),Vector3(4.015,1.11+.05*i,.135+.09*i),Color("6c3937").darkened(i*.18))
	_small_box(self,"Letter",Vector3(.19,.006,.112),Vector3(3.963,.852,-.665),pale,Vector3(0,.12,0))


func _hang_photo() -> void:
	var picture := MeshInstance3D.new()
	var print_mesh := QuadMesh.new()
	print_mesh.size = Vector2(.175,.201)
	var tint := ShaderMaterial.new()
	tint.shader = PHOTO
	tint.set_shader_parameter("print_texture", preload("res://assets/dream3/family_print.res"))
	print_mesh.material = tint
	picture.name = "FadedPhoto"
	picture.mesh = print_mesh
	picture.position = Vector3(-1.52,1.528,-2.030)
	add_child(picture)


func _set_shoe(index: int, at: Vector3, facing: float) -> void:
	# Same small footsteps by the wall; distinguish tongue, rounded toe and sole
	# instead of two rectangular blocks. Purely visual (no new trip hazard).
	var shoe := Node3D.new()
	shoe.name = "Shoe%d" % index
	shoe.position = at
	shoe.rotation.y = facing
	add_child(shoe)
	for part in [
		[Vector3(.118,.026,.248),Vector3(0,.018,0),Color("#352e29")],
		[Vector3(.108,.062,.226),Vector3(0,.042,0),Color("#51473d")],
		[Vector3(.096,.065,.107),Vector3(0,.064,-.05),Color("#454038")],
	]:
		var bubble := SphereMesh.new()
		bubble.radius = .5
		bubble.height = 1.0
		bubble.radial_segments = 9
		bubble.rings = 4
		bubble.material = _detail_finish("Shoe",part[2])
		var piece := MeshInstance3D.new()
		piece.mesh = bubble
		piece.scale = part[0]
		piece.position = part[1]
		shoe.add_child(piece)


func _small_box(parent: Node3D,label: String,size: Vector3,at: Vector3,tint: Color,rot := Vector3.ZERO) -> void:
	var item := MeshInstance3D.new()
	item.name = label
	var box := BoxMesh.new()
	box.size = size
	box.material = _detail_finish(label, tint)
	item.mesh = box
	parent.add_child(item)
	item.position = at
	item.rotation = rot

func _detail_finish(label: String, tint: Color) -> Material:
	var profile := "paint"
	if label in ["FamilyFrame", "LowerDoors", "Shelf", "SidePanel", "KeyShelf", "CurtainRod"]:
		profile = "wood"
	elif label == "DoorMat":
		profile = "mat"
	elif label.begins_with("Shoe"):
		profile = "leather"
	elif label in ["Curtain", "WovenStripe", "Scarf", "Volume"]:
		profile = "cloth"
	elif label in ["PhotoPaper", "FadedPhoto", "CalendarCard", "CalendarBanner", "Letter"] or label.begins_with("CalendarRule"):
		profile = "paper"
	elif label == "Hook" or label == "Foil":
		profile = "metal"
	var key := profile + ":" + tint.to_html()
	if not _detail_materials.has(key):
		var props: Array = DETAIL_FAMILIES[profile]
		var material := ShaderMaterial.new()
		material.shader = HAND_FINISH
		material.set_shader_parameter(&"finish_tex", props[0])
		material.set_shader_parameter(&"relief_tex", props[1])
		material.set_shader_parameter(&"tiling", props[2])
		material.set_shader_parameter(&"relief", props[3])
		material.set_shader_parameter(&"matte", props[4])
		material.set_shader_parameter(&"metal", props[5])
		material.set_shader_parameter(&"base_tone", tint)
		material.set_shader_parameter(&"grain", 0.88)
		_detail_materials[key] = material
	return _detail_materials[key]


func _process(delta: float) -> void:
	_tv_clock += delta
	# Slow irregular scene changes. All three pools follow the same phosphor
	# envelope; the fixtures and the global exposure do not flicker.
	var power := 1.0 + .046 * sin(_tv_clock * 2.7) + .023 * sin(_tv_clock * 6.1)
	_tv_key.light_energy = 1.32 * power
	_tv_spill.light_energy = .29 * power
	_rug_bounce.light_energy = .21 * power
