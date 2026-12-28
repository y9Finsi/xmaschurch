extends Node

const WOOD_SHADER := "res://assets/materials/close_finishes/atlas_wood.gdshader"
const BARK_SHADER := "res://scenes/cemetery/dead_bark.gdshader"
var _checks := 0
var _failures := 0

func _ready() -> void:
	call_deferred("_check")

func _expect(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		push_error("CLOSE_FINISHES " + what)

func _spawn(path: String) -> Node:
	var scene := load(path) as PackedScene
	var node := scene.instantiate()
	add_child(node)
	return node

func _parameter_present(mat: ShaderMaterial, param: StringName) -> bool:
	return mat != null and mat.get_shader_parameter(param) is Texture2D

func _wood(part: MeshInstance3D, vertex: bool) -> void:
	var original := part.mesh.surface_get_material(0) as StandardMaterial3D
	var mat := part.get_surface_override_material(0) as ShaderMaterial
	_expect(mat != null and mat.shader.resource_path == WOOD_SHADER, "wood shader missing: " + String(part.name))
	if not mat:
		return
	_expect(mat.get_shader_parameter("atlas") == original.albedo_texture, "authored atlas changed")
	_expect(mat.get_shader_parameter("atlas_tint") == original.albedo_color, "authored tint changed")
	_expect(mat.get_shader_parameter("vertex_tint") == vertex and original.vertex_color_use_as_albedo == vertex, "vertex tint changed")
	_expect(_parameter_present(mat, "timber_normal") and _parameter_present(mat, "timber_roughness"), "wood NormalGL/roughness unbound")

func _check() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not OS.get_user_data_dir().begins_with(args[0].path_join("Library/Application Support/")):
		push_error("CLOSE_FINISHES needs isolated HOME")
		get_tree().quit(2)
		return
	var church := _spawn("res://main.tscn")
	var benches := church.get_node("Храм/Мебель/Скамьи")
	var wooden_benches := 0
	for child: MeshInstance3D in benches.find_children("*", "MeshInstance3D", true, false):
		var material := child.mesh.surface_get_material(0) as StandardMaterial3D
		if material and material.resource_name == &"props":
			_wood(child, true)
			wooden_benches += 1
	_expect(wooden_benches == 8, "expected 8 church pews")
	_expect(benches.find_children("Collision", "StaticBody3D", true, false).size() == 8, "pew collisions changed")
	church.queue_free()
	await get_tree().process_frame

	var service := _spawn("res://scenes/dreams/dream_0/service_rooms.tscn")
	var table := service.get_node("Kitchen/BreakfastTable")
	var table_parts := table.find_children("*", "MeshInstance3D", true, false)
	if table is MeshInstance3D:
		table_parts.push_front(table)
	_expect(table_parts.size() == 1 and service.has_node("Kitchen/ColTable/Shape"), "replacement table/collision missing")
	for part: MeshInstance3D in table_parts:
		var finish := part.get_active_material(0) as StandardMaterial3D
		_expect(finish and finish.albedo_texture and finish.normal_enabled and finish.normal_texture, "table color/normal unbound")
		_expect(finish and finish.roughness_texture and finish.ao_enabled and finish.ao_texture and is_zero_approx(finish.metallic), "table non-metal roughness/occlusion unbound")
	service.queue_free()

	var yard := _spawn("res://scenes/dreams/dream_0/yard.tscn")
	var facades := 0
	for batch: MultiMeshInstance3D in yard.find_children("Close*Details", "MultiMeshInstance3D", true, false):
		facades += batch.multimesh.instance_count
		_expect(not batch.get_parent().get("distant"), "close material on distant LOD")
		var finish := batch.material_override as ShaderMaterial
		_expect(_parameter_present(finish, "detail_relief"), "close facade normal unbound")
		if String(batch.name).begins_with("CloseConcrete"):
			_expect(_parameter_present(finish, "detail_roughness"), "concrete roughness unbound")
	for batch: MultiMeshInstance3D in yard.find_children("Windows", "MultiMeshInstance3D", true, false):
		var finish := batch.material_override as ShaderMaterial
		_expect(finish and finish.get_shader_parameter("lit_window") == true and not _parameter_present(finish, "detail_relief"), "lit window batch changed")
	_expect(facades > 0, "no close facade instances")
	yard.queue_free()

	var graveyard := _spawn("res://scenes/cemetery/cemetery.tscn")
	var bark_trees := 0
	for batch: MultiMeshInstance3D in graveyard.find_children("*", "MultiMeshInstance3D", true, false):
		var material := batch.multimesh.mesh.surface_get_material(0) as ShaderMaterial
		if not material or material.shader.resource_path != BARK_SHADER:
			continue
		_expect(_parameter_present(material, "atlas"), "cemetery tree atlas missing")
		_expect(_parameter_present(material, "bark_normal") and _parameter_present(material, "bark_roughness"), "cemetery bark NormalGL/roughness unbound")
		bark_trees += batch.multimesh.instance_count
	_expect(bark_trees == 8, "expected 8 dead cemetery trees")
	graveyard.queue_free()
	print("CLOSE_FINISHES_RESULT checks=%s failures=%s pews=%s wood_parts=%s close_facades=%s bark_trees=%s" % [_checks, _failures, wooden_benches, table_parts.size(), facades, bark_trees])
	get_tree().quit(0 if _failures == 0 else 1)
