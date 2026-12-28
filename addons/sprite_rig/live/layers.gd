@tool
extends SubViewport

## A low resolution normal/depth buffer. Uses the painted bones after animation.
const LAYER = preload("res://addons/sprite_rig/live/layer.gdshader")
const PARTS := {"legs":.08,"arm_left":.17,"head":.26,"torso":.36,"arm_right":.48,
	"eyes":.58,"brows":.61,"nose":.62,"mouth":.63,"hair":.78,"glove":.91}
var originals: Array[Sprite2D] = []
var proxies: Array[Sprite2D] = []
var _proxy_by_key: Dictionary = {}
var _registered_base: Texture2D

## Full-canvas pose map in the same coordinates as the original. A null
## override restores the current bind's fallback, including a missing one.
func set_registered_form(key: String, form: Texture2D = null) -> void:
	var proxy := _proxy_by_key.get(key) as Sprite2D
	if not proxy:
		return
	var material := proxy.material as ShaderMaterial
	var field := form if form else _registered_base
	material.set_shader_parameter("registered_normal", field)
	material.set_shader_parameter("has_registered_normal", field != null)
	request_update()

var source: SubViewport
var scale_ratio: Vector2
var sync_with_source := false
var _update_pending := false
var _source_quality := 0.5
var _coverage: Sprite2D
var _coverage_slope: Sprite2D
const COVERAGE := preload("res://addons/sprite_rig/live/interior_join.gdshader")

func _ready() -> void:
	# Nodes, tweens and stage callbacks can write bones after _process.
	# Snapshot the last state as a pair, immediately before rasterization.
	RenderingServer.frame_pre_draw.connect(_sync_at_draw)

func _sync_at_draw() -> void:
	if not is_instance_valid(source) or not get_parent().is_visible_in_tree():
		return
	if source.render_target_update_mode == UPDATE_DISABLED:
		return
	sync()
	render_target_update_mode = UPDATE_ONCE

func bind(rig: SpriteRig, profile: Resource, fallback: Texture2D = null) -> void:
	var library: Resource = profile.layer_fields
	source = rig.get_viewport() as SubViewport
	name = "MovingNormals"
	disable_3d = true
	transparent_bg = true
	gui_disable_input = true
	process_priority = 50
	set_buffer_scale(_source_quality)
	var host := get_parent() as Node3D
	var parent_visible: bool = is_instance_valid(host) and host.is_visible_in_tree()
	render_target_update_mode = UPDATE_ONCE if parent_visible else UPDATE_DISABLED
	_update_pending = false
	var old_by_key := _proxy_by_key.duplicate()
	_proxy_by_key.clear()
	originals.clear()
	proxies.clear()
	var canvas := Vector2(rig.rig_def.canvas_size)
	var diagnose := OS.get_cmdline_user_args().has("normal-ab")
	if fallback == null and not rig.rig_def.composite_normal.is_empty():
		fallback = load(rig.rig_def.composite_normal)
	_registered_base = fallback
	var reference: Texture2D
	var reference_path := rig.rig_def.reference_texture
	if not reference_path.is_empty() and ResourceLoader.exists(reference_path):
		reference = load(reference_path) as Texture2D
	_bind_coverage(rig, reference, fallback, profile.repair_join_coverage)
	for layer in rig.rig_def.get_draw_order():
		if layer.texture_path.is_empty() or not rig._bones.has(layer.key):
			continue
		var original := rig._bones[layer.key].get_node("Sprite") as Sprite2D
		var proxy: Sprite2D = old_by_key.get(layer.key)
		var shader: ShaderMaterial
		if is_instance_valid(proxy):
			old_by_key.erase(layer.key)
			shader = proxy.material as ShaderMaterial
			move_child(proxy, -1)
		else:
			proxy = Sprite2D.new()
			proxy.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			proxy.centered = false
			shader = ShaderMaterial.new()
			shader.shader = LAYER
			proxy.material = shader
			add_child(proxy)
		var source_texture := original.texture
		if source_texture is CanvasTexture:
			source_texture = (source_texture as CanvasTexture).diffuse_texture
		proxy.texture = source_texture
		shader.set_shader_parameter("has_registered_ink", reference != null)
		shader.set_shader_parameter("has_registered_normal", fallback != null)
		shader.set_shader_parameter("continuous_relief", profile.continuous_relief)
		if reference:
			shader.set_shader_parameter("registered_ink", reference)
		shader.set_shader_parameter("registered_normal", fallback)
		var has_packed := not layer.packed_texture_path.is_empty() and ResourceLoader.exists(layer.packed_texture_path) and layer.content_size.x > 0.0 and layer.content_size.y > 0.0
		var box := Vector4(0, 0, canvas.x, canvas.y)
		var uses_cut_maps: bool = not profile.continuous_relief or fallback == null or diagnose
		var norm_path := layer.effective_normal_path() if uses_cut_maps else ""
		var normal := (load(norm_path) as Texture2D) if not norm_path.is_empty() else fallback
		if normal:
			shader.set_shader_parameter("slope", normal)
			shader.set_shader_parameter("has_slope", true)
			var norm_is_cropped := uses_cut_maps and not layer.packed_normal_path.is_empty() and ResourceLoader.exists(layer.packed_normal_path) and has_packed
			shader.set_shader_parameter("slope_rect", layer.canvas_uv_rect(canvas) if norm_is_cropped else Vector4(0.0, 0.0, 1.0, 1.0))
		else:
			shader.set_shader_parameter("has_slope", false)
			shader.set_shader_parameter("slope_rect", Vector4(0.0, 0.0, 1.0, 1.0))
		if library and library.fields.has(layer.texture_path):
			box = library.bounds[layer.texture_path]
			shader.set_shader_parameter("field", library.fields[layer.texture_path])
			shader.set_shader_parameter("has_field", true)
		else:
			shader.set_shader_parameter("has_field", false)
		shader.set_shader_parameter("uv_rect", layer.canvas_uv_rect(canvas))
		shader.set_shader_parameter("staged_eye_layer", false)
		shader.set_shader_parameter("sleeve_warp_enabled", false)
		# Normal proxies use the same pigment UV as their visible sprite.
		# Field bounds are a separate coordinate system, not a Sprite2D
		# region (region UV carries a texture offset in canvas shaders).
		proxy.region_enabled = false
		proxy.offset = original.offset
		proxy.flip_h = original.flip_h
		proxy.flip_v = original.flip_v
		shader.set_shader_parameter("crop", box / Vector4(canvas.x, canvas.y, canvas.x, canvas.y))
		shader.set_shader_parameter("part", profile.layer_depths.get(layer.key, PARTS.get(layer.key, clampf(.1 + layer.z_index * .085, .03, .97))))
		shader.set_shader_parameter("volume", profile.volume if layer.key not in ["eyes", "mouth", "nose", "brows"] else 0.0)
		if rig.rig_def.id == profile.join_pose and layer.key in ["arm_left", "torso"]:
			shader.set_shader_parameter("join_zone", profile.join_zone)
		else:
			shader.set_shader_parameter("join_zone", Vector4.ZERO)
		originals.append(original)
		proxies.append(proxy)
		_proxy_by_key[layer.key] = proxy
	for unused_key in old_by_key:
		var old_proxy: Sprite2D = old_by_key[unused_key]
		if is_instance_valid(old_proxy):
			remove_child(old_proxy)
			old_proxy.queue_free()
	sync()

func set_buffer_scale(quality: float) -> void:
	_source_quality = quality
	if source:
		size = Vector2i(maxi(2, roundi(source.size.x * quality)), maxi(2, roundi(source.size.y * quality)))
		scale_ratio = Vector2(size) / Vector2(source.size)

func _bind_coverage(rig: SpriteRig, reference: Texture2D, normal: Texture2D, enabled: bool) -> void:
	if is_instance_valid(_coverage):
		_coverage.get_parent().remove_child(_coverage)
		_coverage.queue_free()
	if is_instance_valid(_coverage_slope):
		remove_child(_coverage_slope)
		_coverage_slope.queue_free()
	_coverage = null
	_coverage_slope = null
	if not enabled or not reference or not rig._bones.has("torso"):
		return
	var trunk := rig._bones["torso"] as Node2D
	var torso := rig.rig_def.get_layer("torso")
	var head := rig.rig_def.get_layer("head")
	var resolution := Vector2(rig.rig_def.canvas_size)
	var center_top := head.pivot.y / resolution.y if head else .16
	var center_bottom := torso.pivot.y / resolution.y
	_coverage = _new_cover(reference, normal, resolution, Vector2(center_top, center_bottom), false)
	_coverage.position = -torso.pivot
	_coverage.scale = resolution / reference.get_size()
	_coverage.z_as_relative = false
	_coverage.z_index = -100
	trunk.add_child(_coverage)
	_coverage_slope = _new_cover(reference, normal, resolution, Vector2(center_top, center_bottom), true)
	add_child(_coverage_slope)
	move_child(_coverage_slope, 0)

func _new_cover(reference: Texture2D, normal: Texture2D, resolution: Vector2, band: Vector2, normals: bool) -> Sprite2D:
	var cover := Sprite2D.new()
	cover.name = "RegisteredInterior" if not normals else "RegisteredInteriorNormal"
	cover.texture = reference
	cover.centered = false
	var mat := ShaderMaterial.new()
	mat.shader = COVERAGE
	mat.set_shader_parameter("canvas_size", resolution)
	mat.set_shader_parameter("body_band", band)
	mat.set_shader_parameter("write_normal", normals)
	mat.set_shader_parameter("has_join_normal", normal != null)
	if normal:
		mat.set_shader_parameter("join_normal", normal)
	cover.material = mat
	return cover

func request_update() -> void:
	_update_pending = true

func sync() -> void:
	# Both the process and pre-draw snapshots remain necessary: late tweens
	# can still move bones. Avoid queuing writes for the exact same state.
	if is_instance_valid(_coverage) and is_instance_valid(_coverage_slope):
		_coverage_slope.transform = _coverage.global_transform.scaled(scale_ratio)
	for i in proxies.size():
		var original := originals[i]
		var proxy := proxies[i]
		if not is_instance_valid(original) or not is_instance_valid(proxy):
			continue
		proxy.transform = original.global_transform.scaled(scale_ratio)
		if original.has_meta(&"sleeve_warp"):
			var warp: Dictionary = original.get_meta(&"sleeve_warp")
			var material := proxy.material as ShaderMaterial
			if not material.get_shader_parameter(&"sleeve_warp_enabled"):
				material.set_shader_parameter(&"sleeve_warp_enabled",true)
			# Moving components, such as delta, still reach the normal buffer
			# on the very first frame. The sleeve rectangle/band rarely change.
			var delta: Vector4 = warp["delta"]
			if material.get_shader_parameter(&"sleeve_warp_delta") != delta:
				material.set_shader_parameter(&"sleeve_warp_delta",delta)
			var translation: Vector2 = warp["translation"]
			if material.get_shader_parameter(&"sleeve_warp_translation") != translation:
				material.set_shader_parameter(&"sleeve_warp_translation",translation)
			var rect: Vector4 = warp["rect"]
			if material.get_shader_parameter(&"sleeve_warp_rect") != rect:
				material.set_shader_parameter(&"sleeve_warp_rect",rect)
			var band: Vector2 = warp["band"]
			if material.get_shader_parameter(&"sleeve_warp_band") != band:
				material.set_shader_parameter(&"sleeve_warp_band",band)

func _process(_dt: float) -> void:
	if not is_instance_valid(source) or not get_parent().is_visible_in_tree():
		return
	if sync_with_source:
		if not _update_pending:
			return
		_update_pending = false
	elif source.render_target_update_mode == UPDATE_DISABLED:
		return
	sync()
	render_target_update_mode = UPDATE_ONCE
