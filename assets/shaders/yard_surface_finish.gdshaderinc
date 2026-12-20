
// Metric grain means already-stretched snowbanks and timber do not stretch
// their texels. The original vertex tones still carry the broad drifts.
uniform sampler2D finish_map : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D relief_map : hint_normal, filter_nearest_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec2 repeats_per_metre = vec2(1.2, 1.2);
uniform float reference_tone = .24;
uniform float grain_strength = .43;
uniform float relief_strength = .13;
uniform float finish_roughness = .94;
// Color-channel RGB stays sRGB. Alpha stores roughness only when selected.
uniform float mapped_roughness : hint_range(0.0, 1.0) = 0.0;
uniform float roughness_minimum : hint_range(0.0, 1.0) = .71;
uniform float finish_specular : hint_range(0.0, 1.0) = .21;
uniform float sky_bounce = .024;
uniform bool inherit_vertex_color = false;
varying vec3 finish_point;
varying vec3 finish_axis;

void vertex() {
	finish_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	finish_axis = MODEL_NORMAL_MATRIX * NORMAL;
}

vec2 slope_at(vec2 uv) {
	vec2 slope = texture(relief_map, uv).rg * 2.0 - 1.0;
	return vec2(slope.x, -slope.y);
}

void fragment() {
#ifdef DAY1_WELL_APERTURE
	if (distance(finish_point.xz, vec2(-7.8, 19.0)) < .678) { discard; }
#endif
	vec3 n = normalize(finish_axis);
	vec3 w = pow(abs(n), vec3(5.0));
	w /= dot(w, vec3(1.0));
	vec2 uv_x = finish_point.zy * repeats_per_metre + vec2(.24, .61);
	vec2 uv_y = finish_point.xz * repeats_per_metre;
	vec2 uv_z = finish_point.xy * repeats_per_metre + vec2(.67, .38);
	// Nearly all ground pixels only need the horizontal projection. Blend
	// the other faces on the rounded banks, where the transition is visible.
	int dominant = w.y > .97 ? 1 : (w.x > .97 ? 0 : (w.z > .97 ? 2 : -1));
	vec4 map;
	if (dominant >= 0) {
		map = texture(finish_map, dominant == 1 ? uv_y : (dominant == 0 ? uv_x : uv_z));
	} else {
		map = texture(finish_map, uv_x) * w.x
			+ texture(finish_map, uv_y) * w.y + texture(finish_map, uv_z) * w.z;
	}
	float grit = dot(map.rgb, vec3(.24, .63, .13)) - reference_tone;
	vec3 authored = inherit_vertex_color ? COLOR.rgb : vec3(1.0);
	ALBEDO = authored * tint.rgb * (1.0 + grit * grain_strength);
	ROUGHNESS = clamp(mix(finish_roughness - grit * .17, map.a, mapped_roughness), roughness_minimum, .99);
	SPECULAR = finish_specular;
	METALLIC = 0.0;
	EMISSION = ALBEDO * sky_bounce * mix(.40,.93,smoothstep(-.15,.85,n.y)) * vec3(.73,.83,1.0);
	float relief_fade = 1.0 - smoothstep(9.0, 21.0, length(VERTEX));
	if (relief_fade > .002 && relief_strength > .0) {
		vec3 d;
		if (dominant >= 0) {
			vec2 s = slope_at(dominant == 1 ? uv_y : (dominant == 0 ? uv_x : uv_z));
			d = dominant == 1 ? vec3(s.x,0.0,s.y) : (dominant == 0 ? vec3(0.0,s.y,s.x) : vec3(s.x,s.y,0.0));
		} else {
			vec2 sx = slope_at(uv_x);
			vec2 sy = slope_at(uv_y);
			vec2 sz = slope_at(uv_z);
			d = vec3(0.0, sx.y, sx.x) * w.x + vec3(sy.x, 0.0, sy.y) * w.y + vec3(sz.x, sz.y, 0.0) * w.z;
		}
		vec3 grad = (VIEW_MATRIX * vec4(d, .0)).xyz;
		vec3 view_n = normalize(NORMAL);
		NORMAL = normalize(view_n + relief_strength * relief_fade * (grad - view_n * dot(view_n, grad)));
	}
}
