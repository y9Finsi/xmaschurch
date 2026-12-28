extends Node
## Verify the real canonical well node and the actual Day 4 reparent, headlessly.
const CHURCH: PackedScene = preload("res://main.tscn")
const FAMILY := preload("res://scenes/events/day_04/family.gd")
var failures := 0
var checks := 0

func _ready() -> void:
	_run.call_deferred()

func _check(ok: bool, label: String) -> void:
	checks += 1
	failures += int(not ok)
	print("AUDIT_WELL ", "PASS " if ok else "FAIL ", label)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _run() -> void:
	GameState.reset_game()
	GameState.day = 4
	GameState.phase = GameState.Phase.DAY
	GameState.snow_road_choice = GameState.SnowRoadChoice.FAMILY
	GameState.skip_day_spawn = true
	var world := CHURCH.instantiate()
	get_tree().root.add_child(world)
	get_tree().current_scene = world
	await _frames(8)
	var dressing: Node = get_tree().get_first_node_in_group(&"shared_well_dressing")
	var well := get_tree().get_first_node_in_group(&"interactive_well_art") as Node3D
	var collider := get_tree().get_first_node_in_group(&"finale_well") as StaticBody3D
	if not is_instance_valid(dressing) or not is_instance_valid(well) or not is_instance_valid(collider):
		_check(false, "live well and one shared collider resolved")
		get_tree().quit(1)
		return
	var decorative: Node3D = dressing._legacy_well_visual
	var yard := well.get_parent() as Node3D
	_check(decorative.is_visible_in_tree() and not well.is_visible_in_tree(), "decorative dressing only before the family chores")
	var family: Node
	for child in world.get_children():
		if child.get_script() == FAMILY:
			family = child
			break
	if not is_instance_valid(family):
		_check(false, "live family controller mounted normally")
		get_tree().quit(1)
		return
	family._jobs()
	await _frames(3)
	_check(yard.get_parent() == family and well.is_visible_in_tree() and not decorative.is_visible_in_tree(), "actual Day 4 chores reparent switches to the live well")
	_check(get_tree().get_node_count_in_group(&"finale_well") == 1 and collider.collision_layer != 0, "masonry uses one physical collider through the switch")
	yard.hide()
	await _frames(2)
	_check(not well.is_visible_in_tree() and decorative.is_visible_in_tree(), "inherited hide restores decorative dressing")
	yard.show()
	await _frames(2)
	_check(well.is_visible_in_tree() and not decorative.is_visible_in_tree(), "inherited show restores only interactive gear")
	family.finish_job("chop_wood")
	var other := Node3D.new()
	world.add_child(other)
	var actor: Node = family.player
	_check(actor.claim_scripted_hands(other), "test alternate hand owner")
	family._water()
	_check(family.stage == "water" and not is_instance_valid(family.bucket), "well won't raise a bucket with occupied hands")
	actor.release_scripted_hands(other)
	await family._water()
	_check(family.stage == "carry" and family.bucket.get_parent() == actor.hand_slot and actor.has_scripted_hands(), "bucket takes the shared hands")
	family._deliver()
	_check(family.stage == "pray" and family.bucket.get_parent() == family and actor.hands_available(), "delivery releases the hands without deleting the bucket")
	print("AUDIT_WELL_RESULT checks=", checks, " failures=", failures)
	get_tree().quit(int(failures != 0))
