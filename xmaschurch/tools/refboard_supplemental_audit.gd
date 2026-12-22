extends "res://tools/material_basis_audit.gd"
## Diagnostic fixtures for dynamic materials not visible in start snapshots.
## Invoke in an isolated checkout: godot --headless --path . res://tools/refboard_supplemental_audit.tscn -- <audit-directory>
## These fixtures enumerate assets; they do not reproduce player input.

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		get_tree().quit(2)
		return
	call_deferred("_extra", args[0])


func _extra(output: String) -> void:
	sampler_re.compile("uniform\\s+sampler2D\\s+(\\w+)\\s*([^;]*);")
	GameState.reset_game()
	GameState.day0_stage = GameState.Day0Stage.BEDROOM
	var d: Node3D = load("res://scenes/dreams/dream_1.tscn").instantiate()
	add_child(d)
	for i in 12:
		await get_tree().process_frame
	d._switch_set(false, true, false)
	d._install_garage_practical()
	for i in 6:
		await get_tree().process_frame
	_shot("dream-1-garage-fixture", d, output)
	d._switch_set(false, false, true, true)
	for i in 6:
		await get_tree().process_frame
	_shot("dream-1-trail-fixture", d, output)
	d.queue_free()
	await get_tree().process_frame
	var finale := preload("res://scenes/dreams/dream_1/finale_room.gd").new()
	finale.name = "FinaleVoid"
	add_child(finale)
	finale.create(func(): return true, func(): pass)
	finale.reveal()
	for i in 6:
		await get_tree().process_frame
	_shot("dream-1-finale-fixture", finale, output)
	finale.queue_free()
	await get_tree().process_frame
	var cards := preload("res://scenes/dreams/dream_1/finale_memory.gd").new()
	cards.name = "FinaleMemories"
	add_child(cards)
	await get_tree().process_frame
	for page in [0, 2, 5, 6]:
		cards.page = page
		cards._show()
		_shot("dream-1-card-%d" % page, cards, output)
	get_tree().quit()

func _shot(name: String, d: Node, output: String) -> void:
	mat_stats.clear()
	mesh_stats.clear()
	texture_stats.clear()
	scanned.clear()
	out = FileAccess.open(output.path_join(name+".jsonl"), FileAccess.WRITE)
	assert(out)
	_walk(d)
	_write({"t": "environment", "godot": Engine.get_version_info().string,
		"display": DisplayServer.get_name(), "day": GameState.day, "phase": GameState.phase})
	out.close()
