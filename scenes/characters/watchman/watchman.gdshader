shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D painting : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D surface_masks : filter_linear_mipmap, repeat_disable;
uniform float relief_depth = 0.86;
uniform float readable_fill = 0.14;
uniform float nod = 0.0;
uniform float lantern_pulse = 1.0;

#include "res://addons/sprite_rig/live/paint.gdshaderinc"
global uniform bool xmas_character_lite;
#include "res://addons/sprite_rig/live/light.gdshaderinc"

void vertex() {
	vec3 up = vec3(0.0, 1.0, 0.0);
	vec3 forward = INV_VIEW_MATRIX[2].xyz;
	vec3 axis = cross(up, forward);
	vec3 side = dot(axis, axis) < 0.0001 ? INV_VIEW_MATRIX[0].xyz : normalize(axis);
	vec3 view_normal = normalize(cross(side, up));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(side * length(MODEL_MATRIX[0].xyz), 0.0),
		vec4(up * length(MODEL_MATRIX[1].xyz), 0.0),
		vec4(view_normal * length(MODEL_MATRIX[2].xyz), 0.0),
		MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = transpose(inverse(mat3(MODELVIEW_MATRIX)));

	float chest = 1.0 - smoothstep(0.28, 0.84, UV.y);
	float head = 1.0 - smoothstep(0.14, 0.30, UV.y);
	VERTEX.y += 0.009 * chest * sin(2.15 * TIME) - nod * 0.036 * head;
	VERTEX.x += 0.008 * chest * sin(1.08 * TIME);
}

void fragment() {
	vec2 painted_coord = live_uv(UV);
	vec4 authored = texture(painting,painted_coord);
	vec4 c = paper_cut_sample(painting,painted_coord,authored,live_motion.z,live_motion.w);
	float body = paper_body_fraction(authored.a,c.a);
	paper_light_coverage = body;
	vec4 surface = texture(surface_masks, painted_coord);
	float cloth = surface.r;
	float lantern = surface.g;
	float staff = surface.b;
	float skin = surface.a;

	// Warm lantern glow centered on the new hooded watchman's lantern (left side).
	vec2 ldiff = (painted_coord - vec2(0.315, 0.397)) * vec2(1.0, 1.35);
	float glow = exp(-92.0 * dot(ldiff, ldiff));
	float flicker = (1.0 + 0.07 * sin(TIME * 8.3) + 0.03 * sin(TIME * 19.1)) * lantern_pulse;

	if (xmas_character_lite) {
		vec3 lantern_emit = vec3(2.8, 1.85, 0.72) * glow * flicker * (0.45 + 0.85 * lantern);
		ALBEDO = c.rgb;
		EMISSION = c.rgb * (readable_fill + lantern_emit * body);
		ROUGHNESS = .95;
		ALPHA = c.a;
	} else {
		vec3 n_map = texture(relief_map, painted_coord).rgb;
		NORMAL_MAP = n_map;
		NORMAL_MAP_DEPTH = relief_depth * (1.0 - 0.38 * skin) * body;

		ALBEDO = c.rgb * mix(vec3(1.0), vec3(1.02, 1.005, 0.985), skin);
		ROUGHNESS = clamp(0.92 + 0.05 * cloth - 0.24 * staff - 0.42 * lantern, 0.42, 0.98);
		SPECULAR = (0.14 - 0.04 * skin + 0.10 * staff + 0.28 * lantern) * body;
		METALLIC = 0.18 * lantern * body;

		float contour = 1.0 - texture(painting, painted_coord + vec2(0.003, 0.002)).a;
		light_coord = painted_coord;
		surface_response = vec3(0.14 + 0.45 * lantern + 0.18 * staff + 0.12 * skin, contour, 0.0);

		// Preserve hand-painted dark hood/cloak while lighting the lantern glass brightly.
		vec3 warm_emit = vec3(2.8, 1.85, 0.72) * glow * flicker * (0.45 + 0.85 * lantern);
		EMISSION = ALBEDO * (readable_fill + warm_emit * body);
		ALPHA = c.a;
	}
}
