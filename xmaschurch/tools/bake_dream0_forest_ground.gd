extends SceneTree
## Regenerate the exact matching forest floor resources in a standalone
## Godot --headless --path . --script res://tools/bake_dream0_forest_ground.gd.
## Accept -- /absolute/output-folder to write the bake outside the project.
const FIELD := preload("res://scenes/dreams/dream_0/forest_ground.gd")
const FINISH := preload("res://scenes/dreams/dream_0/forest_snow.gdshader")
const CELL := .60
const STEPS_X := 60
const STEPS_Z := 70
const ORIGIN := Vector2(-18, -31)


func _initialize() -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in STEPS_Z:
		for x in STEPS_X:
			var a := ORIGIN + Vector2(x,z) * CELL
			var b := a + Vector2(CELL,0)
			var c := a + Vector2(0,CELL)
			var d := a + Vector2(CELL,CELL)
			for p: Vector2 in [a,b,c, b,d,c]:
				surface.add_vertex(Vector3(p.x,FIELD.height_at(p.x,p.y),p.y))
	surface.index()
	surface.generate_normals()
	var snow := ShaderMaterial.new()
	snow.shader = FINISH
	snow.set_shader_parameter("powder_map", preload("res://assets/textures/pbr_refboard/snow_powder_color_roughness.png"))
	snow.set_shader_parameter("powder_relief", preload("res://assets/textures/normal_pilot/snow_powder_n.png"))
	snow.set_shader_parameter("grit_map", preload("res://assets/textures/pbr_refboard/snow_compacted_color_roughness.png"))
	snow.set_shader_parameter("grit_relief", preload("res://assets/textures/normal_pilot/snow_compacted_n.png"))
	surface.set_material(snow)
	var field := surface.commit()
	var collision := field.create_trimesh_shape()
	collision.backface_collision = true
	var args := OS.get_cmdline_user_args()
	var folder := "res://scenes/dreams/dream_0" if args.is_empty() else args[0]
	if field.get_faces() != collision.get_faces():
		push_error("Terrain bake: collision no longer matches render triangles")
		quit(2)
		return
	var mesh_err := ResourceSaver.save(field, folder.path_join("forest_ground_mesh.res"), ResourceSaver.FLAG_COMPRESS)
	var collision_err := ResourceSaver.save(collision, folder.path_join("forest_ground_collision.res"), ResourceSaver.FLAG_COMPRESS)
	print("Forest terrain bake: ", field.get_aabb(), " faces=", field.get_faces().size() / 3,
		" save=", mesh_err, "/", collision_err)
	quit(int(mesh_err != OK or collision_err != OK))
