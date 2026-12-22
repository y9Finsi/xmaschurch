extends Node
## A scene-local finishing pass. The road lives in the primary camera. The
## ordinary illuminated Demoness rig is seen by an otherwise empty child
## viewport only during her scene; no additional Window or copy of the world.

const DevelopPass := preload("res://scenes/dreams/snow_road/snow_road_develop_pass.gd")
const JourneyGrade := preload("res://scenes/dreams/snow_road/travel_grade.gd")
const INK_LAYER := 1 << 19
const MAX_INK_EDGE := 1600.0

var journey := JourneyGrade.new()
var _packet := DevelopPass.SharedFrame.new()
var _develop: DevelopPass
var _capture: DevelopPass
var _ink_view: SubViewport
var _ink_eye: Camera3D
var _eye: Camera3D
var _eye_original_stack: Compositor
var _eye_original_mask: int
var _eye_stack: Compositor
var _environment: Environment
var _demon: Node3D
var _linked_art: Array[SubViewport] = []
var _ambient_at_entry := .18
var _available := false

func configure(route: Node, environment: Environment, figure: Node3D) -> void:
	journey.configure(route)
	_environment = environment
	_demon = figure
	_ambient_at_entry = environment.ambient_light_energy
	# This paired HDR colour/depth pass targets the project's Forward+
	# renderer. Preserve the original camera and character on unsupported
	# renderers instead of dropping a paused or invisible character.
	_available = (RenderingServer.get_current_rendering_method() == "forward_plus"
		and RenderingServer.get_rendering_device() != null)
	if not _available:
		return
	_develop = DevelopPass.new()
	_develop.frame = _packet
	_capture = DevelopPass.new()
	_capture.capture_only = true
	_capture.frame = _packet
	# Godot also tests each light's own VisualInstance layer against a
	# camera's mask. Light3D.light_cull_mask alone only controls what it
	# illuminates, not whether the ink camera can see the light at all.
	# Only the authored neutral finale keys should enter this camera.
	if is_instance_valid(_demon):
		for child: Node in _demon.get_parent().find_children("*", "Light3D", true, false):
			var light := child as Light3D
			if is_instance_valid(light) and light.light_cull_mask == INK_LAYER:
				light.layers |= INK_LAYER
	# The child of the main viewport is rendered before its parent. It
	# inherits the exact same World3D, reflections and local light positions.
	_ink_view = SubViewport.new()
	_ink_view.name = "FinaleLitInk"
	_ink_view.size = Vector2i(16, 16)
	_ink_view.transparent_bg = true
	_ink_view.gui_disable_input = true
	_ink_view.world_3d = get_viewport().find_world_3d()
	_ink_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_ink_view)
	_ink_eye = Camera3D.new()
	_ink_eye.name = "FinaleLitInkCamera"
	_ink_eye.cull_mask = INK_LAYER
	var transparent_environment := environment.duplicate() as Environment
	transparent_environment.background_mode = Environment.BG_CLEAR_COLOR
	transparent_environment.glow_enabled = false
	_ink_eye.environment = transparent_environment
	var capture_stack := Compositor.new()
	capture_stack.compositor_effects = [_capture]
	_ink_eye.compositor = capture_stack
	_ink_view.add_child(_ink_eye)
	_ink_eye.make_current()
	RenderingServer.frame_pre_draw.connect(_before_draw)

func advance(player_z: float) -> void:
	journey.advance(player_z)
	# Only the fill is reduced. Local keys and camera/tonemap keep their
	# own stops, preserving snow's relief and each room's light accents.
	var fill := _ambient_at_entry * lerpf(.77, 1.0, journey.saturation)
	if not is_equal_approx(_environment.ambient_light_energy, fill):
		_environment.ambient_light_energy = fill
	if _ink_eye and not is_equal_approx(_ink_eye.environment.ambient_light_energy, fill):
		_ink_eye.environment.ambient_light_energy = fill

func _set_camera(next_eye: Camera3D) -> void:
	if next_eye == _eye:
		return
	_restore_camera()
	_eye = next_eye
	if not _eye:
		return
	_eye_original_mask = _eye.cull_mask
	_eye_original_stack = _eye.compositor
	_eye_stack = Compositor.new()
	var effects: Array[CompositorEffect] = []
	if _eye_original_stack:
		effects.assign(_eye_original_stack.compositor_effects)
	effects.append(_develop)
	_eye_stack.compositor_effects = effects
	_eye.compositor = _eye_stack

func _restore_camera() -> void:
	if is_instance_valid(_eye) and _eye.compositor == _eye_stack:
		_eye.cull_mask = _eye_original_mask
		_eye.compositor = _eye_original_stack
	_eye = null

func _reading_ink() -> MeshInstance3D:
	if not is_instance_valid(_demon) or not _demon.is_visible_in_tree():
		return null
	if _demon.has_method(&"finale_ink_mesh"):
		return _demon.call(&"finale_ink_mesh") as MeshInstance3D
	return _demon.get("_mesh") as MeshInstance3D

func _follow_ink_dependencies() -> void:
	# Paint and moving-normal textures must be ready for the ink camera,
	# then the ink camera before the main render. This only changes the
	# renderer's dependency, not the live rig or its place in the scene tree.
	for child: Node in _demon.find_children("*", "SubViewport", true, false):
		var paint := child as SubViewport
		if is_instance_valid(paint) and not _linked_art.has(paint):
			RenderingServer.viewport_set_parent_viewport(paint.get_viewport_rid(), _ink_view.get_viewport_rid())
			_linked_art.append(paint)

func _unlink_ink_dependencies() -> void:
	for paint in _linked_art:
		if is_instance_valid(paint) and paint.is_inside_tree():
			var parent := paint.get_parent().get_viewport()
			if is_instance_valid(parent):
				RenderingServer.viewport_set_parent_viewport(paint.get_viewport_rid(), parent.get_viewport_rid())
	_linked_art.clear()

func _before_draw() -> void:
	if not _available or not is_inside_tree():
		return
	var host := get_viewport()
	_set_camera(host.get_camera_3d())
	if not is_instance_valid(_eye):
		return
	var data := PackedFloat32Array([0., 0., journey.saturation, journey.middle_tone_dimming,
		_eye.near, _eye.far, 0., 0., 0., 0., 1., 0., 0., 0., 0., 0.])
	var ink := _reading_ink()
	var ready := _packet.usable()
	var visible := (ready and is_instance_valid(ink) and ink.layers == INK_LAYER
		and _eye.projection == Camera3D.PROJECTION_PERSPECTIVE)
	var working := not ready or visible or journey.saturation < .99999
	if _develop.enabled != working:
		_develop.enabled = working
	if visible:
		# Preserve the staged tilt, fov and aspect through the closeup.
		# View normals are indexed from the real projected camera, not screen
		# rectangles or a face bounding box.
		_eye.cull_mask = _eye_original_mask & ~INK_LAYER
		_ink_eye.global_transform = _eye.get_camera_transform()
		_ink_eye.projection = _eye.projection
		_ink_eye.keep_aspect = _eye.keep_aspect
		_ink_eye.fov = _eye.fov
		_ink_eye.near = _eye.near
		_ink_eye.far = _eye.far
		var logical_size := host.get_visible_rect().size
		var scale := minf(1.0, MAX_INK_EDGE / maxf(2.0, maxf(logical_size.x, logical_size.y)))
		var ink_size := Vector2i(maxi(2, roundi(logical_size.x * scale)), maxi(2, roundi(logical_size.y * scale)))
		if _ink_view.size != ink_size:
			_ink_view.size = ink_size
		_ink_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		_follow_ink_dependencies()
		var eye_space := _eye.get_camera_transform().affine_inverse()
		var norm := (eye_space.basis * ink.global_basis.z).normalized()
		var at := eye_space * ink.global_position
		var a := _eye.project_local_ray_normal(Vector2.ZERO)
		var b := _eye.project_local_ray_normal(logical_size)
		a /= -a.z
		b /= -b.z
		data[7] = 1.0
		data[8] = norm.x
		data[9] = norm.y
		data[10] = norm.z
		data[11] = -norm.dot(at)
		data[12] = a.x
		data[13] = a.y
		data[14] = b.x
		data[15] = b.y
	else:
		if _eye.cull_mask != _eye_original_mask:
			_eye.cull_mask = _eye_original_mask
		if _ink_view.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			_ink_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
			_ink_view.size = Vector2i(16,16)
			_unlink_ink_dependencies()
	_packet.update(data)

func _exit_tree() -> void:
	if RenderingServer.frame_pre_draw.is_connected(_before_draw):
		RenderingServer.frame_pre_draw.disconnect(_before_draw)
	_unlink_ink_dependencies()
	_restore_camera()
