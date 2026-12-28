extends Node3D
## Keeps Day 4's existing spectral painting/flicker/fade. Two spirits near
## the player can use a full layered render; distant ones remain one card.
const CLOSE := preload("res://scenes/characters/parish_close_rig.gd")
const ROOT := "res://assets/characters/parish_rigs/variants/"
const GROUP := &"xmas_parish_spirit_detail"
const CLOSE_SPIRIT_BUDGET := 2
var profile: LivePaintingProfile
var _close: SpriteRig3D
var _sprite: Sprite3D
var _warm := 0
var _clock := .2
var _age := 0.
var _phase := 0.
var _base_layers := 1

static func attach(sprite: Sprite3D, style: LivePaintingProfile) -> void:
	var part := new()
	part.name = "SpiritDetail"
	part.profile = style
	sprite.add_child(part)

func _ready() -> void:
	_sprite = get_parent() as Sprite3D
	_base_layers = _sprite.layers
	_phase = float(absi(get_path().hash()%71))*.13
	add_to_group(GROUP)
	visibility_changed.connect(_schedule)
	_schedule()

func _schedule() -> void:
	set_process(is_visible_in_tree())
	if not is_visible_in_tree():
		_drop()

func _drop() -> void:
	if _sprite:
		_sprite.layers = _base_layers
	if not is_instance_valid(_close):
		return
	_close.hide()
	if _close._viewport:
		_close._viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _close._layers:
		_close._layers.render_target_update_mode = SubViewport.UPDATE_DISABLED
	remove_child(_close)
	_close.queue_free()
	_close = null

func _score(camera: Camera3D) -> float:
	if not is_visible_in_tree() or _sprite.modulate.a < .05 or not camera.is_position_in_frustum(global_position):
		return INF
	var distance := camera.global_position.distance_to(global_position)
	return distance - (.55 if _close else 0.) if distance < (6.6 if _close else 6.0) else INF

func _earns_close(camera: Camera3D) -> bool:
	var mine := _score(camera)
	if mine == INF:
		return false
	var rank := 0
	for candidate in get_tree().get_nodes_in_group(GROUP):
		if candidate==self or candidate.get_viewport()!=get_viewport():
			continue
		var distance: float = candidate._score(camera)
		if distance < mine or (is_equal_approx(distance,mine) and candidate.get_instance_id()<get_instance_id()):
			rank += 1
			if rank>=CLOSE_SPIRIT_BUDGET:
				return false
	return true


func _open() -> void:
	var key := "guest_spirit_flip" if _sprite.flip_h else "guest_spirit"
	var path := ROOT+key+"/"+key+".rig.tres"
	var fields := ROOT+"variant_fields.res"
	if not ResourceLoader.exists(path) or not ResourceLoader.exists(fields):
		return
	var pose := load(path) as SpriteRigDef
	var masks := load(ROOT+key+"/surface_masks.png") as Texture2D
	if not pose or not masks:
		return
	_close = CLOSE.new()
	_close.name = "CloseSpiritRig"
	_close.configure(pose,load(fields),masks,profile,pose.canvas_size.y/1.76)
	_close.motion_profile.follow = false
	_close.motion_profile.gaze = 0.
	_close.camera_parallax = false
	add_child(_close)
	_close.fit_card(Vector2(_sprite.texture.get_size())*_sprite.pixel_size,Vector3.ZERO)
	_close.set_presentation(_sprite.modulate.a,Vector3.ZERO,0)
	_warm = Engine.get_process_frames()+3

func _process(dt: float) -> void:
	_clock += dt
	_age += dt
	var camera := get_viewport().get_camera_3d()
	if not camera:
		_drop()
		return
	if _clock > .12:
		_clock = 0.
		if not _earns_close(camera):
			_drop()
		elif not _close:
			for candidate in get_tree().get_nodes_in_group(GROUP):
				if candidate!=self and candidate.get_viewport()==get_viewport() and not candidate._earns_close(camera):
					candidate._drop()
			_open()
	if _close:
		var ready := Engine.get_process_frames() >= _warm
		_sprite.layers = 0 if ready else _base_layers
		_close._material.albedo_color = _sprite.modulate
		if _close._live_material:
			var pulse := .94+.038*sin(_age*5.7+_phase)+.022*sin(_age*11.3+_phase)
			_close._live_material.set_shader_parameter("readable_fill",_close.self_illumination*pulse)
		var hang := sin(_age*.87+_phase)
		var ghost := Vector3(.012*hang,-.047*sin(_age*1.14+_phase),.034*sin(_age*.73+_phase-.47))
		_close.set_presentation(_sprite.modulate.a,ghost,_base_layers if ready else 0,_age,_phase)
