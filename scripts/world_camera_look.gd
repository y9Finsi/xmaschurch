extends Node
## One persistent, pre-HUD world finish for every active gameplay Camera3D.
## Teal Gold Lite by MontesColor: https://montescolor.itch.io/free-teal-gold-lut
## A local 65%-strength bake of the authorized Rec.709 LUT. No source pack is included.
## Derive two gentler tables from that existing asset, once, in display space.
## The native Environment owns color when available; the canvas never grades twice.

const GRADE_PATH := "res://assets/luts/local/teal_gold_lite_65.png"
const FINISH := preload("res://assets/shaders/world_camera_finish.gdshader")
const PixelDither := preload("res://scripts/pixel_dither.gd")
const GRADE_META := &"xmas_shared_camera_grade"
const CANVAS_GRADE_META := &"xmas_camera_canvas_owns_grade"
const VOLUME_SIZE := 48
const COLUMNS := 8
const LOOK_LAYER := -2
# Fractions of the existing 65%-strength table, not a second color transform.
const WORLD_GRADE_BLEND := .57 # approximately 37% of the source look
const DREAM_GRADE_BLEND := .36 # approximately 23% of the source look
const WORLD_BRIGHTNESS := .97
const WORLD_VIGNETTE := .20
const DREAM_BRIGHTNESS := .99
const DREAM_VIGNETTE := .14
const MONO_GRAIN := .03
const PSX_AMOUNT := .38

# Realistic Photography Camera (TuniTem, CC0 1.0):
# https://godotshaders.com/shader/realistic-photography-camera/
# (aperture, shutter denominator, ISO, calibrated scene EV). The game already
# has the authored exposure and tonemap; calibrate to that exposure instead of
# imposing the demo's base_ev or installing another CameraAttributes resource.
# The previous calibration remains ±0.025 EV for exteriors and directed cuts.
# The three ordinary indoor profiles below use the author’s exact CameraLab export.
const PHOTO_DAY_OUT := Vector4(5.6, 125., 100., 23.94)
const PHOTO_DAY_IN := Vector4(4.66, 69., 620., 20.32)
const PHOTO_EVENING_OUT := Vector4(4., 90., 400., 20.48)
const PHOTO_EVENING_IN := Vector4(2.32, 94., 521., 18.62)
const PHOTO_NIGHT_OUT := Vector4(2.8, 60., 800., 17.86)
const PHOTO_NIGHT_IN := Vector4(1.15, 63., 953., 15.72)
const PHOTO_DREAM_OUT := Vector4(2.8, 100., 640., 18.93)
const PHOTO_DREAM_IN := Vector4(4., 100., 400., 20.65)
const PHOTO_RESPONSE := 2.4
# Author's CameraLab exports: exact effective exposure, manual grain,
# vignette, EV trim and far/near DOF. Exposure is already calibrated to the
# existing lit scene; do not meter these through the old ±.025 EV clamp.
const AUTHOR_INTERIORS := {
	"day_inside": {"response": Vector2(1.818922, .0289), "vignette": .15, "ev_trim": .46,
		"dof": Vector3(35.3, 15.4, .07), "near": Vector2(.05, .05)},
	"evening_inside": {"response": Vector2(.88175267, .0412), "vignette": .30, "ev_trim": -.20,
		"dof": Vector3(42.6, 5., .14), "near": Vector2(2., 1.)},
	"night_inside": {"response": Vector2(1.27626586, .0894), "vignette": .86, "ev_trim": -.24,
		"dof": Vector3(50.6, 9.8, .10), "near": Vector2(2., 1.)},
}
# Original calibrated interiors remain available for dedicated cinematics.
const LEGACY_DAY_IN := Vector4(4., 80., 400., 20.33)
const LEGACY_EVENING_IN := Vector4(2.8, 80., 640., 18.62)
const LEGACY_NIGHT_IN := Vector4(2.8, 80., 640., 18.60)
var _auto_vignette := WORLD_VIGNETTE
var _vignette := WORLD_VIGNETTE
var _author_interior: Dictionary = {}
var _author_outside := 1.0
var _camera_outside := 1.0
var _author_gameplay := false
var _author_phase_key := ""
var _canvas_environment: Environment
var _canvas_previous_grade: Texture
var _production_display_grade := false
var _display_lut_mix := 0.0
var _dof_camera: Camera3D
var _dof_original: CameraAttributes
var _dof_owned: CameraAttributesPractical

var _lab_camera: Camera3D
var _lab: Dictionary = {}
var _auto_profile := PHOTO_DAY_OUT
var _auto_response := Vector2(1., .015)
var _lab_lut_overridden := false
var _pixel_dither_active := false
var _pixel_dither_lookup: ImageTexture
var _pixel_dither_lookup_key := ""
var _pixel_dither_settings: Dictionary = {}

var _photo_enabled := true
var _photo_context := ""
var _photo_profile := Vector4.ZERO
var _photo_response := Vector2(1., .015) # exposure multiplier, grain amplitude
var _photo_lite := false
var _photo_scene_id := 0
var _photo_camera_id := 0

var _grade: Texture3D
var _dream_grade: Texture3D
var _active_grade: Texture3D
var _directed_dream := false
var _grade_owner := "none"
var _screen := CanvasLayer.new()
var _finish := ShaderMaterial.new()
var _native_supported := false
var _use_display_grade := false
var _hdr_canvas := false
var _psx_enabled := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 150
	_native_supported = RenderingServer.get_current_rendering_method() == "forward_plus"
	_build_grades()
	_build_finish()
	_active_grade = _grade
	_sync_psx()
	TapePreferences.changed.connect(_sync_psx)
	_process(0.0)


func _build_grades() -> void:
	var source := load(GRADE_PATH) as Texture2D
	if source == null:
		push_warning("WorldCameraLook: Teal Gold Lite texture needs importing.")
		return
	var strip := source.get_image()
	if strip == null or strip.get_width() != VOLUME_SIZE * COLUMNS or strip.get_height() != VOLUME_SIZE * (VOLUME_SIZE / COLUMNS):
		push_warning("WorldCameraLook: unexpected Teal Gold Lite atlas dimensions.")
		return
	strip.convert(Image.FORMAT_RGB8)
	var world_slices: Array[Image] = []
	var dream_slices: Array[Image] = []
	var ramp := PackedByteArray()
	ramp.resize(VOLUME_SIZE)
	for step in VOLUME_SIZE:
		ramp[step] = roundi(255.0 * float(step) / float(VOLUME_SIZE - 1))
	# Existing atlas layout: R across X, G across Y, B across the 48 slices.
	# Mix with its neutral RGB lattice in-place on small temporary byte arrays.
	# No import or new texture asset; both volumes total about 648 KiB RGB8.
	for z in VOLUME_SIZE:
		var origin := Vector2i((z % COLUMNS) * VOLUME_SIZE, (z / COLUMNS) * VOLUME_SIZE)
		var pixels := strip.get_region(Rect2i(origin, Vector2i(VOLUME_SIZE, VOLUME_SIZE))).get_data()
		var world_pixels := pixels.duplicate()
		var dream_pixels := pixels.duplicate()
		for y in VOLUME_SIZE:
			for x in VOLUME_SIZE:
				var at := (y * VOLUME_SIZE + x) * 3
				world_pixels[at] = roundi(lerpf(ramp[x], pixels[at], WORLD_GRADE_BLEND))
				world_pixels[at + 1] = roundi(lerpf(ramp[y], pixels[at + 1], WORLD_GRADE_BLEND))
				world_pixels[at + 2] = roundi(lerpf(ramp[z], pixels[at + 2], WORLD_GRADE_BLEND))
				dream_pixels[at] = roundi(lerpf(ramp[x], pixels[at], DREAM_GRADE_BLEND))
				dream_pixels[at + 1] = roundi(lerpf(ramp[y], pixels[at + 1], DREAM_GRADE_BLEND))
				dream_pixels[at + 2] = roundi(lerpf(ramp[z], pixels[at + 2], DREAM_GRADE_BLEND))
		world_slices.append(Image.create_from_data(VOLUME_SIZE, VOLUME_SIZE, false, Image.FORMAT_RGB8, world_pixels))
		dream_slices.append(Image.create_from_data(VOLUME_SIZE, VOLUME_SIZE, false, Image.FORMAT_RGB8, dream_pixels))
	_grade = _create_volume(world_slices, "world")
	_dream_grade = _create_volume(dream_slices, "dream")


func _create_volume(slices: Array[Image], label: String) -> Texture3D:
	var volume := ImageTexture3D.new()
	if volume.create(Image.FORMAT_RGB8, VOLUME_SIZE, VOLUME_SIZE, VOLUME_SIZE, false, slices) != OK:
		push_warning("WorldCameraLook: could not allocate " + label + " LUT.")
		return null
	return volume


func _build_finish() -> void:
	_screen.name = "WorldCameraFinish"
	# After the threat vignette (-3), below authored cuts (-1) and CanvasLayer HUD.
	_screen.layer = LOOK_LAYER
	_screen.hide()
	add_child(_screen)
	var back_buffer := BackBufferCopy.new()
	back_buffer.name = "CurrentWorldFrame"
	back_buffer.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	_screen.add_child(back_buffer)
	var frame := ColorRect.new()
	frame.name = "VignetteAndMonoGrain"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_screen.add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_finish.shader = FINISH
	_finish.set_shader_parameter(&"world_brightness", WORLD_BRIGHTNESS)
	_finish.set_shader_parameter(&"vignette_strength", WORLD_VIGNETTE)
	_finish.set_shader_parameter(&"grain_strength", MONO_GRAIN)
	if _grade != null:
		_finish.set_shader_parameter(&"display_grade", _grade)
		_finish.set_shader_parameter(&"secondary_display_grade", _grade)
	frame.material = _finish


## Diagnostic A/B switch. No input binding or persisted preference; all game
## paths use the photographic profile by default.
func set_photography_enabled(enabled: bool) -> void:
	_photo_enabled = enabled
	_finish.set_shader_parameter(&"photographic_enabled", enabled)


## Debug camera and normal gameplay share the author's indoor profiles and
## the original calibrated exterior/dream profiles.
func camera_lab_profiles() -> Dictionary:
	return {
		"day_outside": PHOTO_DAY_OUT, "day_inside": PHOTO_DAY_IN,
		"evening_outside": PHOTO_EVENING_OUT, "evening_inside": PHOTO_EVENING_IN,
		"night_outside": PHOTO_NIGHT_OUT, "night_inside": PHOTO_NIGHT_IN,
		"dream_outside": PHOTO_DREAM_OUT, "dream_inside": PHOTO_DREAM_IN,
	}


func camera_lab_auto() -> Dictionary:
	return {"profile": _auto_profile, "response": _auto_response,
		"context": _photo_context, "vignette": _auto_vignette,
		"author_gameplay": _author_gameplay, "author_ev_trim": float(_author_interior.get("ev_trim", 0.0)) * (1.0 - _author_outside)}


func camera_lab_profile_defaults(key: String) -> Dictionary:
	return AUTHOR_INTERIORS.get(key, {}).duplicate()


func set_camera_lab_preview(camera: Camera3D, settings: Dictionary) -> void:
	if not OS.is_debug_build() or not is_instance_valid(camera) or camera != get_viewport().get_camera_3d():
		return
	_lab_camera = camera
	_lab = settings.duplicate()
	_sync_pixel_dither(settings.get("pixel_dither", {}))
	_process(0.0)


func clear_camera_lab_preview(camera: Camera3D) -> void:
	if camera != _lab_camera:
		return
	_lab_camera = null
	_lab.clear()
	_clear_pixel_dither()
	_photo_camera_id = 0 # re-meter the restored gameplay camera immediately
	_restore_lab_grade()
	_process(0.0)


## Shared production preset or a temporary, debug-only CameraLab override.
## The CPU table is rebuilt only for new palette entries/levels, never per
## fragment or when another photographic slider changes.
func _sync_pixel_dither(settings: Dictionary) -> void:
	var enabled := bool(settings.get("enabled", false))
	var intensity := clampf(float(settings.get("intensity", 1.0)), 0.0, 1.0)
	var wanted := enabled and intensity > 0.0
	if settings == _pixel_dither_settings and wanted == _pixel_dither_active:
		return
	if not wanted:
		if _pixel_dither_active:
			_finish.set_shader_parameter(&"pixel_dither_enabled", false)
		_pixel_dither_active = false
		_pixel_dither_settings = settings.duplicate(true)
		return
	var use_palette := str(settings.get("mode", "palette")) == "palette"
	var levels := clampi(int(settings.get("levels", 16)), 2, 16)
	if use_palette:
		var colors: Array = settings.get("palette_hex", PixelDither.EGA16)
		var key := JSON.stringify([levels, colors])
		if key != _pixel_dither_lookup_key or _pixel_dither_lookup == null:
			var image := PixelDither.build_lookup(levels, colors)
			if image == null:
				# Never allow an invalid palette to sample a stale LUT.
				_clear_pixel_dither()
				return
			_pixel_dither_lookup = ImageTexture.create_from_image(image)
			_pixel_dither_lookup_key = key
			_finish.set_shader_parameter(&"pixel_dither_palette_lookup", _pixel_dither_lookup)
	elif _pixel_dither_lookup != null:
		# RGB mode has no lookup; release a temporary debug palette on return.
		_finish.set_shader_parameter(&"pixel_dither_palette_lookup", null)
		_pixel_dither_lookup = null
		_pixel_dither_lookup_key = ""
	_finish.set_shader_parameter(&"pixel_dither_use_palette", use_palette)
	_finish.set_shader_parameter(&"pixel_dither_levels", levels)
	_finish.set_shader_parameter(&"pixel_dither_threshold", clampf(float(settings.get("threshold", .5)), 0., 1.))
	_finish.set_shader_parameter(&"pixel_dither_ordered", bool(settings.get("dithering", false)))
	_finish.set_shader_parameter(&"pixel_dither_size", clampi(int(settings.get("dithering_size", 2)), 1, 16))
	_finish.set_shader_parameter(&"pixel_dither_scale", clampi(int(settings.get("pixel_size", 2)), 1, 64))
	_finish.set_shader_parameter(&"pixel_dither_intensity", intensity)
	_finish.set_shader_parameter(&"pixel_dither_enabled", true)
	_pixel_dither_settings = settings.duplicate(true)
	_pixel_dither_active = true


func _clear_pixel_dither() -> void:
	if _pixel_dither_active:
		_finish.set_shader_parameter(&"pixel_dither_enabled", false)
	_pixel_dither_active = false
	if _pixel_dither_lookup != null:
		_finish.set_shader_parameter(&"pixel_dither_palette_lookup", null)
	_pixel_dither_lookup = null
	_pixel_dither_lookup_key = ""
	_pixel_dither_settings.clear()


func get_pixel_dither_status() -> Dictionary:
	return {
		"active": _pixel_dither_active,
		"settings": _pixel_dither_settings.duplicate(true),
		"lookup_size": Vector2i(_pixel_dither_lookup.get_width(), _pixel_dither_lookup.get_height()) if _pixel_dither_lookup != null else Vector2i.ZERO,
		"legacy_psx_effective": (PSX_AMOUNT if _psx_enabled else 0.0) * (1.0 - float(_pixel_dither_settings.get("intensity", 0.0)) if _pixel_dither_active else 1.0),
	}


static func _photometry(profile: Vector4, debug_range := false) -> Vector2:
	# TuniTem's source light gathering and photon/read noise model, evaluated
	# once per profile blend on CPU instead of per screen pixel. Scene EV
	# compensates the already-lit/tonemapped world, not a second exposure pass.
	var shutter_speed := 1.0 / profile.y
	var light_gathering := shutter_speed / (profile.x * profile.x)
	var scene_ev := profile.w + log(light_gathering * profile.z / 100.) / log(2.)
	var ev_limit := 3.0 if debug_range else .025
	var exposure_multiplier := pow(2., clampf(scene_ev - 12., -ev_limit, ev_limit))
	var photon_noise := sqrt(1.0 / maxf(light_gathering, .0001))
	var read_noise := sqrt(profile.z / 100.)
	# Preserve the art direction: much weaker noise than the demo, slight ISO
	# bias, and no colored sparkle in deep black or saturated local lighting.
	var iso_weight := lerpf(.65, 1.15, smoothstep(100., 800., profile.z))
	var grain := clampf(photon_noise * read_noise * .01 * .024 * iso_weight, .008, .021)
	return Vector2(exposure_multiplier, grain)


func _sync_photography(camera: Camera3D, path: String, delta: float) -> void:
	var scene := get_tree().current_scene
	if not is_instance_valid(scene) or path.is_empty():
		return
	var outside := 1.0
	var indoor := LEGACY_EVENING_IN
	var outdoor := PHOTO_EVENING_OUT
	var context := "evening"
	var lab_active := camera == _lab_camera and not _lab.is_empty()
	_author_gameplay = path == "res://main.tscn" and (bool(_lab.get("author_gameplay", false)) if lab_active else _is_player_camera(camera))
	_author_interior = {}
	_author_outside = 1.0
	_author_phase_key = ""
	if path == "res://main.tscn":
		var lighting := get_tree().get_first_node_in_group(&"aaa_lighting_controller")
		if is_instance_valid(lighting) and lighting.has_method(&"get_camera_outdoor_mix"):
			outside = float(lighting.call(&"get_camera_outdoor_mix"))
		match GameState.phase:
			GameState.Phase.DAY:
				context = "day"
				indoor = PHOTO_DAY_IN if _author_gameplay else LEGACY_DAY_IN
				outdoor = PHOTO_DAY_OUT
			GameState.Phase.NIGHT:
				context = "night"
				indoor = PHOTO_NIGHT_IN if _author_gameplay else LEGACY_NIGHT_IN
				outdoor = PHOTO_NIGHT_OUT
			_:
				indoor = PHOTO_EVENING_IN if _author_gameplay else LEGACY_EVENING_IN
		if _author_gameplay:
			_author_phase_key = context + "_inside"
			_author_interior = AUTHOR_INTERIORS[_author_phase_key]
			_author_outside = clampf(outside, 0.0, 1.0)
	elif _directed_dream:
		context = "dream"
		indoor = PHOTO_DREAM_IN
		outdoor = PHOTO_DREAM_OUT
		# Dream 0 switches between active authored apartment and outdoor sets.
		# The stairwell shares the yard's air, but is still a covered space.
		match path:
			"res://scenes/dreams/dream_0.tscn":
				var apartment := scene.get_node_or_null("Apartment") as Node3D
				if (is_instance_valid(apartment) and apartment.visible) or bool(scene.get("_in_stairwell")) or scene.has_node("FinaleVoid"):
					outside = 0.0
			"res://scenes/dreams/dream_1.tscn", "res://scenes/dreams/dream_2.tscn":
				outside = 0.0
			"res://scenes/dreams/marusia_festive_dream/festive_dream.tscn":
				# The holiday room becomes an exterior winter landscape with
				# the authored reveal. Follow its already-smoothed progression.
				outside = clampf(float(scene.get("reveal")), 0.0, 1.0)
	# Blend exposure/noise output, not raw EV parameters (nonlinear ratios
	# would otherwise briefly brighten doorways), and never reset during motion.
	_camera_outside = outside
	_photo_context = context + ("_outside" if outside >= .95 else ("_inside" if outside <= .05 else "_threshold"))
	_photo_profile = indoor.lerp(outdoor, outside)
	var indoor_response: Vector2 = _author_interior.get("response", _photometry(indoor))
	var target := indoor_response.lerp(_photometry(outdoor), outside)
	var default_vignette := DREAM_VIGNETTE if _directed_dream else WORLD_VIGNETTE
	var target_vignette := lerpf(float(_author_interior.get("vignette", default_vignette)), default_vignette, outside)
	_auto_profile = _photo_profile
	_auto_response = target
	_auto_vignette = target_vignette
	if lab_active:
		_photo_profile = _lab.get("profile", _auto_profile)
		# Untouched auto keeps the exact doorway blend. Manually entered
		# optics use a wider EV range for inspection only.
		if bool(_lab.get("manual_optics", false)):
			target = _photometry(_photo_profile, true)
		target.x = clampf(target.x * pow(2., float(_lab.get("ev_trim", 0.0))), .0625, 16.0)
		target.y = float(_lab.get("grain", target.y))
		target_vignette = float(_lab.get("vignette", target_vignette))
	var scene_id := scene.get_instance_id()
	var camera_id := camera.get_instance_id()
	var snap := scene_id != _photo_scene_id or camera_id != _photo_camera_id
	_photo_scene_id = scene_id
	_photo_camera_id = camera_id
	var response := 1.0 if snap or lab_active else 1.0 - exp(-maxf(delta, 0.) * PHOTO_RESPONSE)
	var next := _photo_response.lerp(target, response)
	var next_vignette := lerpf(_vignette, target_vignette, response)
	# Compare the actual next value, not approximate per-frame step size:
	# the old comparison stalled some fully settled authored values short
	# of the target. Snap only once the remaining difference is negligible.
	if next.distance_to(target) < .00001:
		next = target
	if absf(next_vignette - target_vignette) < .00001:
		next_vignette = target_vignette
	if snap or next_vignette != _vignette:
		_vignette = next_vignette
		_finish.set_shader_parameter(&"vignette_strength", _vignette)
	if snap or next != _photo_response:
		_photo_response = next
		_finish.set_shader_parameter(&"photo_exposure_multiplier", next.x)
		_finish.set_shader_parameter(&"photo_grain_strength", next.y)
	var lite := not _native_supported or TapePreferences.uses_low_render_budget()
	if lite != _photo_lite:
		_photo_lite = lite
		_finish.set_shader_parameter(&"photo_lite", lite)


func _sync_psx() -> void:
	var enabled := TapePreferences.psx_camera_enabled and not TapePreferences.uses_low_render_budget()
	if _psx_enabled == enabled:
		return
	_psx_enabled = enabled
	_finish.set_shader_parameter(&"psx_amount", PSX_AMOUNT if _psx_enabled else 0.0)


func _scene_path() -> String:
	var scene := get_tree().current_scene
	return scene.scene_file_path if is_instance_valid(scene) else ""


func _sync_directed_look(scene_path: String) -> void:
	# Dream fog, the Red Room, memory lighting and the Snow Road ink/develop
	# compositor are authored separately. Don't make their final color as dense
	# as the daily world, and don't alter their environments' other properties.
	if scene_path.is_empty():
		return # SceneHandoff can temporarily have no current_scene.
	var dream := scene_path.begins_with("res://scenes/dreams/")
	if dream == _directed_dream:
		return
	_directed_dream = dream
	_active_grade = _dream_grade if dream else _grade
	if _active_grade != null:
		_finish.set_shader_parameter(&"display_grade", _active_grade)
	_finish.set_shader_parameter(&"world_brightness", DREAM_BRIGHTNESS if dream else WORLD_BRIGHTNESS)


func _has_authored_table(env: Environment, allow_shared_world: bool) -> bool:
	# ChurchWorldLut already negotiates this shared slot in the ordinary world.
	# A private camera/dream LUT, if authored, is not ours to overwrite or stack.
	if env == null or env.adjustment_color_correction == null or allow_shared_world:
		return false
	return not env.has_meta(GRADE_META) or env.adjustment_color_correction != env.get_meta(GRADE_META)


func _can_enable_native(env: Environment) -> bool:
	# Don't activate dormant, non-neutral authored adjustments while enabling
	# our LUT. A neutral environment or one with active adjustments is safe.
	return env.adjustment_enabled or (is_equal_approx(env.adjustment_brightness, 1.0)
		and is_equal_approx(env.adjustment_contrast, 1.0)
		and is_equal_approx(env.adjustment_saturation, 1.0))


func _apply_to_environment(env: Environment, grade: Texture3D) -> void:
	# Keep authored brightness, contrast, saturation, exposure, fog, glow and sky.
	# Both this controller and ChurchWorldLut use a single color-correction slot.
	if not env.has_meta(GRADE_META) or env.get_meta(GRADE_META) != grade:
		env.set_meta(GRADE_META, grade)
	if env.adjustment_color_correction != grade:
		env.adjustment_color_correction = grade
	if not env.adjustment_enabled:
		env.adjustment_enabled = true


func get_look_status() -> Dictionary:
	var lut_strength := .65 * (DREAM_GRADE_BLEND if _directed_dream else WORLD_GRADE_BLEND) if _grade_owner in ["native", "canvas"] else 0.0
	if _grade_owner == "interior_canvas":
		lut_strength = .65 * lerpf(DREAM_GRADE_BLEND, WORLD_GRADE_BLEND, _display_lut_mix)
	if _grade_owner == "debug_canvas":
		lut_strength = .65 * (DREAM_GRADE_BLEND if _lab.get("lut_mode") == "dream" else WORLD_GRADE_BLEND) * float(_lab.get("lut_strength", 1.0))
	return {
		"directed_dream": _directed_dream,
		"grade_owner": _grade_owner,
		"effective_lut_strength": lut_strength,
		"world_brightness": DREAM_BRIGHTNESS if _directed_dream else WORLD_BRIGHTNESS,
		"vignette": _vignette,
		"author_interior_profile": _author_phase_key if _author_outside < 1.0 else "",
		"author_ev_trim": float(_author_interior.get("ev_trim", 0.0)) * (1.0 - _author_outside),
		"camera_outdoor_mix": _camera_outside,
		"gameplay_dof_active": is_instance_valid(_dof_camera) and _dof_camera.attributes == _dof_owned,
		"grain": _photo_response.y if _photo_enabled else MONO_GRAIN,
		"photographic_enabled": _photo_enabled,
		"photo_context": _photo_context,
		"photo_lite": _photo_lite,
		"photo_fstop": _photo_profile.x,
		"photo_shutter_seconds": 1.0 / maxf(1., _photo_profile.y),
		"photo_iso": _photo_profile.z,
		"photo_base_ev": _photo_profile.w,
		"photo_exposure_multiplier": _photo_response.x,
		"psx": PSX_AMOUNT if _psx_enabled else 0.0,
	}


func _process(_delta: float) -> void:
	var viewport := get_viewport()
	var camera := viewport.get_camera_3d()
	var path := _scene_path()
	_screen.visible = is_instance_valid(camera) and not path.is_empty() and not path.begins_with("res://scenes/ui/")
	if not _screen.visible:
		if _pixel_dither_active or _pixel_dither_lookup != null:
			_clear_pixel_dither()
		_grade_owner = "none"
		_restore_production_grade()
		_restore_gameplay_dof()
		return # Startup/menu/ending screens remain untouched.
	# Only the active lab camera may override the author-approved world preset.
	# On every real camera/scene switch the shared finish reapplies it; HUD is
	# still above this canvas layer and is not quantized.
	var pixel_settings: Dictionary = _lab.get("pixel_dither", PixelDither.GAMEPLAY_SETTINGS) if OS.is_debug_build() and camera == _lab_camera else PixelDither.GAMEPLAY_SETTINGS
	_sync_pixel_dither(pixel_settings)
	_sync_directed_look(path)
	_sync_photography(camera, path, _delta)
	_sync_gameplay_dof(camera)
	var env := camera.environment
	var uses_world_environment := env == null
	if uses_world_environment:
		var world := camera.get_world_3d()
		if world != null:
			env = world.environment if world.environment != null else world.fallback_environment
	# A camera-local copy of the environment omits its LUT only when
	# the user explicitly requests a different preview. Never alter the
	# world Environment or force a second grade.
	var lab_lut := str(_lab.get("lut_mode", "scene")) if camera == _lab_camera else "scene"
	if lab_lut != "scene":
		_restore_production_grade()
		_lab_lut_overridden = true
		var preview_grade := _dream_grade if lab_lut == "dream" else _grade
		var preview_display := lab_lut != "off" and preview_grade != null
		_grade_owner = "debug_canvas" if preview_display else "debug_off"
		if preview_grade != null:
			_finish.set_shader_parameter(&"display_grade", preview_grade)
		_finish.set_shader_parameter(&"display_grade_strength", float(_lab.get("lut_strength", 1.0)))
		_use_display_grade = preview_display
		_finish.set_shader_parameter(&"use_display_grade", preview_display)
		_sync_hdr(viewport)
		return
	_restore_lab_grade()
	# Match the author's night export exactly: grade in the existing display
	# finish, not in Environment (which occurs in a different color pipeline).
	# Blend existing dream and world tables only in the doorway transition.
	if _author_phase_key == "night_inside" and _author_outside < .9999 and _dream_grade != null:
		_apply_production_grade(env, _author_outside)
		_sync_hdr(viewport)
		return
	_restore_production_grade()
	var authored := _has_authored_table(env, _native_supported and path == "res://main.tscn" and uses_world_environment)
	var native := _native_supported and _active_grade != null and env != null and not authored and _can_enable_native(env)
	if native:
		_apply_to_environment(env, _active_grade)
	var display := not native and not authored and _active_grade != null
	_grade_owner = "native" if native else ("canvas" if display else ("authored" if authored else "none"))
	if _use_display_grade != display:
		_use_display_grade = display
		_finish.set_shader_parameter(&"use_display_grade", display)
	_sync_hdr(viewport)


func _is_player_camera(camera: Camera3D) -> bool:
	var player := get_tree().get_first_node_in_group("player")
	if not is_instance_valid(player) or camera != player.get_node_or_null("Camera3D"):
		return false
	var host := camera.get_node_or_null("PhantomCameraHost")
	return is_instance_valid(host) and host.get_active_pcam() == player.get_node_or_null("Head/PlayerPhantomCamera")


func _sync_gameplay_dof(camera: Camera3D) -> void:
	# Leave compatibility and authored physical/cinematic attributes alone.
	var wanted := not TapePreferences.uses_low_render_budget() and _author_gameplay and _author_outside < .9999 and camera != _lab_camera and not _author_interior.is_empty() and RenderingServer.get_current_rendering_method() != "gl_compatibility"
	if not wanted or (is_instance_valid(_dof_camera) and _dof_camera != camera):
		_restore_gameplay_dof()
	if not wanted:
		return
	if _dof_camera == camera and camera.attributes != _dof_owned:
		# A cinematic/Phantom host reclaimed ownership; never restore over it.
		_restore_gameplay_dof()
	if _dof_camera != camera:
		var inherited := camera.attributes
		if inherited == null:
			inherited = camera.get_world_3d().camera_attributes
		if inherited is CameraAttributesPhysical:
			return
		_dof_camera = camera
		_dof_original = camera.attributes
		_dof_owned = inherited.duplicate() as CameraAttributesPractical if inherited is CameraAttributesPractical else CameraAttributesPractical.new()
		if inherited != null and not inherited is CameraAttributesPractical:
			_dof_owned.exposure_multiplier = inherited.exposure_multiplier
			_dof_owned.exposure_sensitivity = inherited.exposure_sensitivity
			_dof_owned.auto_exposure_enabled = inherited.auto_exposure_enabled
			_dof_owned.auto_exposure_scale = inherited.auto_exposure_scale
			_dof_owned.auto_exposure_speed = inherited.auto_exposure_speed
		camera.attributes = _dof_owned
	var dof: Vector3 = _author_interior.dof
	var near: Vector2 = _author_interior.near
	var amount := dof.z * (1.0 - _author_outside)
	if not _dof_owned.dof_blur_far_enabled:
		_dof_owned.dof_blur_far_enabled = true
	if not is_equal_approx(_dof_owned.dof_blur_far_distance, dof.x):
		_dof_owned.dof_blur_far_distance = dof.x
	if not is_equal_approx(_dof_owned.dof_blur_far_transition, dof.y):
		_dof_owned.dof_blur_far_transition = dof.y
	if not is_equal_approx(_dof_owned.dof_blur_amount, amount):
		_dof_owned.dof_blur_amount = amount
	if _dof_owned.dof_blur_near_enabled:
		_dof_owned.dof_blur_near_enabled = false
	if not is_equal_approx(_dof_owned.dof_blur_near_distance, near.x):
		_dof_owned.dof_blur_near_distance = near.x
	if not is_equal_approx(_dof_owned.dof_blur_near_transition, near.y):
		_dof_owned.dof_blur_near_transition = near.y


func _restore_gameplay_dof() -> void:
	if is_instance_valid(_dof_camera) and _dof_camera.attributes == _dof_owned:
		_dof_camera.attributes = _dof_original
	_dof_camera = null
	_dof_original = null
	_dof_owned = null


func _apply_production_grade(env: Environment, outside: float) -> void:
	if _canvas_environment != env:
		_restore_production_grade()
	if _native_supported and env != null:
		if _canvas_environment == null:
			# Preserve the shared native ownership handshake, phase brightness
			# and all fog/light/tonemap fields. Only the LUT itself is omitted.
			_apply_to_environment(env, _grade)
			_canvas_environment = env
			_canvas_previous_grade = env.adjustment_color_correction
			env.set_meta(CANVAS_GRADE_META, true)
		if env.adjustment_color_correction != null:
			env.adjustment_color_correction = null
	var mix_amount := clampf(outside, 0.0, 1.0)
	if not _production_display_grade:
		_finish.set_shader_parameter(&"display_grade", _dream_grade)
		_finish.set_shader_parameter(&"display_grade_strength", 1.0)
		_use_display_grade = true
		_finish.set_shader_parameter(&"use_display_grade", true)
	if not _production_display_grade or mix_amount != _display_lut_mix:
		_display_lut_mix = mix_amount
		_finish.set_shader_parameter(&"secondary_grade_mix", _display_lut_mix)
	_production_display_grade = true
	_grade_owner = "interior_canvas"


func _restore_production_grade() -> void:
	if _canvas_environment != null:
		_canvas_environment.remove_meta(CANVAS_GRADE_META)
		_canvas_environment.adjustment_color_correction = _canvas_previous_grade
		_canvas_environment = null
		_canvas_previous_grade = null
	if not _production_display_grade:
		return
	_production_display_grade = false
	_display_lut_mix = 0.0
	_finish.set_shader_parameter(&"secondary_grade_mix", 0.0)
	if _active_grade != null:
		_finish.set_shader_parameter(&"display_grade", _active_grade)


func _restore_lab_grade() -> void:
	if not _lab_lut_overridden:
		return
	_lab_lut_overridden = false
	_finish.set_shader_parameter(&"display_grade_strength", 1.0)
	if _active_grade != null:
		_finish.set_shader_parameter(&"display_grade", _active_grade)


func _sync_hdr(viewport: Viewport) -> void:
	if _hdr_canvas != viewport.use_hdr_2d:
		_hdr_canvas = viewport.use_hdr_2d
		_finish.set_shader_parameter(&"hdr_canvas", _hdr_canvas)
