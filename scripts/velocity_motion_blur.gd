extends CompositorEffect
## Optional opaque-world motion blur. Godot motion vectors are computed for
## opaque geometry; transparent art and HUD draw after this callback.
## Scratch is owned by this effect, never by the main scene or its other passes.

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform readonly image2D world_color;
layout(rgba16f, set = 0, binding = 1) uniform writeonly image2D scratch;
layout(set = 0, binding = 2) uniform sampler2D depth_tex;
layout(set = 0, binding = 3) uniform sampler2D velocity_tex;
layout(push_constant, std430) uniform Push {
    vec4 size_near_far;
} p;

float eye_depth(float reversed_z) {
    float n = p.size_near_far.z;
    float f = p.size_near_far.w;
    return n * f / max(n, n + reversed_z * (f - n));
}

void main() {
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
    ivec2 size = ivec2(p.size_near_far.xy);
    if (any(greaterThanEqual(pixel, size))) { return; }
    vec4 original = imageLoad(world_color, pixel);
    float z = texelFetch(depth_tex, pixel, 0).r;
    vec2 mv = texelFetch(velocity_tex, pixel, 0).xy;
    // The reprojection displacement is in normalized screen UV, not pixels.
    // Sky and invalid/unusually large motions stay untouched.
    if (z <= 0.000001 || any(isnan(mv)) || any(isinf(mv)) || length(mv) > .16) {
        imageStore(scratch, pixel, original);
        return;
    }
    vec2 velocity_px = mv * vec2(size);
    float radius = min(length(velocity_px) * .32, 8.0);
    if (radius < .85) {
        imageStore(scratch, pixel, original);
        return;
    }
    vec2 axis = normalize(velocity_px) * radius;
    float center_depth = eye_depth(z);
    vec3 sum = original.rgb * 2.0;
    float total = 2.0;
    // Symmetric shutter approximation, with a conservative depth and motion
    // discontinuity gate so near silhouettes cannot pull in a distant wall.
    for (int i = -3; i <= 3; i++) {
        if (i == 0) { continue; }
        ivec2 at = pixel + ivec2(round(axis * (float(i) / 3.0)));
        if (any(lessThan(at, ivec2(0))) || any(greaterThanEqual(at, size))) { continue; }
        float other_z = texelFetch(depth_tex, at, 0).r;
        if (other_z <= 0.000001) { continue; }
        float dz = abs(eye_depth(other_z) - center_depth);
        float depth_gate = max(.07, center_depth * .035);
        if (dz > depth_gate) { continue; }
        vec2 other_vel = texelFetch(velocity_tex, at, 0).xy;
        if (any(isnan(other_vel)) || any(isinf(other_vel))) { continue; }
        if (length((other_vel - mv) * vec2(size)) > max(2.5, length(velocity_px) * .45)) { continue; }
        float weight = 1.0 - .18 * abs(float(i));
        sum += imageLoad(world_color, at).rgb * weight;
        total += weight;
    }
    imageStore(scratch, pixel, vec4(sum / total, original.a));
}
"""

const COPY_SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform readonly image2D scratch;
layout(rgba16f, set = 0, binding = 1) uniform writeonly image2D world_color;
void main() {
    ivec2 pixel = ivec2(gl_GlobalInvocationID.xy);
    if (any(greaterThanEqual(pixel, imageSize(world_color)))) { return; }
    imageStore(world_color, pixel, imageLoad(scratch, pixel));
}
"""

var _rd: RenderingDevice
var _blur_shader := RID()
var _blur_pipeline := RID()
var _copy_shader := RID()
var _copy_pipeline := RID()
var _point := RID()
var _scratch := RID()
var _scratch_size := Vector2i.ZERO
var _attempted := false
var _previous_frame := -1
var _consecutive := 0
var _mutex := Mutex.new()
var _ready_on_gpu := false
var _frames_dispatched := 0
var _last_error := ""
var _camera_near := 0.0
var _camera_far := 0.0


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true
	needs_motion_vectors = true


# Main-thread owner passes the real perspective Camera3D clipping distances.
# RenderSceneData's reverse-Z projection may not report equivalent clip planes.
func set_camera_clips(near_distance: float, far_distance: float) -> void:
	_mutex.lock()
	if (is_finite(near_distance) and is_finite(far_distance)
		and near_distance > 0.0 and far_distance > near_distance):
		_camera_near = near_distance
		_camera_far = far_distance
	else:
		_camera_near = 0.0
		_camera_far = 0.0
	_mutex.unlock()


func report() -> Dictionary:
	_mutex.lock()
	var result := {"ready": _ready_on_gpu, "frames_dispatched": _frames_dispatched, "error": _last_error}
	_mutex.unlock()
	return result


func _note_error(reason: String) -> void:
	_mutex.lock()
	_last_error = reason
	_mutex.unlock()


func _compile(source_text: String) -> RID:
	var source := RDShaderSource.new()
	source.source_compute = source_text
	var spirv := _rd.shader_compile_spirv_from_source(source)
	var problem := spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not problem.is_empty():
		_note_error(problem)
		return RID()
	return _rd.shader_create_from_spirv(spirv)


func _prepare() -> bool:
	if _attempted:
		return _blur_pipeline.is_valid() and _copy_pipeline.is_valid() and _point.is_valid()
	_attempted = true
	_rd = RenderingServer.get_rendering_device()
	if _rd == null:
		_note_error("No RenderingDevice")
		return false
	_blur_shader = _compile(SOURCE)
	_copy_shader = _compile(COPY_SOURCE)
	if not _blur_shader.is_valid() or not _copy_shader.is_valid():
		return false
	_blur_pipeline = _rd.compute_pipeline_create(_blur_shader)
	_copy_pipeline = _rd.compute_pipeline_create(_copy_shader)
	var spec := RDSamplerState.new()
	spec.mag_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	spec.min_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	_point = _rd.sampler_create(spec)
	var ready := _blur_pipeline.is_valid() and _copy_pipeline.is_valid() and _point.is_valid()
	_mutex.lock()
	_ready_on_gpu = ready
	if not ready:
		_last_error = "Could not create velocity blur pipelines"
	_mutex.unlock()
	return ready


func _ensure_scratch(size: Vector2i) -> bool:
	if size == _scratch_size and _scratch.is_valid():
		return true
	if _scratch.is_valid():
		_rd.free_rid(_scratch)
		_scratch = RID()
	var format := RDTextureFormat.new()
	format.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	format.width = size.x
	format.height = size.y
	format.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
	_scratch = _rd.texture_create(format, RDTextureView.new())
	_scratch_size = size
	return _scratch.is_valid()


func _image(slot: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = slot
	uniform.add_id(texture)
	return uniform


func _sample(slot: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	uniform.binding = slot
	uniform.add_id(_point)
	uniform.add_id(texture)
	return uniform


func _render_callback(kind: int, data: RenderData) -> void:
	if kind != EFFECT_CALLBACK_TYPE_PRE_TRANSPARENT or not enabled:
		return
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if buffers == null or buffers.get_view_count() != 1:
		return
	var size := buffers.get_internal_size()
	if size.x < 2 or size.y < 2 or not _prepare():
		return
	# Motion vectors newly requested by a compositor need an actual pair of
	# rendered frames. Restart this guard after the compositor was detached.
	var serial := Engine.get_frames_drawn()
	_consecutive = _consecutive + 1 if serial == _previous_frame + 1 else 0
	_previous_frame = serial
	if _consecutive < 2:
		return
	var target := buffers.get_color_layer(0)
	var depth := buffers.get_depth_layer(0)
	var velocity := buffers.get_velocity_layer(0)
	if not _rd.texture_is_valid(target) or not _rd.texture_is_valid(depth) or not _rd.texture_is_valid(velocity):
		_note_error("Color/depth/velocity buffer unavailable")
		return
	var format := _rd.texture_get_format(target)
	if format.format != RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT:
		_note_error("Unexpected HDR color storage format")
		return
	_mutex.lock()
	var near := _camera_near
	var far := _camera_far
	_mutex.unlock()
	if near <= 0.0 or far <= near:
		_note_error("Invalid perspective depth clips")
		return
	if not _ensure_scratch(size):
		_note_error("Could not allocate velocity scratch")
		return
	var blur_set := UniformSetCacheRD.get_cache(_blur_shader, 0, [
		_image(0, target), _image(1, _scratch), _sample(2, depth), _sample(3, velocity),
	])
	var copy_set := UniformSetCacheRD.get_cache(_copy_shader, 0, [
		_image(0, _scratch), _image(1, target),
	])
	if not blur_set.is_valid() or not copy_set.is_valid():
		_note_error("Could not bind velocity blur textures")
		return
	var params := PackedFloat32Array([float(size.x), float(size.y), near, far])
	var gx := ceili(size.x / 8.0)
	var gy := ceili(size.y / 8.0)
	var job := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(job, _blur_pipeline)
	_rd.compute_list_bind_uniform_set(job, blur_set, 0)
	_rd.compute_list_set_push_constant(job, params.to_byte_array(), 16)
	_rd.compute_list_dispatch(job, gx, gy, 1)
	# The second pass reads only the completed scratch. There is no in-place
	# gather from the target while neighbouring invocations are writing.
	_rd.compute_list_add_barrier(job)
	_rd.compute_list_bind_compute_pipeline(job, _copy_pipeline)
	_rd.compute_list_bind_uniform_set(job, copy_set, 0)
	_rd.compute_list_dispatch(job, gx, gy, 1)
	_rd.compute_list_end()
	_mutex.lock()
	_frames_dispatched += 1
	_last_error = ""
	_mutex.unlock()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		var device := _rd
		var owned: Array[RID] = [_scratch, _blur_pipeline, _blur_shader, _copy_pipeline, _copy_shader, _point]
		RenderingServer.call_on_render_thread(func():
			for rid in owned:
				if rid.is_valid():
					device.free_rid(rid)
		)
