@tool
extends Node3D
## Visible slatted benches; parent scene retains original collision and interaction nodes.
const FORM := preload("res://scenes/props/crafted_fixture_mesh.gd")
const COLOR := preload("res://assets/models/three_cabins/Three Cabins/Textures/Worn Wood.png")
const NORMAL_MAP := preload("res://assets/textures/sauna/Worn Wood NM.png")
const TIMBER_LOOK := preload("res://scenes/yard/sauna_timber_finish.gdshader")

@export var wide := true


func _ready() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = FORM.bevel_box(Vector3.ONE,.054)
	var slats: Array[Transform3D] = []
	var tints: Array[Color] = []
	var half := (2.045 if wide else 1.615)*.5
	var seat := .555 if wide else .523
	var depth := .495 if wide else .464
	for i in 4:
		var z := -depth*.369+depth*.245*i
		var width_delta := .017*(i%3)
		_part(slats,tints,Vector3(0,seat,z),Vector3(half*2.0-width_delta,.055,depth*.217),Color(.85+i*.025,.82+i*.027,.75+i*.035))
	for s: float in [-1.0,1.0]:
		var x := (half-.12)*s
		for f: float in [-1.0,1.0]:
			_part(slats,tints,Vector3(x,.260,f*depth*.35),Vector3(.074,.52,.073), Color(.72,.65,.56))
		_part(slats,tints,Vector3(x,.43,0),Vector3(.105,.065,depth*.93), Color(.77,.71,.63))
	_part(slats,tints,Vector3(0,.443,depth*.37),Vector3(half*1.87,.064,.075),Color(.80,.75,.68))
	_part(slats,tints,Vector3(0,.176,-depth*.293),Vector3(half*1.86,.059,.086),Color(.74,.69,.59))
	# Rear narrow ledge recessed within original footprint; no replacement shape.
	if wide:
		_part(slats,tints,Vector3(0,.675,-depth*.416),Vector3(half*1.9,.054,.066),Color(.95,.89,.79))
		for s: float in [-1.0,1.0]:
			_part(slats,tints,Vector3(s*(half-.12),.601,-depth*.409),Vector3(.064,.16,.059),Color(.69,.64,.58))
	mm.instance_count = slats.size()
	for i in slats.size():
		mm.set_instance_transform(i,slats[i])
		mm.set_instance_color(i,tints[i])
	var art := MultiMeshInstance3D.new()
	art.name = "Полок — доски и каркас"
	art.multimesh = mm
	var finish := ShaderMaterial.new()
	finish.shader = TIMBER_LOOK
	finish.set_shader_parameter(&"timber", COLOR)
	finish.set_shader_parameter(&"timber_relief", NORMAL_MAP)
	finish.set_shader_parameter(&"tint", Color(.88,.83,.74))
	finish.set_shader_parameter(&"scale_m", Vector2(.78,1.12))
	finish.set_shader_parameter(&"depth", .24)
	finish.set_shader_parameter(&"rough", .91)
	finish.set_shader_parameter(&"near_floor", 0.0)
	finish.set_shader_parameter(&"use_part_tint", true)
	art.material_override = finish
	add_child(art)


func _part(slats: Array[Transform3D],tints: Array[Color],position_local: Vector3,
		size: Vector3, shade: Color) -> void:
	slats.append(Transform3D(Basis.from_scale(size),position_local))
	tints.append(shade)
