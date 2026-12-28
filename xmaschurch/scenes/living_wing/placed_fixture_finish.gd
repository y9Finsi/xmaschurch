extends Node3D
## Apply game-scale finish locally without modifying the imported GLB or global materials.

@export var shade := Color.WHITE
@export var timber_skin := false
@export_enum("Нет","Вход бани","Внутри бани","Шкаф") var psx_door_detail := 0

const DOOR_STYLE := preload("res://scenes/props/main_door_hardware.gd")

const CABIN_PULL := preload("res://scenes/yard/cabin_pull.tscn")
const CABIN_DOOR_RELIEF := preload("res://assets/materials/finish_library/cabin_door_relief.gdshader")
const WORN_WOOD := preload("res://assets/models/three_cabins/Three Cabins/Textures/Worn Wood.png")
const WORN_WOOD_RELIEF := preload("res://assets/textures/sauna/Worn Wood NM.png")


func _ready() -> void:
	for child in find_children("*", "MeshInstance3D", true, false):
		var model := child as MeshInstance3D
		if not model.mesh:
			continue
		for surface in model.mesh.get_surface_count():
			var source := model.get_active_material(surface) as StandardMaterial3D
			if source == null:
				continue
			if timber_skin and source.resource_name == "M_Cabin_Door_Realistic_Low":
				var door := ShaderMaterial.new()
				door.shader = CABIN_DOOR_RELIEF
				door.set_shader_parameter("authored_color", source.albedo_texture)
				door.set_shader_parameter("authored_relief", source.normal_texture)
				door.set_shader_parameter("authored_orm", source.roughness_texture)
				door.set_shader_parameter("worn_wood", WORN_WOOD)
				door.set_shader_parameter("wood_relief", WORN_WOOD_RELIEF)
				door.set_shader_parameter("tint", shade)
				model.set_surface_override_material(surface, door)
				_add_cabin_pull()
				continue
			var material := source.duplicate() as StandardMaterial3D
			material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
			# Only cabinet timber. Preserve the UV-authored exterior door
			# and hardware instead of repainting them as a plywood panel.
			if timber_skin and source.resource_name in ["black", "carcass", "walnut", "oak"]:
				material.albedo_texture = WORN_WOOD
				material.albedo_color = shade
				material.uv1_triplanar = true
				material.uv1_scale = Vector3(1.8, 0.68, 1.8)
				material.roughness = 0.91
				material.normal_enabled = true
				material.normal_scale = .27
				material.normal_texture = WORN_WOOD_RELIEF
			else:
				material.albedo_color *= shade
			model.set_surface_override_material(surface, material)
	match psx_door_detail:
		1: _porch_back_detail()
		2: _steam_side_detail()
		3: _wardrobe_pulls()


func _porch_back_detail() -> void:
	var front := get_node_or_null("CabinPull") as MeshInstance3D
	if front:
		front.position.z -= .005/front.scale.z
		front.mesh = DOOR_STYLE.hardware(1,false)
		front.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for decor in front.get_children():
			if decor is MeshInstance3D:
				decor.hide()
	var leaf := find_child("SM_Cabin_Door_Realistic_Low",true,false) as MeshInstance3D
	if leaf:
		var local := Vector2(.688,1.009)
		var face := DOOR_STYLE.face_at(leaf,local,-1.0)
		DOOR_STYLE.add_handle(leaf,"Ручка со стороны притвора",Vector3(local.x,local.y,face),-1.0,1,false)


func _steam_side_detail() -> void:
	var leaf := find_child("DoorLeaf",true,false) as MeshInstance3D
	if not leaf:
		return
	DOOR_STYLE.coat(leaf,6)
	for part in leaf.get_parent().get_children():
		if not part is MeshInstance3D:
			continue
		if part.name.begins_with("InsetPanel"):
			DOOR_STYLE.coat(part,7)
		elif part.name.begins_with("Hinge") and part.mesh:
			# Use the same surface slots populated above. A second instance-wide
			# override leaves both imported hinges with a stale render RID when
			# the church unloads in Godot 4.8. The visible iron stays identical.
			for surface in part.mesh.get_surface_count():
				part.set_surface_override_material(surface, DOOR_STYLE.iron())
		elif part.name==&"Handle":
			part.hide()
	var x := .889
	var y := 1.027
	for side: float in [-1.0,1.0]:
		var z := DOOR_STYLE.face_at(leaf,Vector2(x,y),side)
		DOOR_STYLE.add_handle(leaf,"Ручка бани лицевая" if side>0.0 else "Ручка бани оборотная",
			Vector3(x,y,z),side,1,false)


func _wardrobe_pulls() -> void:
	for key: String in ["door-left","door-right"]:
		var side := find_child(key,true,false) as Node3D
		if not side:
			continue
		var old := side.get_node_or_null(key+"_black") as MeshInstance3D
		if not old:
			continue
		old.hide()
		DOOR_STYLE.add_handle(side,"Латунная ручка шкафа",Vector3(old.position.x,old.position.y,.003),1.0,2,true)


func _add_cabin_pull() -> void:
	if has_node("CabinPull"):
		return
	# The original Handle marker is already fitted to this leaf. The mesh
	# rides on Door itself, including the story-driven swing after roof repair.
	var anchor := get_node_or_null("../Handle") as Marker3D
	if not anchor:
		return
	var target := anchor.global_transform.translated_local(Vector3(0, 0, -.006))
	var pull := CABIN_PULL.instantiate() as Node3D
	add_child(pull)
	pull.global_transform = target
