extends Node3D
## V8 pilot only. The inherited author scenes and materials are read-only.
## Bind new backdrops to the existing non-emissive recess materials if available.
## Keep local rough/matte fallback resources when import names differ.
const ROOM_NAME := "Recess room - deep blue gray"
const SEAM_NAME := "Recess room - cool taupe"

func _ready() -> void:
	var host := get_parent()
	if host == null:
		push_warning("V8 backdrop pilot has no parent; retaining local fallback materials.")
		return
	var found: Dictionary = {}
	for node in host.find_children("*", "MeshInstance3D", true, false):
		if is_ancestor_of(node):
			continue
		var source := node as MeshInstance3D
		if source.mesh == null:
			continue
		for surface in source.mesh.get_surface_count():
			var material := source.get_active_material(surface) as StandardMaterial3D
			if material == null:
				continue
			var key := material.resource_name
			if key != ROOM_NAME and key != SEAM_NAME:
				continue
			if material.emission_enabled or material.cull_mode != BaseMaterial3D.CULL_DISABLED:
				continue
			found[key] = material
	for child in get_children():
		var addition := child as MeshInstance3D
		if addition == null:
			continue
		var key := ROOM_NAME if String(addition.name).begins_with("LoggiaNiche") else SEAM_NAME
		if found.has(key):
			# A reference on the NEW mesh only; no resource mutation or global override.
			addition.material_override = found[key] as StandardMaterial3D
	for key in [ROOM_NAME, SEAM_NAME]:
		if not found.has(key):
			push_warning("V8 backdrop pilot: imported recess material not found; using local non-emissive fallback: " + key)
