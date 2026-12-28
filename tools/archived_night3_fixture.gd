extends RefCounted

## Archived combat/altar QA only. The live Day 3 never mounts this encounter.
## Invoke in tools that intentionally verify the historical scene in isolation.
const ENCOUNTER := preload("res://scenes/events/day_03/night3_finale.tscn")


static func mount(world: Node3D) -> Node3D:
	assert(OS.is_debug_build() and world.is_inside_tree())
	assert(GameState.day == 3 and GameState.phase == GameState.Phase.NIGHT)
	assert(not world.has_node(^"Дни/День 3/Ночь/Финал") and not world.has_node(^"ArchivedNight3Fixture"))
	var fixture := ENCOUNTER.instantiate() as Node3D
	fixture.name = &"ArchivedNight3Fixture"
	world.add_child(fixture)
	print("NIGHT3_FIXTURE scope=archive-only")
	return fixture
