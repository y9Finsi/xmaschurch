@tool
extends Node3D
## Static model, collision and MultiMesh placements are authored in the sibling
## scene. Only world-dependent materials and the well's live phase remain.
const GLASS := preload("res://assets/materials/chapel_glass.tres")
const ROCK := preload("res://assets/materials/grounds/winter_rock.tres")
@onready var _legacy_well_visual: Node3D = $"Well/Traditional shallow well dressing"


func _ready() -> void:
	if not Engine.is_editor_hint() and OS.get_cmdline_user_args().has("world-before"):
		for child in get_children():
			remove_child(child)
			child.queue_free()
		return
	var world := get_parent()
	if not world:
		return
	var building := world.get_node_or_null(^"Храм/Здание/Structure")
	if building != null:
		for pane: MeshInstance3D in building.find_children("*", "MeshInstance3D", true, false):
			if pane.mesh == null or pane.mesh.get_surface_count() < 2 or pane.get_surface_override_material(1) != GLASS:
				continue
			var style := 0.0
			var pane_name := String(pane.name)
			if "Nave_" in pane_name:
				style = 3.0 if pane.name == &"Nave_W1_p45" else 1.0
			elif "Apse_1" in pane_name:
				style = 2.0
			pane.set_instance_shader_parameter(&"window_finish", style)
	var yard := world.get_node_or_null(^"Окружение/Лес и камни")
	if yard != null:
		for rock in yard.find_children("Rock*", "Node3D", false, false):
			for surface: MeshInstance3D in rock.find_children("*", "MeshInstance3D", true, false):
				surface.material_override = ROCK
	if not Engine.is_editor_hint():
		add_to_group(&"shared_well_dressing")
		_sync_well_visual()


func _sync_well_visual() -> void:
	if not is_instance_valid(_legacy_well_visual) or not is_inside_tree():
		return
	var world := get_parent()
	for well in get_tree().get_nodes_in_group(&"interactive_well_art"):
		if well is Node3D and world.is_ancestor_of(well) and well.is_visible_in_tree():
			_legacy_well_visual.hide()
			return
	_legacy_well_visual.show()
