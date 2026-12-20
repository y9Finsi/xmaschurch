shader_type spatial;

// Kureca's registered maps. There is no emissive/photo window layer here.
uniform sampler2D photo : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D photo_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D photo_rough : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec2 repeat_per_metre = vec2(0.328, 0.512);
uniform vec2 leaf_size = vec2(0.0);
uniform vec3 color_multiplier = vec3(0.76, 0.76, 0.76);
uniform float roughness_base = 0.70;
uniform float roughness_span = 0.24;
uniform float normal_depth = 0.34;
uniform float source_saturation = 0.76;
uniform bool use_photo_roughness = true;
uniform bool tint_instance = true;
uniform bool mirror_wall = true;
instance uniform vec4 door_tint : source_color = vec4(1.0);

varying vec3 world_p;
varying vec3 local_p;
varying vec3 local_norm;
varying flat vec3 right_axis;
varying flat vec3 up_axis;

void vertex() {
	world_p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	local_p = VERTEX;
	local_norm = NORMAL;
	right_axis = normalize(MODELVIEW_MATRIX[0].xyz);
	up_axis = normalize(MODELVIEW_MATRIX[1].xyz);
}

// One registration for all channels, mirroring both normal components
// with the same transformed axis. Keeps the original untileable crop
// contiguous without a jump in colour or inverted surface orientation.
vec2 sample_uv(vec2 uv) {
	return mirror_wall ? 1.0 - abs(mod(uv, 2.0) - 1.0) : uv;
}

vec2 slope(vec2 uv) {
	vec2 axis = mirror_wall ? (vec2(1.0) - 2.0 * step(vec2(1.0), mod(uv, 2.0))) : vec2(1.0);
	return (texture(photo_normal, sample_uv(uv)).rg * 2.0 - 1.0) * axis;
}

void fragment() {
	vec3 color;
	float rough_detail = 0.5;
	vec3 bump;
	vec3 n = normalize(NORMAL);
	if (leaf_size.x > 0.0) {
		vec2 uv = clamp(vec2(local_p.x, -local_p.y) / leaf_size + 0.5, vec2(0.003), vec2(0.997));
		float front = smoothstep(0.40, 0.91, abs(normalize(local_norm).z));
		color = mix(texture(photo, vec2(0.50, 0.53)).rgb, texture(photo, uv).rgb, front);
		vec2 s = slope(uv);
		bump = (right_axis * s.x + up_axis * s.y) * front;
		color *= mix(vec3(1.0), door_tint.rgb, 0.72);
	} else {
		vec3 w = pow(abs((INV_VIEW_MATRIX * vec4(n, 0.0)).xyz), vec3(5.0));
		w /= max(dot(w, vec3(1.0)), 0.001);
		vec2 x = vec2(world_p.z, -world_p.y) * repeat_per_metre + vec2(0.43, 0.16);
		vec2 y = vec2(world_p.x, world_p.z) * repeat_per_metre + vec2(0.26, 0.61);
		vec2 z = vec2(world_p.x, -world_p.y) * repeat_per_metre + vec2(0.13, -0.09);
		color = texture(photo, sample_uv(x)).rgb * w.x + texture(photo, sample_uv(y)).rgb * w.y + texture(photo, sample_uv(z)).rgb * w.z;
		vec2 sx = slope(x);
		vec2 sy = slope(y);
		vec2 sz = slope(z);
		vec3 world_bump = w.x * vec3(0.0, sx.y, sx.x) + w.y * vec3(sy.x, 0.0, -sy.y) + w.z * vec3(sz.x, sz.y, 0.0);
		bump = (VIEW_MATRIX * vec4(world_bump, 0.0)).xyz;
		if (use_photo_roughness) {
			rough_detail = texture(photo_rough, sample_uv(x)).r * w.x + texture(photo_rough, sample_uv(y)).r * w.y + texture(photo_rough, sample_uv(z)).r * w.z;
		}
	}
	float luma = dot(color, vec3(0.2126, 0.7152, 0.0722));
	vec3 variant = tint_instance ? clamp(COLOR.rgb * 1.27 + 0.58, 0.48, 1.16) : vec3(1.0);
	ALBEDO = mix(vec3(luma), color, source_saturation) * color_multiplier * variant;
	NORMAL = normalize(n + (bump - n * dot(n, bump)) * normal_depth);
	ROUGHNESS = min(0.99, roughness_base + roughness_span * rough_detail);
	// Oxidized steel & enamel read as dielectrics. Existing exposed fittings
	// keep their separate metal material instead of making the door chrome.
	METALLIC = 0.0;
	SPECULAR = 0.27;
}
