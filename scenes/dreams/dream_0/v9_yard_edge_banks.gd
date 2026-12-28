@tool
extends Node3D
## Physical snow banks over exposed Yard seam. Surface and collider = same
## TriMesh; no invisible plane, no phase triggers, no movement lock.
const PROFILE := preload("res://scenes/dreams/dream_0/v9_boundary_profile.gd")
const SNOW := preload("res://assets/materials/grounds/snow.tres")
const CELL := 0.25

func _ready() -> void:
	if get_node_or_null("EastSeamSnow") != null:
		return
	_add_bank("EastSeamSnow",Vector2(28.6,11.0),Vector2(37.0,15.6))
	_add_bank("WestSeamSnow",Vector2(-11.0,11.0),Vector2(-8.1,17.4))

func _add_bank(label: String,a: Vector2,b: Vector2) -> void:
	var nx := ceili((b.x-a.x)/CELL)
	var nz := ceili((b.y-a.y)/CELL)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in nz:
		for x in nx:
			var p := a + Vector2(float(x)/nx,float(z)/nz)*(b-a)
			var q := a + Vector2(float(x+1)/nx,float(z+1)/nz)*(b-a)
			for v: Vector2 in [p,Vector2(q.x,p.y),Vector2(p.x,q.y),Vector2(q.x,p.y),q,Vector2(p.x,q.y)]:
				surface.set_uv(v*.5)
				surface.add_vertex(Vector3(v.x,PROFILE.height_at(v.x,v.y)+.008,v.y))
	surface.index()
	surface.generate_normals()
	surface.set_material(SNOW)
	var field := surface.commit()
	var body := StaticBody3D.new()
	body.name = label
	var visual := MeshInstance3D.new()
	visual.name = "SnowSurface"
	visual.mesh = field
	body.add_child(visual)
	var solid := field.create_trimesh_shape()
	solid.backface_collision = true
	var shape := CollisionShape3D.new()
	shape.name = "SameSurfaceCollision"
	shape.shape = solid
	body.add_child(shape)
	add_child(body)
