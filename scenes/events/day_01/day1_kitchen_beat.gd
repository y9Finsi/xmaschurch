extends Node3D
## Optional visual observation; neither looking at the lamp nor spotting the
## stranger is needed to read the note. The intact prop is shared with Day 3,
## so only the Day 1 transform and light are overridden, and restored on exit.
const CLICK := preload("res://assets/audio/foley_b/cassette_click.ogg")
const GLASS_PATH := "res://assets/audio/day1_v2/glass_break.wav"
const IMPACT := preload("res://assets/audio/foley_b/pendant_impact.ogg")
const STRANGER := Vector3(14.942, 2.01, -.12)
const LAND := Vector3(12.43, .045, 1.19)

var _lamp: Node3D
var _fixture: Node3D
var _bulb: OmniLight3D
var _pane: MeshInstance3D
var _player: CharacterBody3D
var _rest: Transform3D
var _rest_energy: float
var _swing: Tween
var _rotation: Vector3
var _time := 0.0
var _view_time := 0.0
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
	_fixture = _lamp.get_node("Модель светильника") as Node3D
	_bulb = _lamp.get_node("Свет") as OmniLight3D
	_rest = _fixture.transform
	_rest_energy = _bulb.light_energy
	_rotation = _lamp.rotation
	GameState.state_changed.connect(_sync)
	_sync.call_deferred()


func _sync() -> void:
	if GameState.day != 1 and _changed:
		_reset()
	elif GameState.day == 1 and not _changed and GameState.day1_routine.get("kitchen_lamp_fallen", false):
		_land(false)
	elif GameState.day == 1 and not _armed and not _changed and GameState.day1_routine.get("dishes_at_sink", []).size() == 3:
		arm()
	set_physics_process(GameState.day == 1 and GameState.phase == GameState.Phase.DAY)


func arm() -> void:
	if _armed or _changed or not _lamp:
		return
	_armed = true
	_time = 0.0
	_voice(_lamp.global_position - Vector3.UP * .71, CLICK, -13.0, .8)


func _physics_process(delta: float) -> void:
	if not is_instance_valid(_player):
		return
	var camera := get_viewport().get_camera_3d()
	if not camera:
		return
	if _armed and not _changed:
		_time += delta
		var view_point := _fixture.global_position + Vector3.DOWN * .15
		_lamp.rotation = _rotation + Vector3(.04, 0.0, .20) * sin(_time * 9.5)
		if (_time >= .72 and camera.is_position_in_frustum(view_point) and _clear(camera, view_point, 1)) or _time >= 4.6:
			_drop()
	elif _window:
		_time += delta
		if _time > 16.0:
			_show_window(false)
			return
		var pos := _player.global_position
		if not _player.can_move or pos.x < 9.35 or pos.x > 14.8 or pos.z > 2.94 or pos.z < -2.89 or pos.y > .55:
			return
		var dot := -camera.global_basis.z.dot(camera.global_position.direction_to(STRANGER))
		if dot > .78 and camera.is_position_in_frustum(STRANGER) and _clear(camera, STRANGER, 1):
			_view_time += delta
			if _view_time >= .12:
				GameState.day1_routine["woman_kitchen_seen"] = true
			if dot >= .94 and _view_time >= .16:
				_show_window(false)


func _clear(camera: Camera3D, point: Vector3, bits: int) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(camera.global_position, point, bits, [_player.get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


func _drop() -> void:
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
		var sound := load(GLASS_PATH) as AudioStream if ResourceLoader.exists(GLASS_PATH) else IMPACT
		_voice(LAND, sound, -10.0, 1.22)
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
	if not _pane or DisplayServer.get_name() == "headless":
		return
	var center := _pane.to_local(STRANGER)
	_pane.set_instance_shader_parameter("window_actor_center", Vector2(center.x, center.y))
	_pane.set_instance_shader_parameter("window_actor", .95 if show_actor else 0.0)


func _reset() -> void:
	if _swing:
		_swing.kill()
	_fixture.top_level = false
	_fixture.transform = _rest
	_lamp.rotation = _rotation
	_bulb.light_energy = _rest_energy
	_changed = false
	_armed = false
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
