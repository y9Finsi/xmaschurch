@tool
extends Node3D
## Freestanding roadside shrine and snow-covered rest areas.
const WOOD := preload("res://assets/materials/finish_library/porch_timber.tres")
const IRON := preload("res://assets/materials/finish_library/forged_iron.tres")
const BRASS := preload("res://assets/materials/finish_library/patinated_bronze.tres")
const SNOW := preload("res://assets/materials/grounds/snow.tres")
const SPRUCE := preload("res://scenes/props/spruce_b.tscn")
const BENCH := preload("res://assets/world_rework_art/final_rooms/bench.glb")

func _ready() -> void:
	var shrine := _fixture(Vector3(-5.15,0,17.6),.55,Vector3(1.4,2.42,.76))
	for side in [-1.,1.]:
		_beam(shrine,Vector3(side*.59,1.07,0),Vector3(.13,2.15,.15),WOOD)
		_beam(shrine,Vector3(side*.385,2.28,0),Vector3(.96,.11,1.08),WOOD,-side*.53)
		_beam(shrine,Vector3(side*.4,2.36,0),Vector3(.95,.078,1.05),SNOW,-side*.53)
		_beam(shrine,Vector3(side*.59,.23,0),Vector3(.15,.46,.17),IRON)
	for i in 7:
		_beam(shrine,Vector3((i-3)*.15,1.49,-.06),Vector3(.144,1.19,.087),WOOD)
	_beam(shrine,Vector3(0,1.47,.025),Vector3(.078,.97,.08),BRASS)
	_beam(shrine,Vector3(0,1.78,.03),Vector3(.29,.052,.09),BRASS)
	_beam(shrine,Vector3(0,1.58,.03),Vector3(.68,.072,.09),BRASS)
	_beam(shrine,Vector3(0,1.18,.03),Vector3(.32,.047,.09),BRASS,-.31)
	_beam(shrine,Vector3(0,.91,.11),Vector3(1.49,.095,.59),WOOD)
	var flame := StandardMaterial3D.new()
	flame.emission_enabled = true
	flame.emission = Color("ff9134")
	flame.emission_energy_multiplier = 3.
	for x in [-.45,-.32,-.19,.14,.31,.41]:
		var h := .16+.07*sin(x*33.)
		_beam(shrine,Vector3(x,.96+h*.5,.245),Vector3(.041,h,.041),BRASS)
		_beam(shrine,Vector3(x,.99+h,.245),Vector3(.022,.053,.022),flame)
	var glow := OmniLight3D.new()
	glow.position = Vector3(0,1.24,.54)
	glow.light_color = Color("ff9144")
	glow.light_energy = 1.78
	glow.omni_range = 2.7
	shrine.add_child(glow)
	for spot in [Vector3(6.3,-.89,18.7),Vector3(-8.45,1.41,11.8),Vector3(-16.7,1.54,-4.1)]:
		var rest := _fixture(Vector3(spot.x,0,spot.z),spot.y,Vector3(1.9,.8,.53))
		rest.add_child(BENCH.instantiate())
		_beam(rest,Vector3(-.48,.497,.005),Vector3(.78,.041,.35),SNOW)
	# Keep the walking lane from the western approach to the main doors
	# clear. These trees and their bodies sit together on the inner shoulder.
	for spot in [Vector3(-6.65,.37,14.33),Vector3(-5.96,.2,14.55),Vector3(7.65,.31,18.35),Vector3(-17.6,.46,-6.),Vector3(20.7,.39,-13.8)]:
		var trunk := _fixture(Vector3(spot.x,0,spot.z),spot.z,Vector3(.26,2,.26))
		var fir := SPRUCE.instantiate() as Node3D
		fir.scale *= spot.y
		trunk.add_child(fir)

func _fixture(at: Vector3, yaw: float, size: Vector3) -> StaticBody3D:
	var root := StaticBody3D.new()
	root.position = at
	root.rotation.y = yaw
	var box := BoxShape3D.new()
	box.size = size
	var col := CollisionShape3D.new()
	col.shape = box
	col.position.y = size.y*.5
	root.add_child(col)
	add_child(root)
	return root

func _beam(root: Node3D, at: Vector3, size: Vector3, finish: Material, roll := 0.) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = finish
	var view := MeshInstance3D.new()
	view.mesh = mesh
	view.position = at
	view.rotation.z = roll
	root.add_child(view)
