extends Node3D
## The note opens after the lamp's impact. Seeing the stranger is optional. The intact prop is shared with Day 3,
## so only the Day 1 transform and light are overridden, and restored on exit.
signal resolved

const CLICK := preload("res://assets/audio/foley_b/cassette_click.ogg")
const GLASS_PATH := "res://assets/audio/day1_v2/glass_break.wav"
const IMPACT := preload("res://assets/audio/foley_b/pendant_impact.ogg")
const Stranger := preload("res://scenes/events/day_01/day1_stranger.gd")
const KITCHEN_GLASS := preload("res://scenes/events/day_01/art/day1_kitchen_glass.gdshader")
const PIER_ART := preload("res://assets/models/molefay_church_fence/masonry_pier.glb")
const FOOTING_ART := preload("res://assets/models/molefay_church_fence/low_plinth.glb")
const STRANGER := Vector3(22.42, -.2, -.78)
const RETURN_PIER := Vector3(22.79, -.2, .869)
const CORNER_TURN := Vector3(23.31, -.2, .36)
const CORNER := Vector3(23.31, -.2, .889)
const LAND := Vector3(12.43, .045, 1.19)

var _lamp: Node3D
var _fixture: Node3D
var _bulb: OmniLight3D
var _pane: MeshInstance3D
var _panes_collider: StaticBody3D
var _fence: StaticBody3D
var _day_glass: ShaderMaterial
var _old_glass: Material
var _actor: Sprite3D
var _actor_exit: Tween
var _departing := false
var _player: CharacterBody3D
var _rest: Transform3D
var _rest_energy: float
var _swing: Tween
var _rotation: Vector3
var _time := 0.0
var _view_time := 0.0
var _lamp_view := 0.0
var _reminded := false
var _pending_note := false
var _armed := false
var _changed := false
var _window := false
var _shards: Node3D


func _ready() -> void:
	_player = get_tree().get_first_node_in_group("player") as CharacterBody3D
	if not _player:
		set_physics_process(false)
		return
	var church := _player.get_parent()
	_lamp = church.get_node_or_null("Жилое крыло/Кухня/Лампа") as Node3D
	var building := church.get_node_or_null("Храм/Здание")
	_pane = building.get_node_or_null("Structure/Glazing/Pane0") as MeshInstance3D if building else null
	if not _lamp:
		set_physics_process(false)
		return
	_panes_collider = _pane.get_parent() as StaticBody3D if _pane else null
	_fence = church.get_node_or_null("Двор/Ограда/Colliders") as StaticBody3D
	_build_fence_return(church.get_node_or_null("Двор/Ограда/Ironwork") as Node3D)
	_actor = Stranger.figure("DemonessByKitchenFence", true)
	add_child(_actor)
	_actor.rotation.y = -PI * .5
	if _pane:
		_old_glass = _pane.material_override
		_day_glass = ShaderMaterial.new()
		_day_glass.shader = KITCHEN_GLASS
	_fixture = _lamp.get_node("Модель светильника") as Node3D
	_bulb = _lamp.get_node("Свет") as OmniLight3D
	_rest = _fixture.transform
	_rest_energy = _bulb.light_energy
	_rotation = _lamp.rotation
	GameState.state_changed.connect(_sync)
	_sync.call_deferred()


func _sync() -> void:
	var active := GameState.day == 1 and GameState.phase == GameState.Phase.DAY
	if GameState.day != 1 and (_changed or _armed):
		_reset()
	elif GameState.day == 1 and not _changed and GameState.day1_routine.get("kitchen_lamp_fallen", false):
		_land(false)
	if _pane:
		_pane.material_override = _day_glass if active else _old_glass
	if not active and (_window or _pending_note):
		_pending_note = false
		_show_window(false)
	set_physics_process(active)


func arm() -> bool:
	if _armed:
		return true
	if _changed or not is_instance_valid(_fixture) or not is_instance_valid(_bulb):
		return false
	_armed = true
	_time = 0.0
	_lamp_view = 0.0
	_reminded = false
	_voice(_lamp.global_position - Vector3.UP * .71, CLICK, -13.0, .8)
	return true


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	var camera := get_viewport().get_camera_3d()
	if _armed and not _changed:
		_time += delta
		var view_point := _fixture.global_position + Vector3.DOWN * .15
		_lamp.rotation = _rotation + Vector3(.04, 0.0, .20) * sin(_time * 9.5)
		if camera and camera.is_position_in_frustum(view_point) and _clear(camera, view_point, 1):
			_lamp_view += delta
		else:
			_lamp_view = 0.0
		if not _reminded and _time >= 2.8:
			_reminded = true
			_voice(view_point, CLICK, -16.0, .72)
		if (_time >= .65 and _lamp_view >= .39) or _time >= 6.0:
			_drop()
	elif _window or _pending_note:
		_time += delta
		if _pending_note and _time >= 2.9:
			_pending_note = false
			resolved.emit()
			_qa_mark("lamp-note-ready")
		if not _window or _departing:
			return
		if _time >= 9.0:
			_walk_behind_pier()
			return
		var pos := _player.global_position
		if not camera or _time < .24 or not _player.can_move or _player.is_fading \
				or pos.x < 9.35 or pos.x > 14.8 or absf(pos.z) > 2.89 or pos.y > .55:
			_view_time = 0.0
			return
		var gaze_target := _actor.global_position + Vector3.UP * 1.20
		if Stranger.gazing(camera, gaze_target, .91) and _through_kitchen_glass(camera, gaze_target):
			_view_time += delta
			if _view_time >= .34 and not GameState.day1_routine.get("woman_kitchen_seen", false):
				GameState.day1_routine["woman_kitchen_seen"] = true
				_qa_mark("kitchen-woman-seen")
			if _view_time >= .69:
				_walk_behind_pier()
		else:
			_view_time = 0.0


func _through_kitchen_glass(camera: Camera3D, target: Vector3) -> bool:
	if not _pane:
		return false
	var from := _pane.to_local(camera.global_position)
	var to := _pane.to_local(target)
	if from.z * to.z >= 0.0:
		return false
	var at := from.lerp(to, from.z / (from.z - to.z))
	# Recessed timber mullion/transom, and the actual glass aperture.
	if absf(at.x) >= .95 or absf(at.y) >= .70 or absf(at.x) < .062 or absf(at.y) < .048:
		return false
	var lead := Vector2(at.x + at.y, at.y - at.x) * 1.3
	if minf(absf(fposmod(lead.x, 1.0) - .5), absf(fposmod(lead.y, 1.0) - .5)) < .025:
		return false
	return Stranger.visible_from(get_world_3d(), camera.global_position, target, _player.get_rid(), _fence, _panes_collider)


func _walk_behind_pier() -> void:
	_departing = true
	_qa_mark("kitchen-woman-walks")
	_actor_exit = create_tween().set_trans(Tween.TRANS_SINE)
	_actor_exit.tween_property(_actor, "rotation:y", -.68, .24)
	_actor_exit.parallel().tween_method(_walk_step, 0.0, 1.0, 1.33)
	_actor_exit.tween_callback(func() -> void:
		# The real masonry return already covers her from the window.
		_qa_mark("kitchen-woman-behind-pier")
		_actor.hide()
		_window = false)
	# No camera action or task state is attached to her exit.


func _walk_step(t: float) -> void:
	var turn := .67
	var walk := STRANGER.lerp(CORNER_TURN, t / turn) if t <= turn else CORNER_TURN.lerp(CORNER, (t - turn) / (1.0 - turn))
	walk.y += absf(sin(t * TAU * 1.75)) * .016 * sin(PI * t)
	_actor.global_position = walk


func _build_fence_return(ironwork: Node3D) -> void:
	if not ironwork or not ironwork.has_method("_mesh"):
		return
	var corner := StaticBody3D.new()
	corner.name = "KitchenFenceStoneReturn"
	add_child(corner)
	# The wider inner pier meets the low east footing, making a real
	# corner around which the figure can turn. Same meshes/materials as
	# the existing boundary, no additional shadow-eligible draws.
	for part in [
		[PIER_ART, RETURN_PIER, Vector3(.72, 2.09, .74), Vector3(.62, 2.07, .66)],
		[FOOTING_ART, Vector3(23.43, -.2, 1.12), Vector3(1.18, .49, .42), Vector3(1.18, .47, .42)],
	]:
		var stone := MeshInstance3D.new()
		stone.mesh = ironwork.call("_mesh", part[0]) as Mesh
		stone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		corner.add_child(stone)
		stone.global_position = part[1]
		stone.scale = part[2]
		var collision := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part[3]
		collision.shape = box
		corner.add_child(collision)
		collision.global_position = (part[1] as Vector3) + Vector3.UP * box.size.y * .5


func _clear(camera: Camera3D, point: Vector3, bits: int) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, point, bits, [_player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _drop() -> void:
	_qa_mark("lamp-drop")
	_armed = false
	_changed = true
	_fixture.top_level = true
	var rest := Transform3D(Basis.from_euler(Vector3(.18, .41, 1.42)), LAND + Vector3.UP * .17)
	_bulb.light_energy = 0.0
	_swing = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_swing.tween_property(_fixture, "global_transform", rest, .48)
	_swing.tween_callback(_land.bind(true))


func _land(play_cue: bool) -> void:
	if not _fixture:
		return
	_armed = false
	_changed = true
	GameState.day1_routine["kitchen_lamp_fallen"] = true
	_fixture.top_level = true
	_fixture.global_transform = Transform3D(Basis.from_euler(Vector3(.18, .41, 1.42)), LAND + Vector3.UP * .17)
	_bulb.light_energy = 0.0
	_lamp.rotation = _rotation
	if not is_instance_valid(_shards):
		_make_shards()
	if play_cue:
		_qa_mark("lamp-impact")
		var sound := load(GLASS_PATH) as AudioStream if ResourceLoader.exists(GLASS_PATH) else null
		_voice(LAND, sound if sound else IMPACT, -10.0, 1.22)
		_pending_note = true
		_time = 0.0
		_view_time = 0.0
		_show_window(true)


func _make_shards() -> void:
	_shards = Node3D.new()
	_shards.name = "GlassOnKitchenFloor"
	add_child(_shards)
	_shards.global_position = LAND
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(.68, .79, .72, .57)
	glass.roughness = .24
	glass.metallic_specular = .76
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 2081
	for i in 14:
		var tip := rng.randf_range(.015, .056)
		var surf := SurfaceTool.new()
		surf.begin(Mesh.PRIMITIVE_TRIANGLES)
		surf.add_vertex(Vector3(-tip, 0, .3 * tip))
		surf.add_vertex(Vector3(0, .003, -tip))
		surf.add_vertex(Vector3(tip * .44, 0, tip))
		surf.generate_normals()
		var shard := MeshInstance3D.new()
		shard.mesh = surf.commit()
		shard.material_override = glass
		shard.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_shards.add_child(shard)
		shard.position = Vector3(rng.randf_range(-.4,.4), .006, rng.randf_range(-.25,.36))
		shard.rotation.y = rng.randf() * TAU


func _show_window(show_actor: bool) -> void:
	_window = show_actor
	_departing = false
	if _actor_exit:
		_actor_exit.kill()
	if not _actor:
		return
	if show_actor:
		_actor.global_position = STRANGER
		_actor.rotation.y = -PI * .5
	_actor.visible = show_actor


func _reset() -> void:
	if _swing:
		_swing.kill()
	_fixture.top_level = false
	_fixture.transform = _rest
	_lamp.rotation = _rotation
	_bulb.light_energy = _rest_energy
	_changed = false
	_armed = false
	_pending_note = false
	_show_window(false)
	if is_instance_valid(_shards):
		_shards.queue_free()
	_shards = null


func _voice(point: Vector3, stream: AudioStream, db: float, pitch: float) -> void:
	var audio := AudioStreamPlayer3D.new()
	audio.stream = stream
	audio.volume_db = db
	audio.pitch_scale = pitch
	audio.unit_size = 1.6
	audio.max_distance = 13.0
	add_child(audio)
	audio.global_position = point
	audio.finished.connect(audio.queue_free)
	audio.play()


func _qa_mark(label: String) -> void:
	if OS.get_environment("XMAS_QA_CAPTURE") == "1":
		print("QA_MARK ", Engine.get_process_frames(), " ", label)
