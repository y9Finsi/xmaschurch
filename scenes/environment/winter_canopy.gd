extends RefCounted
## Render-only swales using existing Alpha-scissored spruce atlases and the
## author-approved bare branches. No Area, collision or phase callbacks here.
const SOURCES := [
	preload("res://scenes/props/spruce_a.tscn"),
	preload("res://scenes/props/spruce_b.tscn"),
	preload("res://scenes/props/pine_a.tscn"),
	preload("res://assets/models/winter_cemetery/Tree_Dead_01.glb"),
]
const REGION_SIZE := 27.0

## Each entry is [root, height in metres, width ratio, yaw, species index].
static func plant(host: Node3D, label: String, specimens: Array, forest_contact := false, capture_bake_transforms := false) -> void:
	if specimens.is_empty():
		return
	var root := Node3D.new()
	root.name = label
	host.add_child(root)
	var meshes: Dictionary = {}
	var cells: Dictionary = {}
	for entry: Array in specimens:
		var foot: Vector3 = entry[0]
		var variant: int = entry[4]
		if not meshes.has(variant):
			var sample: Node = SOURCES[variant].instantiate()
			var view: MeshInstance3D = sample if sample is MeshInstance3D else sample.find_child("*", true, false) as MeshInstance3D
			assert(view and view.mesh, "Canopy source must contain a visible mesh")
			meshes[variant] = view.mesh
			sample.free()
		var mesh: Mesh = meshes[variant]
		var aabb := mesh.get_aabb()
		var scale_factor: float = entry[1] / aabb.size.y
		var width: float = entry[2] * scale_factor
		var lean: float = .032 * sin(foot.z * .77 + foot.x * 1.8)
		var basis := Basis.from_euler(Vector3(lean, entry[3], lean * .62)).scaled_local(Vector3(width, scale_factor, width))
		var cell := Vector3i(floori((foot.x + 3.0) / REGION_SIZE), floori((foot.z + 6.0) / REGION_SIZE), variant)
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(Transform3D(basis, foot - basis * Vector3(0, aabb.position.y, 0)))
	for cell: Vector3i in cells:
		var transform_group: Array = cells[cell]
		var batch := MultiMesh.new()
		batch.transform_format = MultiMesh.TRANSFORM_3D
		batch.mesh = meshes[cell.z]
		batch.instance_count = transform_group.size()
		for i in transform_group.size():
			batch.set_instance_transform(i, transform_group[i])
		if capture_bake_transforms:
			batch.set_meta(&"bake_transforms", transform_group)
		var view := MultiMeshInstance3D.new()
		view.name = "Trees_%d_%d_%d" % [cell.x, cell.y, cell.z]
		view.multimesh = batch
		view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.lod_bias = .31
		if forest_contact and cell.z < 3:
			view.set_instance_shader_parameter(&"forest_contact_strength", 0.88)
		root.add_child(view)
