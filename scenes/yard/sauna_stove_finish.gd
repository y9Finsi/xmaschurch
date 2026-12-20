@tool
extends Node3D
## The authored cast body has no UVs. Use paired metric projected finishes only
## on the iron and latch; the light and ember geometry belong to the scene.
const IRON := preload("res://assets/materials/finish_library/forged_iron.tres")
const BRONZE := preload("res://assets/materials/finish_library/patinated_bronze.tres")

func _ready() -> void:
	var cast := IRON.duplicate() as ShaderMaterial
	cast.set_shader_parameter("tint",Color(.66,.672,.686,1.0))
	cast.set_shader_parameter("roughness_floor",.71)
	cast.set_shader_parameter("repeats_per_metre",Vector2(2.35,2.35))
	cast.set_shader_parameter("finish_specular",.39)
	cast.set_shader_parameter("relief_strength",.14)
	var latch := BRONZE.duplicate() as ShaderMaterial
	latch.set_shader_parameter("tint",Color(.86,.77,.60,1.0))
	latch.set_shader_parameter("roughness_floor",.43)
	latch.set_shader_parameter("finish_metallic",.68)
	latch.set_shader_parameter("finish_specular",.47)
	for child in find_children("*","MeshInstance3D",true,false):
		var view := child as MeshInstance3D
		if not view.mesh:
			continue
		for i in view.mesh.get_surface_count():
			var source := view.get_active_material(i) as BaseMaterial3D
			if source and not source.emission_enabled:
				view.set_surface_override_material(i,latch if view.name.ends_with("_brass") else cast)
