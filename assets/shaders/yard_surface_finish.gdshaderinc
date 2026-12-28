
// Metric grain means already-stretched snowbanks and timber do not stretch
// their texels. The original vertex tones still carry the broad drifts.
uniform sampler2D finish_map : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D relief_map : hint_normal, filter_nearest_mipmap, repeat_enable;
// For the matching photographed stone scan only: linear R=AO, G=roughness.
uniform sampler2D finish_orm : filter_nearest_mipmap, repeat_enable;
uniform float finish_orm_strength : hint_range(0.0, 1.0) = 0.0;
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
// Opt in only on the courtyard side of the terrain bake, never on the ridges.
uniform bool near_yard_powder = false;
// Decorative close finishes receive actual light; preserve distant silhouettes.
uniform float reduce_near_emission : hint_range(0.0, 1.0) = 0.0;
varying vec3 finish_point;
varying vec3 finish_axis;

#ifdef YARD_TRACKS
#include "res://assets/shaders/yard_path_blend.gdshaderinc"
#endif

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
	float powder_near = 0.0;
	if (near_yard_powder) {
		vec2 apron_distance = abs(finish_point.xz - vec2(2.0));
		powder_near = (1.0 - smoothstep(13.0, 21.0, length(VERTEX)))
			* (1.0 - smoothstep(21.0, 24.0, apron_distance.x))
			* (1.0 - smoothstep(26.0, 30.0, apron_distance.y))
			* smoothstep(.44, .87, n.y);
	}
	// Rough powder under the camera, with wind-worn crust rather than a
	// pure-white shiny slab. Share the phase/period with the paths.
	ALBEDO = authored * tint.rgb * (1.0 + grit * mix(grain_strength, .58, powder_near));
	if (powder_near > .001) {
		float bank = sin(dot(finish_point.xz, vec2(.63, -.32)) + .66 * sin(finish_point.z * .57));
		ALBEDO *= 1.0 + powder_near * (.026 * bank - .032);
	}
	float rough = mix(finish_roughness - grit * .17, map.a, mapped_roughness);
	if (finish_orm_strength > .001) {
		// Same projection, orientation and spatial period as the color/normal.
		// Skip all ORM reads for powder, tracks, timber and other existing finishes.
		vec2 data;
		if (dominant >= 0) {
			data = texture(finish_orm, dominant == 1 ? uv_y : (dominant == 0 ? uv_x : uv_z)).rg;
		} else {
			data = texture(finish_orm, uv_x).rg * w.x
				+ texture(finish_orm, uv_y).rg * w.y + texture(finish_orm, uv_z).rg * w.z;
		}
		rough = mix(rough, clamp(.08 + .92 * data.g, .80, .99), finish_orm_strength);
		AO = mix(1.0, data.r, finish_orm_strength);
	}
	ROUGHNESS = clamp(mix(rough, max(rough, .91), powder_near), roughness_minimum, .99);
	SPECULAR = mix(finish_specular, .25, powder_near);
	METALLIC = 0.0;
	float relief_fade = 1.0 - smoothstep(9.0, 21.0, length(VERTEX));
	EMISSION = ALBEDO * sky_bounce * mix(.40,.93,smoothstep(-.15,.85,n.y)) * vec3(.73,.83,1.0)
		* (1.0 - reduce_near_emission * relief_fade);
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
		NORMAL = normalize(view_n + mix(relief_strength, .38, powder_near) * relief_fade * (grad - view_n * dot(view_n, grad)));
	}
#ifdef YARD_TRACKS
	// This variant is bound only to the existing CSG courtyard floor. Keep the
	// original overlay's footprint and make its margin mathematically equal to
	// the snow (including normal, roughness and specular), not a second plane.
	vec2 yard = finish_point.xz;
	vec2 apron = abs(yard - vec2(2.0));
	vec2 packed_uv = yard / vec2(1.10, .55);
	// Explicit derivatives avoid unstable mip selection when a pixel quad
	// straddles the path mask. Untrodden pixels fetch no packed maps.
	vec2 packed_dx = dFdx(packed_uv);
	vec2 packed_dy = dFdy(packed_uv);
	if (apron.x < 23.0 && apron.y < 28.0 && finish_point.y > -.225 && n.y > .9) {
		float wear = yard_wear(yard, grit);
		if (wear > .0001) {
			vec4 packed_surface = textureGrad(packed_grain, packed_uv, packed_dx, packed_dy);
			float packed = dot(packed_surface.rgb, vec3(.24, .63, .13)) - .208;
			float blend = smoothstep(.015, .52, wear);
			float wet = yard_tread_wet(yard, packed, wear);
			ALBEDO = mix(ALBEDO, grit_color * (.99 + packed * .68), wear) * (1.0 - wet * .38);
			ROUGHNESS = mix(mix(ROUGHNESS, max(packed_surface.a, .69), blend), .45, sqrt(wet));
			SPECULAR = mix(mix(SPECULAR, .26, blend), .40, wet);
			AO = 1.0 - wear * clamp(-packed * .13, 0.0, .085);
			EMISSION *= 1.0 - wear;
			if (relief_fade > .002 && blend > .001) {
				vec2 tread = textureGrad(packed_relief, packed_uv, packed_dx, packed_dy).rg * 2.0 - 1.0;
				vec3 grad = (VIEW_MATRIX * vec4(tread.x, 0.0, -tread.y, 0.0)).xyz;
				vec3 current = normalize(NORMAL);
				vec3 base_normal = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
				vec3 packed_normal = normalize(base_normal + .29 * relief_fade * (1.0 - .68 * wet) * grad);
				NORMAL = normalize(mix(current, packed_normal, blend));
			}
		}
	}
#endif
}
