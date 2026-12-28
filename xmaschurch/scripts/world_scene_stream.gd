extends RefCounted
## Route manifest. Only story art and local fixtures are optional; the base
## level's visible terrain, doors, collisions, weather and lights stay resident.

const CHURCH := "res://main.tscn"
const DAY_ONE := "res://scenes/events/day_01/day1_world_chunk.tscn"
const DAY_ONE_NODE := ^"Дни/День 1"
const SHARED_YARD := "res://scenes/events/day_01/yard_art/day1_yard_art.tscn"
const SHARED_YARD_NODE := ^"Двор/SharedStoryYard"
const SHARED_YARD_HOME := ^"Двор"
const SAUNA := "res://scenes/yard/sauna_world_chunk.tscn"
const SAUNA_NODE := ^"Двор/Баня"
const SAUNA_ARRIVAL := ^"Предбанник"


static func required_for(level: String, day: int) -> PackedStringArray:
	if level != CHURCH:
		return PackedStringArray()
	# Night 2's controller builds the wash set even on a resumed morning.
	if day == 2:
		return PackedStringArray([SAUNA])
	if day == 1:
		return PackedStringArray([DAY_ONE, SHARED_YARD])
	# Reuse authored props, never Day 1's breakfast, cameras or controllers.
	if day in [3, 4]:
		return PackedStringArray([SHARED_YARD])
	return PackedStringArray()


static func mount_day_one(world: Node, slot: InstancePlaceholder, chunk: Node3D) -> bool:
	if not is_instance_valid(slot) or chunk == null:
		return false
	# Keep the external main-world reference valid before either art _ready
	# or its original visibility callback can run.
	var art := chunk.get_node_or_null(^"MorningArt")
	var mug := world.get_node_or_null(^"Жилое крыло/Кухня/Обеденный стол/Одна кружка")
	if art == null or not mug is Node3D:
		chunk.free()
		return false
	art.set("decorative_mug", mug)
	return _replace_slot(slot, chunk)


static func mount_shared_yard(world: Node, yard: Node3D, visible_on_entry: bool) -> bool:
	if yard == null:
		return false
	var home := world.get_node_or_null(SHARED_YARD_HOME) as Node3D
	if home == null or world.has_node(SHARED_YARD_NODE) or not yard.has_node(^"Well/Rim") \
			or not yard.has_node(^"Axe") or not yard.has_node(^"ChopBlock") \
			or not yard.has_node(^"Stack") or not yard.has_node(^"Logs/Log4"):
		yard.free()
		return false
	yard.name = &"SharedStoryYard"
	yard.visible = visible_on_entry
	home.add_child(yard)
	return true


static func mount_sauna(slot: InstancePlaceholder, chunk: Node3D) -> bool:
	if not is_instance_valid(slot) or chunk == null:
		return false
	if not chunk.get_node_or_null(SAUNA_ARRIVAL) is Marker3D \
			or not chunk.get_node_or_null(^"FrostedPane") is CSGBox3D \
			or not chunk.get_node_or_null(^"SaunaExitPortal/Col") is CollisionShape3D \
			or not chunk.get_node_or_null(^"Floor") is CSGBox3D:
		chunk.free()
		return false
	return _replace_slot(slot, chunk)


static func _replace_slot(slot: InstancePlaceholder, chunk: Node3D) -> bool:
	var parent := slot.get_parent()
	var sibling := slot.get_index()
	chunk.name = slot.name
	chunk.set_multiplayer_authority(slot.get_multiplayer_authority())
	parent.remove_child(slot)
	slot.queue_free()
	parent.add_child(chunk)
	parent.move_child(chunk, sibling)
	return true

