shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D live_albedo : source_color, filter_linear, repeat_disable;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform float relief_depth = 0.45;
uniform float readable_fill = 0.14;
uniform float glow_strength = 0.0;
uniform float scene_opacity = 1.0;
uniform int facing_mode = 1;

void vertex() {
	if (facing_mode == 0 || facing_mode == 1) {
		vec3 up = facing_mode == 0 ? normalize(MODEL_MATRIX[1].xyz) : vec3(0.0, 1.0, 0.0);
		vec3 forward = INV_VIEW_MATRIX[2].xyz;
		vec3 axis = cross(up, forward);
		vec3 side = dot(axis, axis) < 0.0001 ? INV_VIEW_MATRIX[0].xyz : normalize(axis);
		vec3 view_normal = normalize(cross(side, up));
		mat4 right_facing = mat4(
			vec4(side * length(MODEL_MATRIX[0].xyz), 0.0),
			vec4(up * length(MODEL_MATRIX[1].xyz), 0.0),
			vec4(view_normal * length(MODEL_MATRIX[2].xyz), 0.0),
			MODEL_MATRIX[3]);
		MODELVIEW_MATRIX = VIEW_MATRIX * right_facing;
		MODELVIEW_NORMAL_MATRIX = transpose(inverse(mat3(MODELVIEW_MATRIX)));
	}
}

#include "res://addons/sprite_rig/live/paint.gdshaderinc"
#include "res://addons/sprite_rig/live/light.gdshaderinc"

void fragment() {
	vec2 painted_coord = live_uv(UV);
	vec4 painted = texture(live_albedo, painted_coord);
	// Convert SubViewport premultiplied edges safely so silhouettes never bloom white/dark.
	vec3 base_rgb = painted.rgb;
	ALBEDO = base_rgb;
	NORMAL_MAP = texture(relief_map, painted_coord).rgb;
	NORMAL_MAP_DEPTH = relief_depth;
	ROUGHNESS = 0.90;
	SPECULAR = 0.12;

	float contour = 1.0 - texture(live_albedo, painted_coord + vec2(0.0025, -0.001)).a;
	// Only add warm rim/aura when explicitly requested by dream cutscenes (glow_strength > 0).
	vec3 aura = vec3(1.0, 0.93, 0.78) * glow_strength * (0.08 + 0.35 * contour) * painted.a;
	EMISSION = base_rgb * (readable_fill * 0.45) + aura;

	light_coord = painted_coord;
	surface_response = vec3(0.12, contour, 0.0);
	ALPHA = painted.a * scene_opacity;
}
