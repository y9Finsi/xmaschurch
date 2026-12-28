@tool
extends Node3D
## Preserve the only phase-dependent yard dressing, without rebuilding the
## static snow perimeter, approach or tree groups on each entry.
@onready var _offcut: Node3D = $"Offcut by repair bench"
@onready var _packed_path: MeshInstance3D = $"Packed snow beside woodpile"
var _path_mat: ShaderMaterial


func _ready() -> void:
	if not Engine.is_editor_hint() and OS.get_cmdline_user_args().has("world-before"):
		return
	var world := get_parent().get_parent() if get_parent() != null else null
	var grove := world.get_node_or_null(^"Окружение/Лес и камни") if world != null else null
	if grove != null:
		for tree_name: String in ["SpruceA1", "SpruceA2", "SpruceA3", "SpruceA4", "SpruceB1", "SpruceB2", "SpruceB3", "PineA1", "PineA2"]:
			var tree := grove.get_node_or_null(NodePath(tree_name)) as MeshInstance3D
			if tree != null:
				tree.set_instance_shader_parameter(&"near_light_response", .84)
	if not Engine.is_editor_hint():
		_path_mat = _packed_path.material_override.duplicate() as ShaderMaterial
		_packed_path.material_override = _path_mat
		GameState.state_changed.connect(_sync)
		_sync()


func _sync() -> void:
	_offcut.visible = not GameState.yard_fence_is_intact()
	var cleaned: bool = GameState.current_tasks.get("clean_yard", false)
	_path_mat.set_shader_parameter(&"finish_roughness", .82 if cleaned and GameState.phase != GameState.Phase.NIGHT else .96)
