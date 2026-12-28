extends RefCounted
## The actual artist meshes are re-UVed to registered wood scan maps and
## normalized to base-centred unit bounds. The source shaft runs +Y, and
## the sharpened face is +X. The grip and edge below are measured vertices.
const STUMP := preload("res://assets/world_rework_art/dream_1/woodwork_cc0/okki_stump_fitted.glb")
const LOG := preload("res://assets/world_rework_art/dream_1/woodwork_cc0/okki_log_fitted.glb")
const SPLIT := preload("res://assets/world_rework_art/dream_1/woodwork_cc0/okki_log_split_fitted.glb")
const BARK := preload("res://assets/world_rework_art/dream_1/woodwork_cc0/wood_bark.tres")
const END := preload("res://assets/world_rework_art/dream_1/woodwork_cc0/wood_end.tres")
const CLEFT := preload("res://assets/world_rework_art/dream_1/woodwork_cc0/wood_cleft.tres")
const HATCHET := preload("res://assets/world_rework_art/dream_1/dimon_wolf_psx_hatchet_2.glb")
const HATCHET_FINISH := preload("res://assets/world_rework_art/dream_1/woodwork_cc0/hatchet_finish.tres")
const GRIP := Vector3(-.013,.105,0.)
# Actual frontmost sharpened-edge vertex, not the top of the eye/shaft.
const EDGE := Vector3(.102444157,.34429,-.001123)
const EDGE_UPPER := Vector3(.09444,.38239,-.001123)
const HELD_SCALE := 1.54
# Only protect against scripted/debug calls from outside the authored 3m E
# range. There is no rendered hand/arm mesh; a real strike moves the grip
# pivot through space like the existing first-person tool animation.
const REMOTE_CALL_LIMIT := 3.6

static func piece(parent: Node, source: PackedScene, dims: Vector3, at := Vector3.ZERO) -> Node3D:
	var model := source.instantiate() as Node3D
	parent.add_child(model)
	model.position = at
	model.scale = dims
	for view: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		for i in view.mesh.get_surface_count():
			var authored := view.get_active_material(i)
			var role := authored.resource_name if authored else ""
			view.set_surface_override_material(i, END if role == "endgrain" else (CLEFT if role == "cleft" else BARK))
	return model


static func axe_basis(handle_towards_head: Vector3, edge_towards: Vector3) -> Basis:
	var y := handle_towards_head.normalized()
	var x := (edge_towards - y * edge_towards.dot(y)).normalized()
	return Basis(x, y, x.cross(y).normalized())


static func idle_basis() -> Basis:
	# Visible tool forward of the viewpoint, held by the lower wooden shaft.
	return axe_basis(Vector3(-.18,.82,-.53), Vector3(0,-.52,-.85))


static func axe_material(model: Node3D) -> void:
	for view: MeshInstance3D in model.find_children("*","MeshInstance3D",true,false):
		for i in view.mesh.get_surface_count():
			view.set_surface_override_material(i,HATCHET_FINISH)


static func held_axe(grip_pivot: Node3D) -> Node3D:
	var model := HATCHET.instantiate() as Node3D
	grip_pivot.add_child(model)
	model.name = "HeldHatchetGeometry"
	var b := idle_basis().scaled(Vector3.ONE * HELD_SCALE)
	model.transform = Transform3D(b, -(b * GRIP))
	axe_material(model)
	return model


static func embedded_axe(model: Node3D, target: Vector3, handle_towards_head: Vector3, size: float) -> void:
	# Rotate the actual steel cutting edge into the cut surface and let the
	# wooden handle lean upward. Do not orient the model by its origin alone.
	var b := axe_basis(handle_towards_head,Vector3.DOWN).scaled(Vector3.ONE * size)
	model.global_transform = Transform3D(b, target - b * EDGE)
	axe_material(model)


static func strike_pose(held: Node3D, hit: Vector3) -> Transform3D:
	var hand := held.get_parent() as Node3D
	if not hand:
		return Transform3D.IDENTITY
	var heading := hit - hand.global_position
	heading.y = 0.
	if heading.length_squared() < .001:
		heading = -hand.global_basis.z
		heading.y = 0.
	if heading.length_squared() < .001:
		heading = Vector3.FORWARD
	heading = heading.normalized()
	# The shaft slopes slightly downhill towards the actual wood; the cutting
	# edge points into its top, not toward the player's chest.
	var impact := axe_basis(heading*.96 + Vector3.DOWN*.28, Vector3.DOWN)
	var root_world := impact * idle_basis().inverse()
	var hand_b := hand.global_basis.orthonormalized()
	var root_local := hand_b.inverse() * root_world
	var grip_world := hit - impact * ((EDGE - GRIP) * HELD_SCALE)
	var displacement := hand.to_local(grip_world)
	if hand.global_position.distance_to(hit) > REMOTE_CALL_LIMIT:
		displacement = displacement.limit_length(.95)
	return Transform3D(root_local, displacement)


static func windup_pose() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT,.47),Vector3(0,.035,.035))
