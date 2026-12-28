extends Node
## Narrow, real Dummy-runtime checks for hand custody and both debug sauna entry points.
const MAIN := preload("res://main.tscn")
const WorldStream := preload("res://scripts/world_scene_stream.gd")
var _checks := 0
var _fails := 0


func _ready() -> void:
	get_tree().create_timer(50., true).timeout.connect(func():
		push_error("REAUDIT_CONTRACT timeout")
		get_tree().quit(1))
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	_fails += int(not ok)
	print("REAUDIT_CONTRACT ", "PASS " if ok else "FAIL ", label)


func _new_world() -> Node3D:
	var tree := get_tree()
	tree.unload_current_scene()
	await tree.process_frame
	GameState.reset_game()
	GameState.day = 1
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(1)
	var result := tree.change_scene_to_packed(MAIN)
	if result != OK:
		push_error("Test could not enter main: " + error_string(result))
		tree.quit(1)
		return null
	await tree.scene_changed
	return tree.current_scene as Node3D


func _tap(key: Key) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = key
		event.physical_keycode = key
		event.pressed = down
		get_viewport().push_input(event, true)
		await get_tree().process_frame


func _wait_for_wash(world: Node3D) -> bool:
	var deadline := get_tree().create_timer(10.0, true)
	while deadline.time_left > 0.0:
		await get_tree().process_frame
		if world.sauna_is_ready() and GameState.day == 2 and GameState.phase == GameState.Phase.NIGHT:
			var room := world.get_node_or_null(WorldStream.SAUNA_NODE)
			var wash := room.get_node_or_null(^"WashInteract") if is_instance_valid(room) else null
			return is_instance_valid(wash) and wash._at_glass
	return false


func _check_inventory(world: Node3D) -> void:
	var player := world.get_node(^"Игрок")
	var shrine := world.get_node(^"%Аналой")
	var glass := shrine.get_node(^"%Стакан воды") as RigidBody3D
	var home := glass.get_parent()
	var grant := Node3D.new()
	grant.name = &"PendingScriptedGift"
	home.add_child(grant)
	_check(player.claim_scripted_hands(shrine), "scripted claim owns the free hand")
	_check(not player.hold_item(glass) and not player.give_new_item(grant) \
			and glass.get_parent() == home and grant.get_parent() == home \
			and not is_instance_valid(player.held_item), "scripted owner rejects both entry points without reparenting either item")
	player.release_scripted_hands(shrine)
	_check(player.hold_item(glass) and glass.is_held and glass.get_parent() == player.hand_slot, "normal pickup invokes the physical pickup callback")
	_check(not player.give_new_item(grant) and player.held_item == glass and grant.get_parent() == home,
			"story grant cannot discard an ordinary pickup")
	player.drop_held_item()
	_check(glass.get_parent() == home and not glass.is_held and shrine.get_node_or_null(^"%Стакан воды") == glass,
			"releasing the pickup restores its parent and preserves the unique scene reference")
	_check(player.give_new_item(grant) and player.give_new_item(grant) and (player.held_item == grant) \
			and grant.get_parent() == player.hand_slot and player.hand_slot.get_child_count() == 1,
			"same-node story grant is transactional and idempotent")
	_check(player.hand_item_to(grant, home) and player.hands_available() and grant.get_parent() == home,
			"explicit handoff relinquishes ownership without deletion")
	grant.queue_free()


func _run() -> void:
	var tree := get_tree()
	tree.current_scene = null
	var world := await _new_world()
	if world == null:
		return
	_check_inventory(world)
	_check(not world.sauna_is_ready(), "F8 starts against an unmounted bath")
	await _tap(KEY_F8)
	_check(await _wait_for_wash(world), "real F8 routes through warmup to the actual night-bath interaction")
	world = await _new_world()
	if world == null:
		return
	_check(not world.sauna_is_ready(), "F1 starts against another unmounted bath")
	await _tap(KEY_F1)
	_check(DebugMenu._menu_open and tree.paused, "real F1 opens and owns the pause")
	var button: Button
	for candidate: Button in DebugMenu.find_children("*", "Button", true, false):
		if candidate.text == "Выбор в бане (debug)":
			button = candidate
			break
	_check(is_instance_valid(button), "the real sauna debug button is present")
	if is_instance_valid(button):
		button.pressed.emit()
		_check(await _wait_for_wash(world) and not tree.paused and not DebugMenu._menu_open,
				"F1 button releases its own pause and waits before starting a real wash")
	tree.unload_current_scene()
	await tree.process_frame
	print("REAUDIT_CONTRACT_RESULT checks=", _checks, " fails=", _fails)
	tree.quit(int(_fails > 0))
