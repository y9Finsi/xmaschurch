@tool
extends Node3D
## Cosmetic rails only. The fitted structural/interaction bodies stay in sauna.tscn.
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const LOOK := preload("res://scenes/yard/sauna_timber_finish.gdshader")
const TIMBER := preload("res://assets/models/three_cabins/Three Cabins/Textures/Worn Wood.png")
const RELIEF := preload("res://assets/textures/sauna/Worn Wood NM.png")
const IRON := preload("res://assets/materials/finish_library/forged_iron.tres")

func _ready() -> void:
	# Shared cabin-space grain across full wall, above the door and around the
	# partition. Instance data avoids rephasing a second sauna via a shared .tres.
	var cabin := get_parent() as Node3D
	for child: Node in cabin.find_children("*", "CSGBox3D", true, false):
		var panel := child as CSGBox3D
		var surface := panel.material as ShaderMaterial
		if surface and surface.shader == LOOK and surface.get_shader_parameter(&"join_log_courses") == true:
			panel.set_instance_shader_parameter(&"sauna_shell_origin", cabin.global_position)
	if not Engine.is_editor_hint():
		_finish.call_deferred()


func _finish() -> void:
	var boards := ShaderMaterial.new()
	boards.shader = LOOK
	boards.set_shader_parameter(&"timber", TIMBER)
	boards.set_shader_parameter(&"timber_relief", RELIEF)
	boards.set_shader_parameter(&"tint",Color(.75,.72,.62))
	boards.set_shader_parameter(&"scale_m",Vector2(.72,.90))
	boards.set_shader_parameter(&"depth",.22)
	boards.set_shader_parameter(&"near_floor",0.0)

	for path in [
		"../DoorFrameL", "../DoorFrameR", "../DoorFrameTop",
		"EntrySill", "RearHeader", "ChangingPegRail", "WashDoorHeader",
		"WindowSill", "WindowJamb171", "WindowJamb298", "WindowHeader"]:
		var old := get_node(path) as CSGBox3D
		var shape := FORM.bevel_box(old.size,.011 if old.size.length() > .8 else .007)
		var replacement := MeshInstance3D.new()
		replacement.name = str(old.name) + "Woodwork"
		replacement.mesh = shape
		replacement.material_override = boards
		old.add_sibling(replacement)
		replacement.transform = old.transform
		# Hiding the parent would also hide the original hook meshes.
		if old.name == "ChangingPegRail":
			for child in old.get_children():
				child.reparent(self)
		old.hide()

	# Discreet forged pinheads seat the rail; none protrudes into the aisle.
	for x in [-2.31,-1.54]:
		var pin := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.radial_segments = 8
		mesh.rings = 0
		mesh.top_radius = .009
		mesh.bottom_radius = .011
		mesh.height = .006
		pin.mesh = mesh
		pin.material_override = IRON
		pin.position = Vector3(x,1.571,2.207)
		pin.rotation.x = PI*.5
		add_child(pin)
