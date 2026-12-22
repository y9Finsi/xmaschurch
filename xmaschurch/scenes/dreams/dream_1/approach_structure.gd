
extends Node3D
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

