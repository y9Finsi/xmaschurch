extends RefCounted
## Two outgoing shots with no physical move, extra dialogue or second cover.
## The same SceneHandoff owns input, opacity and the persistent sound bridge.
const GLINT := preload("res://scenes/dreams/snow_road/dream3_wake_glint.gdshader")
const PROFILE := preload("res://scenes/dreams/snow_road/dream3_wake_profile.gd")
const SWING := preload("res://scenes/dreams/snow_road/memory_swing.gd")

var _actor: Node3D
var _head: Node3D
var _lens: PhantomCamera3D
var _actor_rotation: Vector3
var _head_rotation: Vector3
var _fov := 75.0
var _arc: Tween
var _glint: MeshInstance3D
var _spark: ShaderMaterial
var _swing: Node3D
var _swing_processing := false
var _seat: Node3D
var _seat_pitch := 0.0
var _creak: AudioStreamPlayer3D
var _creak_db := 0.0


func _init(actor: Node3D, head: Node3D, lens: PhantomCamera3D) -> void:
	_actor = actor
	_head = head
	_lens = lens
	_actor_rotation = _actor.rotation
	_head_rotation = _head.rotation if is_instance_valid(_head) else Vector3.ZERO
	if is_instance_valid(_lens):
		_fov = _lens.fov


func family(stage: Node, audio: Node) -> void:
	var reflection_target: Vector3 = stage.glass_eye_line()
	_put_glint(stage.bottle, reflection_target)
	_arc = stage.create_tween()
	_arc.tween_callback(audio.exhale).set_delay(.26)
	_arc.parallel().tween_method(func(t: float):
		var release := smoothstep(.09, .96, t)
		_set_camera(reflection_target + Vector3(-.035, .025, 0.), release, 48.)
		if is_instance_valid(_spark):
			_spark.set_shader_parameter("pulse", .67 * smoothstep(.52, .96, t))
	, 0.0, 1.0, 1.12)
	await _arc.finished
	if is_instance_valid(_spark):
		_arc = stage.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_arc.tween_method(func(x: float): _spark.set_shader_parameter("pulse", x), .67, 0.0, PROFILE.FAMILY_CLOSE)


func father(stage: Node, audio: Node) -> void:
	var playground: Node3D = stage.playground
	var sight := playground.to_global(Vector3(.08, 1.03, -.48))
	for child in playground.get_children():
		if child.get_script() == SWING:
			_swing = child
			break
	if is_instance_valid(_swing):
		var pivots: Array = _swing.get("pivots")
		if pivots.size() > 1:
			_seat = pivots[1]
			_seat_pitch = _seat.rotation.x
			_swing_processing = _swing.is_processing()
			_swing.set_process(false)
		_creak = _swing.get("creak") as AudioStreamPlayer3D
	_arc = stage.create_tween()
	if is_instance_valid(_creak):
		_creak_db = _creak.volume_db
		_arc.tween_property(_creak, "volume_db", -62.0, .15)
		_arc.tween_callback(_creak.stop)
		_arc.parallel().tween_callback(audio.creak).set_delay(.98)
	else:
		_arc.tween_callback(audio.creak).set_delay(1.13)
	_arc.parallel().tween_method(func(t: float):
		var turn := smoothstep(.02, .74, t)
		var arc := smoothstep(0.0, .63, t)
		var settle := smoothstep(.63, 1.0, t)
		if is_instance_valid(_seat):
			var across := -.12 if _seat_pitch > 0.0 else .087
			_seat.rotation.x = lerpf(lerpf(_seat_pitch, across, arc), .011, settle)
		# Let the iron reach the end of its arc before the eye moves down.
		_set_camera(sight - Vector3.UP * .095 * settle, turn, 57.)
	, 0.0, 1.0, 1.24)
	await _arc.finished


func cancel() -> void:
	if _arc and _arc.is_valid():
		_arc.kill()
	if is_instance_valid(_glint):
		_glint.queue_free()
	if is_instance_valid(_actor):
		_actor.rotation = _actor_rotation
	if is_instance_valid(_head):
		_head.rotation = _head_rotation
	if is_instance_valid(_lens):
		_lens.fov = _fov
	if is_instance_valid(_seat):
		_seat.rotation.x = _seat_pitch
	if is_instance_valid(_swing) and is_instance_valid(_seat):
		_swing.set_process(_swing_processing)
	if is_instance_valid(_creak):
		_creak.volume_db = _creak_db


func _set_camera(point: Vector3, progress: float, fov: float) -> void:
	if not is_instance_valid(_head):
		return
	var d := _head.global_position.direction_to(point)
	var yaw := atan2(-d.x, -d.z)
	var pitch := atan2(d.y, Vector2(d.x, d.z).length())
	_actor.rotation.y = lerp_angle(_actor_rotation.y, yaw, progress)
	_head.rotation.x = lerpf(_head_rotation.x, pitch, progress)
	if is_instance_valid(_lens):
		_lens.fov = lerpf(_fov, fov, progress)


func _put_glint(bottle: Node3D, sight: Vector3) -> void:
	var shell := bottle.get_node_or_null("TiltedBottle/BlownGlass") as MeshInstance3D
	if not is_instance_valid(shell):
		return
	var face := shell.to_local(sight)
	var height := clampf(face.y + .13, .78, 2.07)
	var radius: float = bottle._glass_radius(height)
	var near_x := clampf(face.x + .32, -.85, .85)
	var normal := Vector3(near_x, 0., sqrt(radius * radius - near_x * near_x)).normalized()
	var position := normal * (radius + .018) + Vector3.UP * height
	var streak := QuadMesh.new()
	streak.size = Vector2(.106, .45)
	_spark = ShaderMaterial.new()
	_spark.shader = GLINT
	_spark.render_priority = 127
	_glint = MeshInstance3D.new()
	_glint.name = "WakeWindowReflection"
	_glint.mesh = streak
	_glint.material_override = _spark
	_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.add_child(_glint)
	_glint.transform = Transform3D(Basis.from_euler(Vector3(0., atan2(normal.x, normal.z), .016)), position)
