@tool
extends Node3D
## Resurface the modeled tiles, joints and tin riser without touching the
## shower geometry, moulding or adjacency to the baked grime modules.
const TILE := preload("res://assets/materials/refboard_b4/shower_glaze.gdshader")
const SURFACE := preload("res://assets/textures/refboard_world/shower_glaze_color_roughness.png")
const RELIEF := preload("res://assets/textures/refboard_world/shower_glaze_n.png")
const GROUT := preload("res://assets/materials/finish_library/old_grout.tres")
const RISER_METAL := preload("res://assets/materials/interior_prop_fits/shower_aged_tin.tres")


func _ready() -> void:
	var ceramic := ShaderMaterial.new()
	ceramic.shader = TILE
	ceramic.set_shader_parameter("surface_map",SURFACE)
	ceramic.set_shader_parameter("relief_map",RELIEF)
	ceramic.set_shader_parameter("shower_root",global_position)
	for child in find_children("*", "MeshInstance3D", true, false):
		var renderable := child as MeshInstance3D
		if not renderable.mesh:
			continue
		for surface in renderable.mesh.get_surface_count():
			var authored := renderable.mesh.surface_get_material(surface)
			if not authored:
				continue
			match authored.resource_name:
				"tile":
					renderable.set_surface_override_material(surface, ceramic)
				"grout":
					renderable.set_surface_override_material(surface, GROUT)
				"metal":
					if renderable.name == &"shower-wall_4":
						renderable.set_surface_override_material(surface, RISER_METAL)
