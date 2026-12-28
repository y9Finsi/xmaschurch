extends StaticBody3D
## Both telephone rings go through the ordinary player's raycast and E.
@export_enum("phone", "chair") var fixture := "phone"
@export_node_path("Node3D") var room: NodePath


func get_prompt() -> String:
	var flow := get_node_or_null(room)
	return flow.interaction_prompt(fixture) if flow and flow.has_method(&"interaction_prompt") else ""


func interact(_actor: Node = null) -> void:
	var flow := get_node_or_null(room)
	if flow and flow.has_method(&"use_fixture"):
		flow.use_fixture(fixture)
