extends RefCounted


static func apply(spruce: MeshInstance3D, stands: Array[Node]) -> void:
	# Draw the cutout needle cards in the depth-writing pass. A transparent
	# edge drawn against the fog's distant ground depth was erasing near
	# boughs. This is local to each clearing instance; the source spruces stay intact.
	spruce.set_instance_shader_parameter(&"fixed_frost", true)
	var finishes: Dictionary = {}
	for stand: Node in stands:
		for tree: MeshInstance3D in stand.find_children("*", "MeshInstance3D", true, false):
			if not tree.mesh:
				continue
			for slot in tree.mesh.get_surface_count():
				var source := tree.get_active_material(slot) as StandardMaterial3D
				if not source or "picea_abies_branch" not in source.resource_name.to_lower():
					continue
				if not finishes.has(source):
					var cutout := source.duplicate() as StandardMaterial3D
					cutout.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
					cutout.alpha_scissor_threshold = .34
					finishes[source] = cutout
				tree.set_surface_override_material(slot, finishes[source])
