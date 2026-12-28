@tool
extends Node3D

const WOOD := preload("res://assets/materials/close_finishes/atlas_wood.gdshader")
const NORMAL_GL := preload("res://assets/models/dream_1_finale/wooden_chair_Wood052_1K-JPG_NormalGL.png")
const ROUGHNESS := preload("res://assets/models/dream_1_finale/wooden_chair_Wood052_1K-JPG_Roughness.png")
const PARISH_SHADER := preload("res://assets/materials/temple_structure/parish_pew_atlas.gdshader")
const PARISH_SCAN := preload("res://assets/textures/parish_detail_2026/parish_oak_color_rough.png")
const PARISH_RELIEF := preload("res://assets/textures/parish_detail_2026/parish_oak_normal.png")
const PARISH_DATA := preload("res://assets/textures/parish_detail_2026/parish_oak_orm.png")

@export var source_material: StringName = &"props"
@export var vertex_tint := true
@export var parish_pew_finish := false
static var _finishes: Dictionary = {}


func _ready() -> void:
	for item in find_children("*", "MeshInstance3D", true, false):
		var part := item as MeshInstance3D
		if not part.mesh or part.material_override:
			continue
		for surface in part.mesh.get_surface_count():
			if part.get_surface_override_material(surface):
				continue
			var original := part.mesh.surface_get_material(surface) as StandardMaterial3D
			if not original or original.resource_name != source_material or not original.albedo_texture:
				continue
			var vertical := String(part.name).begins_with("Leg")
			var key := [original.albedo_texture, original.albedo_color, vertex_tint, vertical, original.cull_mode, parish_pew_finish]
			if not _finishes.has(key):
				var mat := ShaderMaterial.new()
				mat.shader = PARISH_SHADER if parish_pew_finish else WOOD
				mat.set_shader_parameter("atlas", original.albedo_texture)
				mat.set_shader_parameter("atlas_tint", original.albedo_color)
				mat.set_shader_parameter("vertex_tint", vertex_tint)
				mat.set_shader_parameter("cull_back_faces", original.cull_mode == BaseMaterial3D.CULL_BACK)
				mat.set_shader_parameter("grain_along_vertical", vertical)
				mat.set_shader_parameter("timber_normal", PARISH_RELIEF if parish_pew_finish else NORMAL_GL)
				if parish_pew_finish:
					mat.set_shader_parameter("timber_scan",PARISH_SCAN)
					mat.set_shader_parameter("timber_data",PARISH_DATA)
				mat.set_shader_parameter("timber_roughness", ROUGHNESS)
				mat.set_shader_parameter("roughness_bias", .79 if vertex_tint else .83)
				mat.set_shader_parameter("bump_amount", .24 if vertex_tint else .29)
				_finishes[key] = mat
			part.set_surface_override_material(surface, _finishes[key])
