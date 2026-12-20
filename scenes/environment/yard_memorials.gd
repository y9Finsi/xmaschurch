@tool
extends Node3D
## CC0 hand-painted cemetery kit. Footings follow the actual stone work.
const GRAVE_CROSS := preload("res://assets/models/obviously_dracula_cemetery/grave_cross.glb")
const GRAVE_ROUND := preload("res://assets/models/obviously_dracula_cemetery/grave_round.glb")
const GRAVE_SLAB := preload("res://assets/models/obviously_dracula_cemetery/grave_slab.glb")
const GRAVE_WORN := preload("res://assets/models/obviously_dracula_cemetery/grave_worn.glb")
const GRAVE_CROWN := preload("res://assets/models/obviously_dracula_cemetery/grave_crown.glb")
const GRAVE_LEDGER := preload("res://assets/models/obviously_dracula_cemetery/grave_ledger.glb")
const FINISH := preload("res://assets/shaders/yard_atlas_finish.gdshader")
const MODELS := [GRAVE_CROSS, GRAVE_SLAB, GRAVE_ROUND, GRAVE_WORN, GRAVE_CROWN, GRAVE_ROUND, GRAVE_SLAB, GRAVE_CROSS]
const SIZES := [Vector3(.61,.99,.32),Vector3(.57,.74,.23),Vector3(.66,.84,.24),Vector3(.59,.71,.28),
	Vector3(.66,.89,.30),Vector3(.58,.78,.24),Vector3(.54,.81,.26),Vector3(.59,1.01,.31)]
var include_family := true
var material_cache := {}
var _model_meshes := {}


func _ready() -> void:
	for i in 8:
		var p := Vector3(-17.8 + 2.0 * (i % 2), -.17, -5.0 - 2.05 * floori(i / 2.0) + .24 * sin(i * 3.4))
		var plot := Node3D.new()
		plot.name = "Plot %d" % (i + 1)
		add_child(plot)
		plot.position = p
		plot.rotation.y = .09 * sin(i * 4.1)
		var base := _put(plot, [GRAVE_LEDGER,GRAVE_WORN,GRAVE_LEDGER,GRAVE_ROUND][i%4], "Weathered base", Vector3(0,0,.29), Vector3(.69,.48,.96))
		_bed_and_fit(base)
		var headstone := _put(plot, MODELS[i], "Hand-painted headstone", Vector3(0,.26,-.043), SIZES[i])
		_fit_stone(headstone, false)
	if not include_family:
		return
	var family := Node3D.new()
	family.name = "Family memorial, CC0 kit"
	add_child(family)
	family.position = Vector3(-17.58,-.17,-14.1)
	_bed_and_fit(_put(family, GRAVE_LEDGER, "Family base", Vector3.ZERO, Vector3(1.18,.42,.79)))
	_fit_stone(_put(family, GRAVE_CROWN, "Family headstone", Vector3(0,.28,-.09), Vector3(.99,.96,.51)), false)


func _put(parent: Node3D, source: PackedScene, label: String, offset: Vector3, size: Vector3) -> MeshInstance3D:
	if not _model_meshes.has(source):
		var temporary := source.instantiate()
		var first := temporary if temporary is MeshInstance3D else temporary.find_children("*","MeshInstance3D",true,false)[0]
		_model_meshes[source] = first.mesh
		temporary.free()
	var mesh: Mesh = _model_meshes[source]
	var tint: Material
	var original := mesh.surface_get_material(0) as StandardMaterial3D
	if original and original.albedo_texture:
		if not material_cache.has(original.albedo_texture):
			var carved := ShaderMaterial.new()
			carved.shader = FINISH
			carved.set_shader_parameter("source_atlas", original.albedo_texture)
			carved.set_shader_parameter("tint", Color("#c4c5c5"))
			carved.set_shader_parameter("finish_roughness", .96)
			carved.set_shader_parameter("relief_strength", .0)
			carved.set_shader_parameter("stone_contact", .18)
			carved.set_shader_parameter("footing_wetness", .72)
			carved.set_shader_parameter("ground_level",global_position.y-.2)
			carved.set_shader_parameter("frost_amount", .16)
			carved.set_shader_parameter("sky_bounce", .17)
			material_cache[original.albedo_texture] = carved
		tint = material_cache[original.albedo_texture]
	var model := MeshInstance3D.new()
	model.name = label
	model.mesh = mesh
	model.material_override = tint
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(model)
	model.position = offset
	model.scale = size

	return model


func _bed_and_fit(model: MeshInstance3D) -> void:
	# The cemetery is on the flat authored apron (-.20 world Y). Bury the
	# irregular bottom just below the snow; keep the visible stone support.
	var bounds: AABB = model.transform * model.get_aabb()
	model.position.y -= bounds.position.y + model.get_parent().position.y + .218
	_fit_stone(model, true)


func _fit_stone(model: MeshInstance3D, low: bool) -> void:
	var bounds: AABB = model.transform * model.get_aabb()
	var anchor := StaticBody3D.new()
	anchor.name = "Stone footing" if low else "Marker stone collision"
	anchor.position = bounds.get_center()
	var box := BoxShape3D.new()
	var shrink := Vector3(.94, .96, .96) if low else Vector3(.86, .92, .91)
	box.size = bounds.size * shrink
	var bound := CollisionShape3D.new()
	bound.shape = box
	anchor.add_child(bound)
	model.get_parent().add_child(anchor)
