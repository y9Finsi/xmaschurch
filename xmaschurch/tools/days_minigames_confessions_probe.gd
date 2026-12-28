extends Node
## Exercise real scene/player/pickup scripts without changing the source project.
## Add "baseline" to expect known defects before the patch.
var fails := 0
var checks := 0
var world: Node
var player: CharacterBody3D
var toaster: StaticBody3D
var counter: Marker3D
var can: StaticBody3D
var baseline := "baseline" in OS.get_cmdline_user_args()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	call_deferred("_run")

func _check(ok: bool, clue: String) -> void:
	checks += 1
	if not ok:
		fails += 1
	print("DAYS_QA ", "PASS " if ok else "FAIL ", clue)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _world(day: int) -> void:
	if is_instance_valid(world):
		world.queue_free()
		await _frames(3)
	GameState.reset_game()
	GameState.day = day
	GameState.phase = GameState.Phase.DAY
	GameState.has_entered_church = true
	GameState.skip_day_spawn = true
	GameState._load_tasks_for_day(day)
	world = load("res://main.tscn").instantiate()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	player = world.get_node("Игрок")
	player.process_mode = Node.PROCESS_MODE_DISABLED
	var kitchen := world.get_node("Жилое крыло/Кухня/Стол с тостером")
	toaster = kitchen.get_node("Toaster")
	counter = kitchen.get_node("BreadPoint")
	can = kitchen.get_node("DrinkCan")
	await _frames(3)

func _raw() -> RigidBody3D:
	for n in counter.get_children():
		if n is RigidBody3D and n.get("item_id") == "toast" and not n.is_queued_for_deletion():
			return n
	return null

func _take_and_cook(t: float) -> void:
	var slice := _raw()
	if not slice:
		_check(false, "raw slice present for cooking")
		return
	slice.interact(player)
	toaster.interact(player)
	_check(toaster.state == toaster.State.TOASTING, "actual raw pickup and toaster interaction start")
	await _frames(3)
	var before: float = toaster.progress
	get_tree().paused = true
	await _frames(25)
	_check(is_equal_approx(toaster.progress, before), "toaster clock waits under pause")
	get_tree().paused = false
	var deadline := get_tree().create_timer(4.0, false)
	while toaster.state == toaster.State.TOASTING and toaster.progress < t and deadline.time_left > 0.0:
		await get_tree().process_frame
	toaster.interact(player)
	_check(toaster.state == toaster.State.READY, "real timing advances and lands at the chosen green band")

func _run() -> void:
	await _world(1)
	_check(toaster.get_prompt().is_empty() and can.get_prompt().is_empty() and _raw().get_prompt().is_empty(), "Day 1 breakfast replaces bread, toaster and old can")
	await _world(3)
	_check(toaster.get_prompt().is_empty() and can.get_prompt().is_empty() and _raw().get_prompt().is_empty(), "Day 3 chores do not offer the obsolete breakfast")
	var day3_lamp := world.get_node("Жилое крыло/Кухня/Лампа")
	_check(not day3_lamp.is_physics_processing() and not is_instance_valid(day3_lamp._figure), "Day 3 lamp stays ordinary; no impossible cook beat in live world")
	for day in [2]:
		await _world(day)
		var sample: Vector2 = toaster._window()
		_check(sample.x >= 0.0 and sample.y <= 1.0 and sample.x < sample.y, "Day %s valid green band" % day)
		await _take_and_cook((sample.x + sample.y) * .5)
		if not baseline:
			var lock_owner := world.get_node("%Аналой")
			var portions_before := counter.get_child_count()
			_check(player.claim_scripted_hands(lock_owner), "claim a real scripted hand before taking toast")
			toaster.interact(player)
			_check(toaster.state == toaster.State.READY and counter.get_child_count() == portions_before \
					and player.has_scripted_hands() and not is_instance_valid(player.held_item),
					"occupied pickup cannot consume the ready toast or leave a duplicate")
			player.release_scripted_hands(lock_owner)
		toaster.interact(player)
		var cooked: RigidBody3D = player.held_item
		_check(is_instance_valid(cooked) and cooked.get("item_id") == "toasted_toast", "take finished toast")
		if not is_instance_valid(cooked):
			continue
		player.drop_held_item()
		_check((cooked.get_parent() == player.hand_slot) == baseline, "Day %s: cooked drop parent is %s" % [day, cooked.get_parent().name])
		player.global_position = toaster.global_position + Vector3(0, -0.1, 2.0)
		# Reproduce a lost/obstructed slice without relying on a flaky rigid-body trajectory.
		cooked.global_position = toaster.global_position + Vector3(0, -2.5, 0)
		toaster.interact(player)
		_check((_raw() == null) == baseline, "Day %s: toaster %s after loss" % [day,"has no replacement" if baseline else "exposes a replacement"])
		if baseline:
			continue
		await _frames(3)
		_check(not is_instance_valid(cooked), "out-of-reach old toast removed, avoiding duplicate")
		var replacement := _raw()
		toaster.interact(player)
		_check(_raw() == replacement, "repeat interact doesn't spawn a duplicate")
		await _take_and_cook((sample.x + sample.y) * .5)
		toaster.interact(player)
		_check(is_instance_valid(player.held_item) and player.held_item.get("item_id") == "toasted_toast", "can take replacement toasted slice")
		can.interact(player)
		_check(GameState.current_tasks.get("cook") and not is_instance_valid(player.held_item), "meal still completes with existing can")
		toaster.interact(player)
		_check(_raw() == null, "completed meal does not spawn extra slices")
	if not baseline:
		await _burn_and_recover()
	print("DAYS_MINIGAMES_RESULT checks=",checks," fails=",fails," baseline=",baseline)
	get_tree().quit(1 if fails else 0)


func _burn_and_recover() -> void:
	await _world(2)
	var abandoned := _raw()
	if not abandoned:
		_check(false, "raw slice exists before burn/recovery check")
		return
	abandoned.interact(player)
	player.drop_held_item()
	abandoned.global_position = toaster.global_position + Vector3(0, -2.5, 0)
	toaster.interact(player)
	await _frames(3)
	_check(not is_instance_valid(abandoned) and _raw() != null, "lost raw slice can be replaced too")
	_raw().interact(player)
	toaster.interact(player)
	toaster.interact(player)
	_check(toaster.state == toaster.State.BURNT, "early timing still burns")
	toaster.interact(player)
	await _frames(3)
	_check(toaster.state == toaster.State.IDLE and _raw() != null, "discarding early burn exposes one slice")
	_raw().interact(player)
	toaster.interact(player)
	var burn_deadline := get_tree().create_timer(4.0, false)
	while toaster.state == toaster.State.TOASTING and burn_deadline.time_left > 0.0:
		await get_tree().process_frame
	_check(toaster.state == toaster.State.BURNT, "ignoring timer still burns automatically")
	toaster.interact(player)
	await _frames(3)
	_check(toaster.state == toaster.State.IDLE and _raw() != null, "late burn can retry normally")
