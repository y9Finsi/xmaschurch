extends "res://scenes/dreams/snow_road/tableau_actor.gd"
## CharacterSprite still owns the route, prop anchors, pose cues and visibility.
## Parish close presentation covers front, rear, walking, seated and authored horror cels.
const CAST := {
	"day0_silhouette":"guest_scarf",
	"day1_01_oldwoman":"guest_woman",
	"day1_02_man":"guest_cap",
	"day1_03_boy":"guest_jacket",
	"day1_04_woman":"guest_braid",
	"day1_05_knows":"young_stand",
	"day1_06_silent":"guest_man",
}
const RESPONSE := {
	"bow_1":Vector3(.04,.09,.05), "bow_2":Vector3(.09,.18,.08),
	"offer_1":Vector3(-.02,-.04,-.12), "offer_2":Vector3(-.04,-.08,-.23),
	"reach_1":Vector3(.025,.04,-.13), "reach_2":Vector3(.04,.06,-.22),
	"tilt_1":Vector3(0,.09,0), "tilt_2":Vector3(0,.19,0), "tilt_3":Vector3(0,.31,0),
	"distorted_close":Vector3(-.06,.39,.08), "head_down":Vector3(0,-.08,0),
	"shame":Vector3(.04,.13,0), "down":Vector3(.035,.1,0), "sorrow":Vector3(.03,.11,0),
	"startled":Vector3(-.04,-.1,.06), "question":Vector3(0,-.13,0),
	"prayer":Vector3(.04,.09,-.12), "veil":Vector3(.03,.08,-.18),
	"door":Vector3(-.015,-.12,0), "fidget":Vector3(.02,.05,.09),
	"relief":Vector3(-.02,-.07,0), "winded":Vector3(.03,.07,.05),
	"up":Vector3(0,-.09,0), "waiting":Vector3(.007,.012,0), "still":Vector3(.018,-.015,0),
}
var host
var art_height := 1.
var target := Vector3.ZERO
# Heading is the world-space direction of the walk, never the billboard basis.
const TURN_DEADBAND := .12
const CLOSE_RIG_DISTANCE := 6.0
const CLOSE_CAST_BUDGET := 3
const CLOSE_EXIT_DISTANCE := 6.7
const CLOSE_RIG_GROUP := &"xmas_parish_close_candidates"
const CLOSE_RIG := preload("res://scenes/characters/parish_close_rig.gd")
const RIG_DIR := "res://assets/characters/parish_rigs/"
var _rear_source := ""
var _rear_art: Texture2D
var _walk_forward := Vector3.ZERO
var _show_rear := false
var _last_lod_dist := -1.0
var _close
var _close_visible := false
var _warm_frame := 0
var _failed_close_key := ""
var _lod_clock := .2
var _motion_bank := 0.
var _cue_age := 1.0
var _cue_goal := Vector3.ZERO
var _cue_from := Vector3.ZERO
var _special := false
var _crop := Vector2(0.,1.)
var _presentation_height := 1.
var _variant_key := ""
var inspection_rear := false
var inspection_walk := false
const VARIANT_DIR := RIG_DIR+"variants/"

static func studio_pose_keys() -> Dictionary:
	return CAST.duplicate()

func _present_key() -> String:
	if _special:
		return apartment_pose+"_distorted"
	return apartment_pose+"_rear" if _show_rear else apartment_pose

func _variant_folder(key: String) -> String:
	return (VARIANT_DIR if key.ends_with("_rear") or key.ends_with("_distorted") else RIG_DIR)+key+"/"

func _bind_surface_variant(key: String) -> void:
	var dir := _variant_folder(key)
	var has_surface := ResourceLoader.exists(dir+"normal.png") and ResourceLoader.exists(dir+"paper_field.png")
	_mat.set_shader_parameter("rear_has_surface",has_surface)
	if has_surface:
		_mat.set_shader_parameter("rear_normal",load(dir+"normal.png"))
		_mat.set_shader_parameter("rear_field",load(dir+"paper_field.png"))
	# Distorted eyes / reveal remain authored. Rear mask is a separate cel,
	# not a horizontal flip of the front character.
	var mask_path := dir+"surface_masks.png"
	var rear_mask: Texture2D
	if not _special and key.ends_with("_rear") and ResourceLoader.exists(mask_path):
		rear_mask = load(mask_path) as Texture2D
	var materials := rear_mask if _show_rear or _special else _front_materials
	_mat.set_shader_parameter("use_cast_materials",materials != null)
	_mat.set_shader_parameter("cast_materials",materials)
	var texture_path := dir+"drawing.png"
	_mat.set_shader_parameter("rear_drawing", load(texture_path) if ResourceLoader.exists(texture_path) else _rear_art)
	_mat.set_shader_parameter("rear_view",_show_rear or _special)

func _sync_geometry() -> void:
	if not current or not _paper:
		return
	var texels := float(current.get_meta("texels_per_m",512.))
	var canvas := Vector2(current.canvas_size)
	var foot := current.feet_pivot
	_quad.size = canvas/texels
	_paper.mesh = _quad
	_paper.position = Vector3((canvas.x*.5-foot.x)/texels,(foot.y-canvas.y*.5)/texels,0.)
	_crop = Vector2(0.,1.)
	_presentation_height = art_height
	if _special:
		# The old 64x96 cel was pinned to the original base sprite, not a
		# resized crop. Reproduce this geometry with the layered source.
		var base: Rect2i = host.base_texture.get_image().get_used_rect()
		var metres_per_pixel := art_height/float(maxi(1,base.size.y))
		_quad.size = Vector2(host.base_texture.get_size())*metres_per_pixel
		_paper.position = Vector3((host.base_texture.get_width()*.5-base.get_center().x)*metres_per_pixel,(base.end.y-host.base_texture.get_height()*.5)*metres_per_pixel,0.)
	elif host.visible_part < .999:
		var ref := load(current.reference_texture) as Texture2D
		var bounds := ref.get_image().get_used_rect()
		_presentation_height = float(bounds.size.y)/texels
		var floor_y := bounds.position.y + roundf(bounds.size.y*host.visible_part)
		_crop.y = floor_y/canvas.y
		_paper.position.y -= (foot.y-floor_y)/texels
		_paper.position.x = (canvas.x*.5-(bounds.position.x+bounds.size.x*.5))/texels
	_mat.set_shader_parameter("parish_visible_uv_y",_crop)
	var contact := get_node_or_null("Contact")
	if contact:
		contact.visible = host.visible_part >= .999
	if is_instance_valid(_close):
		_close.fit_card(_quad.size,_paper.position)


static func bind_card(card, original:Texture2D) -> Texture2D:
	var id:String = card.base_texture.resource_path.get_base_dir().get_file()
	if not CAST.has(id):return original
	var key:String = CAST[id]
	var actor = card.get_node_or_null("ParishDrawing")
	if not actor:
		actor = new()
		actor.name = "ParishDrawing"
		actor.apartment_pose = key
		card.add_child(actor)
	elif actor.apartment_pose != key:
		actor._drop_close()
		actor.apartment_pose = key
		actor.refresh_drawings()
	var enabled:bool = card.height>0.
	actor.visible = enabled
	actor._bind_rear_art(id)
	var special: bool = id == "day1_06_silent" and card.emotion == "distorted_close"
	if actor._special != special:
		actor._special = special
		actor._drop_close()
		actor._bind_surface_variant(actor._present_key())
	if not enabled:
		actor._drop_close()
	card.layers = 0 if enabled else 1
	actor._sync_geometry()
	actor.scale = Vector3.ONE * maxf(.01,card.height)/actor._presentation_height
	actor.target = Vector3.ZERO if special else RESPONSE.get(card.emotion,Vector3.ZERO)
	actor.alternate = id != "day1_06_silent"
	actor.scene_opacity = card.modulate.a * (1.-card.transparency)
	return original if special else load(actor.current.reference_texture) as Texture2D

# Only this adapter is used by the church walking scripts.
static func face_travel(card: Node, direction: Vector3) -> void:
	var actor := card.get_node_or_null("ParishDrawing")
	if actor and actor.has_method("set_travel_direction"):
		actor.set_travel_direction(direction)

func _bind_rear_art(id: String) -> void:
	if id == _rear_source:
		return
	_rear_source = id
	var path := "res://assets/characters/parishioners/%s/back.png" % id
	_rear_art = load(path) as Texture2D if ResourceLoader.exists(path) else null
	_mat.set_shader_parameter("rear_drawing", _rear_art)
	set_travel_direction(Vector3.ZERO)
	_bind_surface_variant(_present_key())

func set_travel_direction(direction: Vector3) -> void:
	direction.y = 0.0
	_walk_forward = direction.normalized() if direction.length_squared() > .000001 else Vector3.ZERO
	_update_travel_view()

func _update_travel_view() -> void:
	var rear := false
	var camera := get_viewport().get_camera_3d()
	if _rear_art and camera and _walk_forward != Vector3.ZERO:
		var eye := camera.global_position - global_position
		eye.y = 0.
		if eye.length_squared() > .000001:
			var relative := _walk_forward.dot(eye.normalized())
			# Hysteresis at the side avoids flickering between two paintings.
			rear = relative < (TURN_DEADBAND if _show_rear else -TURN_DEADBAND)
	if inspection_rear:
		rear = true
	if _show_rear != rear:
		_show_rear = rear
		_drop_close()
		_bind_surface_variant(_present_key())

func _ready() -> void:
	host = get_parent()
	add_to_group(CLOSE_RIG_GROUP)
	super._ready()

func _visibility_schedule() -> void:
	super._visibility_schedule()
	if not is_visible_in_tree():
		_drop_close()
	_motion_bank = 0.
	_lod_clock = .2

func refresh_drawings() -> void:
	super.refresh_drawings()
	if current:
		art_height = current.feet_pivot.y / float(current.get_meta("texels_per_m",512.))
	if motion_profile:
		motion_profile.relief = 1.44
		motion_profile.rim = 1.44
		motion_profile.highlights = 1.44
		motion_profile.line = .88
		_mat.set_shader_parameter("relief",1.44)
		_mat.set_shader_parameter("live_style",Vector4(1.44,motion_profile.contact,1.44,motion_profile.cel))
	if motion_profile and apartment_pose == "guest_jacket":
		# Same restriction as the full rig: no gaze/blink/drift on the minor.
		motion_profile.follow = false
		motion_profile.gaze = 0.0

func _candidate_score(camera: Camera3D) -> float:
	if not current or not motion_profile or not is_visible_in_tree():
		return INF
	if scene_opacity < .10 or _failed_close_key == _present_key():
		return INF
	var distance := camera.global_position.distance_to(global_position)
	if distance > (CLOSE_EXIT_DISTANCE if is_instance_valid(_close) else CLOSE_RIG_DISTANCE):
		return INF
	var center := global_position + global_basis.y * art_height * .60
	if not camera.is_position_in_frustum(center):
		return INF
	# Small stickiness avoids reallocating both targets while two actors are
	# equally near. Per-viewport selection stays independent of other worlds.
	return distance - (.62 if is_instance_valid(_close) else 0.)

func _earns_close(camera: Camera3D) -> bool:
	var mine := _candidate_score(camera)
	if mine == INF:
		return false
	var outranking := 0
	for entry in get_tree().get_nodes_in_group(CLOSE_RIG_GROUP):
		if entry == self or entry.get_viewport() != get_viewport():
			continue
		var score: float = entry._candidate_score(camera)
		if score < mine or (is_equal_approx(score,mine) and entry.get_instance_id() < get_instance_id()):
			outranking += 1
			if outranking >= CLOSE_CAST_BUDGET:
				return false
	return true

func _open_close() -> void:
	var key := _present_key()
	var dir := _variant_folder(key)
	var path := dir + key + ".rig.tres"
	var mask_path := dir + "surface_masks.png"
	var fields_path := VARIANT_DIR+"variant_fields.res" if key != apartment_pose else RIG_DIR+"parish_fields.res"
	if not ResourceLoader.exists(path) or not ResourceLoader.exists(mask_path) or not ResourceLoader.exists(fields_path):
		_failed_close_key = key
		return
	var pose := load(path) as SpriteRigDef
	var masks := load(mask_path) as Texture2D
	var fields := load(fields_path) as Resource
	if not pose or not masks or not fields:
		_failed_close_key = key
		return
	# A viewport import may still be pending in a live editor. Never replace
	# a working card with a blank texture.
	for layer in pose.layers:
		if not ResourceLoader.exists(layer.effective_texture_path()):
			_failed_close_key = key
			return
	_close = CLOSE_RIG.new()
	_close.name = "CloseParishRig"
	_close.configure(pose, fields, masks, motion_profile, float(current.get_meta("texels_per_m",512.)))
	add_child(_close)
	_close.fit_card(_quad.size,_paper.position)
	_close.set_variant_motion(_walk_forward != Vector3.ZERO or inspection_walk, host.visible_part < .999, _crop, not inspection_motion)
	_variant_key = key
	_close.set_presentation(scene_opacity, Vector3(gesture_body,look_beat,gesture_arm), 0, clock, _phase)
	_warm_frame = Engine.get_process_frames() + 3

func _drop_close() -> void:
	_close_visible = false
	if is_instance_valid(_paper):
		_paper.show()
	if not is_instance_valid(_close):
		return
	# Immediately deactivate the two offscreen render targets, then release
	# them. Distant and rear walkers allocate neither target.
	_close.hide()
	if _close._viewport:
		_close._viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _close._layers:
		_close._layers.render_target_update_mode = SubViewport.UPDATE_DISABLED
	remove_child(_close)
	_close.queue_free()
	_close = null

func _update_smart_lod(dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if not camera or not motion_profile:
		_drop_close()
		return
	if is_instance_valid(_close) and (_candidate_score(camera) == INF or _variant_key != _present_key()):
		_drop_close()
	_lod_clock += dt
	if _lod_clock >= .12:
		_lod_clock = 0.
		if not _earns_close(camera):
			_drop_close()
		elif not is_instance_valid(_close):
			# Give the nearby listening group full silhouettes, not just the
			# closest speaker. Release lower-ranked targets before allocation.
			for caster in get_tree().get_nodes_in_group(CLOSE_RIG_GROUP):
				if caster != self and caster.get_viewport() == get_viewport() and not caster._earns_close(camera):
					caster._drop_close()
			_open_close()
		var dist := camera.global_position.distance_to(global_position)
		if absf(dist - _last_lod_dist) > 1.0 or _last_lod_dist < 0.:
			_last_lod_dist = dist
			var detail := 1.0 - smoothstep(CLOSE_RIG_DISTANCE * .7, CLOSE_RIG_DISTANCE * 2.0, dist)
			_mat.set_shader_parameter("ink_line", lerpf(.34,.88,detail))
			_mat.set_shader_parameter("relief",1.44)
			_mat.set_shader_parameter("live_style",Vector4(1.44,motion_profile.contact,1.44,motion_profile.cel))
	if is_instance_valid(_close) and not _close_visible and Engine.get_process_frames() >= _warm_frame:
		_close_visible = true
		_paper.hide()

func set_render_layer(layer: int) -> void:
	super.set_render_layer(layer)
	if is_instance_valid(_close):
		_close.set_presentation(scene_opacity, Vector3(gesture_body,look_beat,gesture_arm), layer if _close_visible else 0, clock, _phase)

func _process(dt: float) -> void:
	_update_travel_view()
	var opacity: float = host.modulate.a * (1.-host.transparency)
	if not is_equal_approx(scene_opacity, opacity):
		scene_opacity = opacity
	_update_smart_lod(dt)
	if target != _cue_goal:
		_cue_from = Vector3(gesture_body,look_beat,gesture_arm)
		_cue_goal = target
		_cue_age = 0.
	_cue_age += dt
	var duration := .23 if _cue_goal != Vector3.ZERO else .38
	var pull := smoothstep(0.,duration,_cue_age)
	pull += .12*ACTING.settle(maxf(0.,_cue_age-duration),8.)
	var action := _cue_from.lerp(_cue_goal,pull)
	gesture_body = action.x
	look_beat = action.y
	gesture_arm = action.z
	_motion_bank += dt
	if is_instance_valid(_close) or _motion_bank >= 1.0/15.0:
		super._process(_motion_bank)
		var walking := _walk_forward != Vector3.ZERO or inspection_walk
		if walking and inspection_motion:
			var gait := sin(clock*(5.85 if apartment_pose=="guest_jacket" else 4.85)+_phase)
			_mat.set_shader_parameter("hinges",_hinges+Vector3(gait*.030,-gait*.019,gait*.062))
		_motion_bank = 0.
	if is_instance_valid(_close):
		_close.set_presentation(scene_opacity, action, _paper.layers if _close_visible else 0, clock, _phase)
		_close.set_variant_motion(_walk_forward != Vector3.ZERO or inspection_walk, host.visible_part < .999, _crop, not inspection_motion)

# Shared TableauActor now supports all dream poses too. The parish host uses
# its own per-viewport winner and rear/seat geometry, never a second viewport.
func _update_family_detail(_eye: Camera3D, _dt: float) -> void:
	pass
