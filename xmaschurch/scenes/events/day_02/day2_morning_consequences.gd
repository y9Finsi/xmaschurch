extends Node3D
## Display and consume Day 1 consequences without altering the Day 2 visitor,
## ring, ordinary toaster, or the cemetery state machine.
const Note := preload("res://scenes/ui/note_ui.gd")
const Target := preload("res://scenes/events/day_02/day2_target.gd")
const Billet := preload("res://scenes/events/day_01/yard_art/split_billet.glb")
const PAPER := preload("res://assets/textures/finish_library/paper.png")
const CRUST := preload("res://assets/models/kitchen_props/toast_bread.png")
const PLATE := preload("res://assets/textures/refboard_world/shower_glaze_color_roughness.png")
const SPOON := preload("res://assets/audio/day1_v2/spoon.ogg")
const BREAKFAST_AT := Vector3(12.13, .832, 1.89)
const STACK_AT := Vector3(18.65, -.20, -22.48)

var story: Node
var _note: CanvasLayer
var _buns: StaticBody3D
var _pastries: Node3D
var _stack: Node3D
var _paper: StaticBody3D
var _last_candle := -1
var _candle_was_lit := false
var _busy := false


func _ready() -> void:
	_note = Note.new()
	_note.name = "FedorReport"
	_note.document_type = "ЗАПИСКА ФЁДОРА"
	_note.dramatic_reveal = false
	add_child(_note)
	_note.closed.connect(_finish_note)
	_buns = _target("FedorPasties", BREAKFAST_AT, Vector3(.30,.24,.30), breakfast_prompt, _eat_breakfast)
	_build_breakfast()
	_stack = Node3D.new()
	_stack.name = "MorningWoodpile"
	add_child(_stack)
	_stack.global_position = STACK_AT
	for i in 8:
		var piece := Billet.instantiate() as Node3D
		piece.name = "Billet%d" % (i + 1)
		_stack.add_child(piece)
		var tier: int = i / 4
		piece.position = Vector3(.12*tier,.104*tier,(i%4-.5)*.164-.18*tier)
		piece.scale = Vector3.ONE * 1.13
		piece.rotation.y = .09*(i%3)-.085
	_paper = _target("FedorNote", STACK_AT + Vector3(.015,.28,.08), Vector3(.45,.30,.43), _note_prompt, _read_note)
	_build_note()


func _target(id: StringName, at: Vector3, extents: Vector3, prompt: Callable, act: Callable) -> StaticBody3D:
	var target := Target.new()
	target.name = id
	target.prompt = prompt
	target.action = act
	target.collision_layer = 0
	target.collision_mask = 0
	add_child(target)
	target.global_position = at
	var col := CollisionShape3D.new()
	var size := BoxShape3D.new()
	size.size = extents
	col.shape = size
	col.position.y = .07
	target.add_child(col)
	return target


func sync() -> void:
	if not is_instance_valid(_buns):
		return
	var today := GameState.day == 2 and GameState.day2_story_active
	var helped := bool(GameState.day1_routine.get("fedor_gave_wood", false))
	var ate: bool = GameState.current_tasks.get("cook", false) and today
	_buns.visible = today and helped
	_pastries.visible = not ate
	_buns.set_deferred("collision_layer", 2 if not breakfast_prompt().is_empty() else 0)
	_stack.visible = today and GameState.phase == GameState.Phase.DAY
	for i in _stack.get_child_count():
		(_stack.get_child(i) as Node3D).visible = not helped or i < 5
	_paper.visible = _stack.visible and helped
	_paper.set_deferred("collision_layer", 2 if not _note_prompt().is_empty() else 0)
	if today and GameState.phase == GameState.Phase.DAY and GameState.day2_stage < GameState.Day2Stage.MOLEBEN:
		_restore_candle()


func breakfast_prompt() -> String:
	if not _busy and GameState.day == 2 and GameState.day2_story_active and GameState.day2_stage == GameState.Day2Stage.BREAKFAST and GameState.day1_routine.get("fedor_gave_wood", false):
		return "[E] Съесть пирожки"
	return ""


func _eat_breakfast() -> void:
	if breakfast_prompt().is_empty():
		return
	_busy = true
	story._lock()
	sync()
	var sound := AudioStreamPlayer3D.new()
	sound.stream = SPOON
	sound.volume_db = -15.0
	sound.max_distance = 7.0
	_buns.add_child(sound)
	sound.finished.connect(sound.queue_free)
	sound.play()
	var progress := create_tween()
	for pastry in _pastries.get_children():
		progress.tween_interval(.26)
		progress.tween_callback(pastry.hide)
	await progress.finished
	if GameState.day == 2 and GameState.day2_stage == GameState.Day2Stage.BREAKFAST:
		GameState.day1_routine["fedor_pasties_eaten"] = true
		GameState.complete_task("cook")
	_busy = false
	story._unlock()
	sync()


func _note_prompt() -> String:
	if GameState.day == 2 and GameState.day2_story_active and GameState.phase == GameState.Phase.DAY and GameState.day1_routine.get("fedor_gave_wood", false) and not _busy:
		return "[E] Прочитать записку"
	return ""


func _read_note() -> void:
	if _note_prompt().is_empty() or _note.is_open:
		return
	_busy = true
	story._lock()
	var note_lines: Array[String] = [
		"Отче, спасибо вам.",
		"С соседом поговорил. Простил он меня.",
		"Жена пирожков напекла, оставил вам на кухне.",
		"Дай Бог здоровья вам.",
		"Фёдор.",
	]
	_note.open(note_lines)
	sync()


func _finish_note() -> void:
	_busy = false
	GameState.day1_routine["fedor_note_read"] = true
	story._unlock()
	sync()


func _restore_candle() -> void:
	var match_slot := int(GameState.day1_routine.get("day1_widow_candle", 0))
	if match_slot == _last_candle and _candle_was_lit:
		return
	_last_candle = match_slot
	_candle_was_lit = false
	if match_slot == 0:
		return
	for candle in get_tree().get_nodes_in_group("altar_candles"):
		if candle.slot_index == match_slot:
			candle.set_lit(true)
			_candle_was_lit = true
			break


func _build_breakfast() -> void:
	var ceramic := _material(PLATE, Color(.83,.84,.73))
	var edge := _material(PLATE, Color(.37,.48,.43))
	var plate := CylinderMesh.new()
	plate.top_radius = .156
	plate.bottom_radius = .128
	plate.height = .022
	plate.radial_segments = 28
	_mesh(_buns, plate, ceramic, Vector3(0,.013,0))
	var rim := TorusMesh.new()
	rim.inner_radius = .139
	rim.outer_radius = .157
	rim.rings = 24
	rim.ring_segments = 8
	_mesh(_buns,rim,edge,Vector3(0,.023,0))
	_pastries = Node3D.new()
	_pastries.name = "WarmPasties"
	_buns.add_child(_pastries)
	for i in 3:
		var m := _material(CRUST, [Color(.98,.73,.47), Color(.90,.59,.31), Color(.97,.68,.39)][i])
		var roll := SphereMesh.new()
		roll.radius = .5
		roll.height = 1.0
		roll.radial_segments = 14
		roll.rings = 8
		var bun := _mesh(_pastries, roll,m,[Vector3(-.055,.051,.046),Vector3(.054,.052,-.024),Vector3(-.045,.063,-.063)][i])
		bun.scale = Vector3(.142,.05,.068)
		bun.rotation.y = [.41,-.38,1.12][i]


func _build_note() -> void:
	var sheet := BoxMesh.new()
	sheet.size = Vector3(.195,.003,.135)
	_mesh(_paper,sheet,_material(PAPER,Color(.85,.77,.54)),Vector3.ZERO)
	var ink := _material(PAPER, Color(.34,.24,.17))
	for i in 5:
		var line := BoxMesh.new()
		line.size = Vector3(.074 + (i % 3) * .022,.001,.002)
		_mesh(_paper,line,ink,Vector3(-.016,.002,-.041 + i * .019))


func _material(texture: Texture2D, tint: Color) -> StandardMaterial3D:
	var result := StandardMaterial3D.new()
	result.albedo_texture = texture
	result.albedo_color = tint
	result.roughness = .84
	result.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	return result


func _mesh(parent: Node3D, mesh: Mesh, mat: Material, at: Vector3) -> MeshInstance3D:
	var child := MeshInstance3D.new()
	child.mesh = mesh
	child.material_override = mat
	child.position = at
	parent.add_child(child)
	return child
