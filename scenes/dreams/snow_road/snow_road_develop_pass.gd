extends CompositorEffect
## The main scene is developed once, after its glass, snow and reflections
## have rendered and before tone mapping/UI. The secondary camera supplies
## only the lit rig's premultiplied RGBA, never a rectangular screen mask.

class SharedFrame:
	extends RefCounted
	var lock := Mutex.new()
	var authored := PackedFloat32Array()
	var healthy := false
	# Capture and develop run in the same rendering thread. These are
	# borrowed handles from that frame, not scene-tree objects.
	var ink := RID()
	var ink_depth := RID()
	var ink_frame := -1

	func update(new_data: PackedFloat32Array) -> void:
		lock.lock()
		authored = new_data
		lock.unlock()

	func snapshot() -> PackedFloat32Array:
		lock.lock()
		var data := authored
		lock.unlock()
		return data

	func usable() -> bool:
		lock.lock()
		var yes := healthy
		lock.unlock()
		return yes

	func report_ready() -> void:
		lock.lock()
		healthy = true
		lock.unlock()

const SOURCE := """#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(rgba16f, set = 0, binding = 0) uniform image2D world_colour;
layout(set = 0, binding = 1) uniform sampler2D ink_colour;
layout(set = 0, binding = 2) uniform sampler2D world_depth;
layout(set = 0, binding = 3) uniform sampler2D ink_depth;
layout(push_constant, std430) uniform Push {
    vec4 dimensions_saturation_mids;
    vec4 near_far_perspective_ink;
    vec4 quad_plane_view;
    vec4 ray_corners_xy;
} p;

float eye_metres(float reversed_z, float near, float far) {
    return near * far / max(near, near + reversed_z * (far - near));
}

void main() {
    ivec2 xy = ivec2(gl_GlobalInvocationID.xy);
    vec2 size = p.dimensions_saturation_mids.xy;
    if (any(greaterThanEqual(xy, ivec2(size)))) { return; }
    vec4 original = imageLoad(world_colour, xy);
    vec3 incoming = max(original.rgb, vec3(0.0));
    float Y = dot(incoming, vec3(.2126, .7152, .0722));
    // Hold accents and the deepest ink. Lower middle tones without changing
    // the camera's exposure or lifting the entire frame to a washed-out gray.
    float body = smoothstep(.004, .054, Y) * (1.0 - smoothstep(.13, .71, Y));
    float keep = 1.0 - p.dimensions_saturation_mids.w * body;
    vec3 out_color = mix(vec3(Y), incoming, p.dimensions_saturation_mids.z) * keep;

    if (p.near_far_perspective_ink.w > 0.5) {
        vec2 uv = (vec2(xy) + .5) / size;
        vec4 ink = textureLod(ink_colour, uv, 0.0);
        if (ink.a > 0.0006) {
            float near = p.near_far_perspective_ink.x;
            float far = p.near_far_perspective_ink.y;
            float z = texelFetch(world_depth, xy, 0).r;
            float hit = eye_metres(z, near, far);
            vec2 ray = mix(p.ray_corners_xy.xy, p.ray_corners_xy.zw, uv);
            float facing = dot(p.quad_plane_view.xyz, vec3(ray, -1.0));
            float ink_at = abs(facing) > .000001 ? -p.quad_plane_view.w / facing : -1.0;
            float attached_depth = textureLod(ink_depth, uv, 0.0).r;
            if (attached_depth > 0.0) {
                // The exact rig depth includes vertex flex in hair and boots.
                // The plane is only for semitransparent pixels with no depth
                // prepass coverage; no colour is produced where alpha is zero.
                ink_at = eye_metres(attached_depth, near, far);
            }
            // Reverse-Z is positive metres with direction z = -1.
            // Reject any pixel whose real world surface is closer.
            if (ink_at > 0.0 && ink_at <= hit + .002) {
                out_color = out_color * (1.0 - ink.a) + max(ink.rgb, vec3(0.0));
            }
        }
    }
    imageStore(world_colour, xy, vec4(out_color, original.a));
}
"""

var frame: SharedFrame
var capture_only := false
var _rd: RenderingDevice
var _shader := RID()
var _pipeline := RID()
var _filter := RID()
var _point := RID()
var _attempted := false

func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	access_resolved_color = true
	access_resolved_depth = true

func _prepare() -> bool:
	if _attempted:
		return _pipeline.is_valid() and _filter.is_valid() and _point.is_valid()
	_attempted = true
	_rd = RenderingServer.get_rendering_device()
	if not _rd:
		return false
	var source := RDShaderSource.new()
	source.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(source)
	var problem := spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
	if not problem.is_empty():
		push_error("Snow Road colour pass: " + problem)
		return false
	_shader = _rd.shader_create_from_spirv(spirv)
	if not _shader.is_valid():
		return false
	_pipeline = _rd.compute_pipeline_create(_shader)
	var spec := RDSamplerState.new()
	spec.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	spec.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_filter = _rd.sampler_create(spec)
	spec.mag_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	spec.min_filter = RenderingDevice.SAMPLER_FILTER_NEAREST
	_point = _rd.sampler_create(spec)
	return _pipeline.is_valid() and _filter.is_valid() and _point.is_valid()

func _sample(slot: int, sampling: RID, texture: RID) -> RDUniform:
	var result := RDUniform.new()
	result.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	result.binding = slot
	result.add_id(sampling)
	result.add_id(texture)
	return result

func _render_callback(kind: int, data: RenderData) -> void:
	if kind != EFFECT_CALLBACK_TYPE_POST_TRANSPARENT or not frame:
		return
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not buffers or buffers.get_view_count() != 1:
		return
	var size := buffers.get_internal_size()
	if size.x < 2 or size.y < 2:
		return
	var target := buffers.get_color_layer(0)
	if not target.is_valid():
		return
	var serial := Engine.get_frames_drawn()
	if capture_only:
		frame.ink = target
		frame.ink_depth = buffers.get_depth_layer(0)
		frame.ink_frame = serial
		return
	if not _prepare():
		return
	frame.report_ready()
	var values := frame.snapshot()
	if values.size() != 16:
		return
	var depth := buffers.get_depth_layer(0)
	if not depth.is_valid():
		return
	var has_ink := (values[7] > .5 and frame.ink_frame == serial
		and _rd.texture_is_valid(frame.ink) and _rd.texture_is_valid(frame.ink_depth))
	if values[2] >= .99999 and values[3] <= 0.0 and not has_ink:
		return
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u.binding = 0
	u.add_id(target)
	var bindings := UniformSetCacheRD.get_cache(_shader, 0, [
		u, _sample(1, _filter if has_ink else _point, frame.ink if has_ink else depth),
		_sample(2, _point, depth), _sample(3, _point, frame.ink_depth if has_ink else depth)
	])
	if not bindings.is_valid():
		return
	values[0] = float(size.x)
	values[1] = float(size.y)
	values[7] = 1.0 if has_ink else 0.0
	var job := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(job, _pipeline)
	_rd.compute_list_bind_uniform_set(job, bindings, 0)
	_rd.compute_list_set_push_constant(job, values.to_byte_array(), 64)
	_rd.compute_list_dispatch(job, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_rd.compute_list_end()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		var device := _rd
		var resources: Array[RID] = [_pipeline, _shader, _filter, _point]
		RenderingServer.call_on_render_thread(func():
			for rid in resources:
				if rid.is_valid():
					device.free_rid(rid)
		)
