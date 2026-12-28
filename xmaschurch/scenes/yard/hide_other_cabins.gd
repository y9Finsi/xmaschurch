@tool
extends Node3D

## Оставляет видимой только Cabin One из Three Izba Cabins.fbx (работает и в редакторе!).

const UV_RELIEF := preload("res://assets/materials/finish_library/cabin_opaque_relief.gdshader")
const LOG_RELIEF := preload("res://assets/textures/sauna/Log Wall NM.png")
const WORN_RELIEF := preload("res://assets/textures/sauna/Worn Wood NM.png")
const ROUGH_RELIEF := preload("res://assets/textures/sauna/Rough Wood NM.png")
const ROOF_RELIEF := preload("res://assets/textures/sauna/Thatched Roof NM.png")
const PLANK_RELIEF := preload("res://assets/textures/sauna/Weathered Brown Planks NM.png")


func _ready() -> void:
	for child in find_children("*", "MeshInstance3D", true, false):
		child.visible = (child.name == "Cabin One")
		if child.visible:
			_bind_cabin_relief(child as MeshInstance3D)


func _bind_cabin_relief(model: MeshInstance3D) -> void:
	if not model.mesh:
		return
	for surface in model.mesh.get_surface_count():
		var current := model.mesh.surface_get_material(surface) as StandardMaterial3D
		if not current:
			continue
		if not current.albedo_texture:
			continue
		var normal_map: Texture2D
		var micro_depth := .24
		var grain_size := Vector2(1.24,.47)
		var recover_uv := true
		match current.resource_name:
			"Log Wall":
				normal_map = LOG_RELIEF
				micro_depth = .40
			"Worn Wood":
				normal_map = WORN_RELIEF
				micro_depth = .27
			"Rough Wood":
				normal_map = ROUGH_RELIEF
			"Weathered Planks":
				normal_map = PLANK_RELIEF
				micro_depth = .32
			"Thatched Roof":
				normal_map = ROOF_RELIEF
				micro_depth = .28
				grain_size = Vector2(1.05,1.05)
			"Window Hatch":
				# The hatch has one painted RGB image rather than a matched relief.
				# Use wood micro-grain only, not fake relief of the painted ornament.
				normal_map = WORN_RELIEF
				micro_depth = .105
				recover_uv = false
			_: continue
		if current.resource_name == "Thatched Roof":
			var roof := ShaderMaterial.new()
			roof.shader = preload("res://assets/materials/finish_library/bath_roof_frost.gdshader")
			roof.set_shader_parameter("roof_color", current.albedo_texture)
			roof.set_shader_parameter("roof_normal", ROOF_RELIEF)
			roof.set_shader_parameter("snow_color", preload("res://assets/textures/finish_library/slush.png"))
			roof.set_shader_parameter("snow_normal", preload("res://assets/textures/final_world/slush_n.png"))
			model.set_surface_override_material(surface,roof)
			continue
		if current.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		var layer := ShaderMaterial.new()
		layer.shader = UV_RELIEF
		layer.set_shader_parameter("cabin_color", current.albedo_texture)
		layer.set_shader_parameter("cabin_normal", normal_map)
		layer.set_shader_parameter("tint", current.albedo_color)
		layer.set_shader_parameter("rough", clampf(current.roughness,.86,.98))
		layer.set_shader_parameter("metal", current.metallic)
		layer.set_shader_parameter("spec", minf(current.metallic_specular,.27))
		layer.set_shader_parameter("depth", micro_depth)
		layer.set_shader_parameter("weather_exposed", true)
		layer.set_shader_parameter("grain_size", grain_size)
		layer.set_shader_parameter("recover_uv", recover_uv)
		layer.set_shader_parameter("metric_detail_only", current.resource_name == "Window Hatch")
		model.set_surface_override_material(surface, layer)
