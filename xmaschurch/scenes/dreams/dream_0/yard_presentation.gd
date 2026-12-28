extends Node3D
## Presentation light/ground state only. Flow exclusively owns sequence and input.
const REMOTE_SKYLINE := preload("res://scenes/dreams/dream_0/remote_estate_lod.gd")
const FITTINGS := preload("res://scenes/dreams/dream_0/door_fittings.gd")
const SNOW_EDGE := preload("res://scenes/dreams/dream_0/snow_edges.gd")
const GARAGE_STEEL := preload("res://assets/materials/refboard_b4/iron_sheet.tres")
const SNOW_FINISH := preload("res://assets/materials/grounds/snow.tres")

@onready var _hum: AudioStreamPlayer3D = $Lamp/Hum
@onready var _snow: GeometryInstance3D = $SnowGround/Surface
var _after_garage := false
var _shop_emitters: Array[StandardMaterial3D] = []
var _remote_skyline := REMOTE_SKYLINE.new()


func _ready() -> void:
	_configure_southern_skyline()
	_shape_garage_snow($Residential/Garages/RustyClosedRow/RoofSnow, .0)
	_shape_garage_snow($Residential/Garages/NearRow/Snow, 2.76)
	_dress_door_hardware()
	_oxidized_garage_interior()
	var berm := MeshInstance3D.new()
	berm.name = "BrushedSnowEdge"
	berm.position.y = -$Bottle.position.y
	berm.mesh = SNOW_EDGE.dig_berm()
	berm.material_override = _snow.get_active_material(0)
	berm.set_instance_shader_parameter(&"after_garage", 1.0)
	berm.set_instance_shader_parameter(&"bottle_dug", .50)
	$Bottle.add_child(berm)
	# Keep the artist's photos on the facade. Only the textured entrance,
	# display windows and sign get their own light response between states.
	for child: Node in $Shop/PiaterochkaFacade.find_children("*", "MeshInstance3D", true, false):
		var part := child as MeshInstance3D
		for surface in part.mesh.get_surface_count():
			var original := part.get_active_material(surface) as StandardMaterial3D
			if original == null or original.albedo_texture == null:
				continue
			var key := original.resource_name
			if key not in ["Piaterochka5", "Piaterochka6", "Piaterochka8", "Piaterochka9"]:
				continue
			var material := original.duplicate() as StandardMaterial3D
			if key in ["Piaterochka5","Piaterochka6"]:
				material.roughness = .83
				material.metallic_specular = .20
			material.emission_enabled = true
			material.emission_texture = material.albedo_texture
			material.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
			material.emission = Color.WHITE
			material.emission_energy_multiplier = 0.26 if key == "Piaterochka8" else 0.18
			part.set_surface_override_material(surface, material)
			_shop_emitters.append(material)


func _configure_southern_skyline() -> void:
	# The B package physically moves the four distant silhouettes beyond
	# the clearing and keeps a fixed forest screen. Retire the old
	# distance-triggered disappearance for these four background houses.
	for name: String in ["FarSouthWestTower", "FarSouthEastTower", "SouthMoonWest", "SouthMoonEast"]:
		var tower := get_node_or_null("Estate/" + name) as Node3D
		if tower == null:
			continue
		for detail in tower.find_children("*", "GeometryInstance3D", true, false):
			var visual := detail as GeometryInstance3D
			visual.visibility_range_begin = 0.0
			visual.visibility_range_begin_margin = 0.0
			visual.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	_remote_skyline.configure($Estate)
	set_meta("remote_estate_lod", _remote_skyline.report())


## In-session comparison only. No gameplay calls, geometry remains in scene.
func set_remote_skyline_optimized_for_qa(active: bool) -> void:
	_remote_skyline.set_optimized(active)
	set_meta("remote_estate_lod", _remote_skyline.report())


func get_remote_skyline_lod_report() -> Dictionary:
	return _remote_skyline.report()


func _dress_door_hardware() -> void:
	var bay := $Residential/Garages/OpenTransitionBay/AbandonedSovietGarage
	# Fit the strip at the free end in hinge-space, so old rotations,
	# actor positions and WhitePortal stay on the same world anchors.
	for key: String in ["LeftHinge","RightHinge"]:
		var hinge := bay.get_node_or_null(key) as Node3D
		if not hinge:
			continue
		FITTINGS.garage_leaf(hinge,key == "LeftHinge")
	for row: Node3D in [$Residential/Garages/RustyClosedRow,$Residential/Garages/NearRow]:
		for x: float in [-4.81,-1.61,1.61,4.81]:
			FITTINGS.bow(row,Vector3(x,1.10,-.160 if x<0.0 else -.205),0.0,true)
	# The store's photographic entrance sits at z=.843 relative to Shop,
	# established from the imported entrance plane. It stays a static facade.
	for x: float in [3.39,3.735]:
		FITTINGS.bow($Shop,Vector3(x,1.48,.843),0.0)


func _oxidized_garage_interior() -> void:
	# The crimped roof is raw and oxidised, not the painted/graffitied leaves.
	# Preserve the sealed back, every mural, and the scripted portal.
	var roof := $Residential/Garages/OpenTransitionBay/AbandonedSovietGarage.get_node_or_null("RustedRoof") as MeshInstance3D
	if not roof or not roof.mesh:
		return
	var sheet := GARAGE_STEEL.duplicate() as ShaderMaterial
	sheet.set_shader_parameter("tone", Color(.84,.80,.76))
	for i in roof.mesh.get_surface_count():
		roof.set_surface_override_material(i,sheet)


func _shape_garage_snow(cap: MeshInstance3D, seed: float) -> void:
	cap.mesh = SNOW_EDGE.roof(seed)
	cap.material_override = SNOW_FINISH


func show_disturbed_snow() -> void:
	_snow.set_instance_shader_parameter(&"bottle_dug", 1.0)


func transition_after_garage() -> void:
	if _after_garage:
		return
	_after_garage = true
	# World activation belongs exclusively to Dream0Flow. Keep houses,
	# entrance, arch, yards, garage shell and all stable collisions alive.
	_snow.set_instance_shader_parameter(&"after_garage", 1.0)
	# The same fixture and windows stay in place, but the store is no longer
	# inhabited. Keep only overhang light and cold reflection on the glass.
	$DriftLight.show()
	$Shop/ShopFrontWash.light_energy = 0.89
	$Shop/VestibuleSpill.light_energy = 0.42
	$Shop/WindowSpill.light_energy = 0.0
	$Shop/WindowSpill.hide()
	for material in _shop_emitters:
		material.emission_energy_multiplier = 0.065 if material.resource_name == "Piaterochka8" else 0.022
	var loop := _hum.stream.duplicate() as AudioStreamOggVorbis
	if loop:
		loop.loop = true
		_hum.stream = loop
		if not _hum.playing:
			_hum.play()
