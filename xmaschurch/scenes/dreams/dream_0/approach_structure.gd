
extends Node3D
const Woodwork := preload("res://scenes/dreams/dream_0/woodwork_art.gd")
## Keep the actual cap and its low-poly taper aligned with the rigid stump.
## The axe's Area/visibility and interaction stay authored separately.
func _ready() -> void:
	var body := $StumpBody as StaticBody3D
	var points := PackedVector3Array()
	for section: MeshInstance3D in [$Stump, $StumpRings]:
		var arrays := section.mesh.surface_get_arrays(0)
		for local: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
			points.append(body.to_local(section.to_global(local)))
	var fitted := ConvexPolygonShape3D.new()
	fitted.points = points
	$StumpBody/Shape.shape = fitted


	# Keep the original invisible convex templates exactly for navigation.
	# The new artist stump follows their original occupied footprint.
	$Stump.hide()
	$StumpRings.hide()
	var stump := Woodwork.piece(self,Woodwork.STUMP,Vector3(.647,.464,.642),Vector3(-1.73,-.057,-10.90))
	stump.name = "ClearingWoodStump"
	for view: MeshInstance3D in stump.find_children("*","MeshInstance3D",true,false):
		view.layers = 33
	Woodwork.embedded_axe($AxePose/FoundHatchet,to_global(Vector3(-1.735,.407-.018,-10.90)),Vector3(.91,-.23,.32),1.08)
