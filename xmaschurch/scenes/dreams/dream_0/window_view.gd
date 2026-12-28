extends Node3D
## Read-only virtual continuation of the real estate at world y=12.961 m.
## The house itself is omitted because the room is staged separately. Local -X
## corresponds to world -Z; no new window/yard geometry is generated here.
const VIEW_LIGHT_LAYER := 1 << 8

func _ready() -> void:
	for body in find_children("*", "CollisionObject3D", true, false):
		body.collision_layer = 0
		body.collision_mask = 0
		if body is Area3D:
			body.monitoring = false
			body.monitorable = false
	for visual in find_children("*", "GeometryInstance3D", true, false):
		var mesh := visual as GeometryInstance3D
		mesh.set_layer_mask_value(9, true)
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for light in find_children("*", "Light3D", true, false):
		light.light_cull_mask = VIEW_LIGHT_LAYER
