extends StaticBody3D
## Adapts the routine's state machine to the player's native ray/E protocol.

var routine: Node
var fixture: StringName


func get_prompt() -> String:
	return routine.fixture_prompt(fixture)


func requires_hold() -> bool:
	return routine.fixture_uses_hold(fixture)


func get_hold_duration() -> float:
	return routine.fixture_hold_time(fixture)


func requires_release_after_hold() -> bool:
	return true


func interact(player: Node = null) -> void:
	routine.fixture_tap(fixture, player)


func begin_hold() -> void:
	routine.fixture_hold_begin(fixture)


func update_hold_progress(progress: float) -> void:
	routine.fixture_hold_update(fixture, progress)


func end_hold() -> void:
	routine.fixture_hold_end(fixture)


func hold_interact() -> void:
	routine.fixture_hold_finish(fixture)
