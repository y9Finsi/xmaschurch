shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D live_albedo : source_color, filter_linear, repeat_disable;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D stack : filter_linear, repeat_disable;
uniform bool use_stack = false;
uniform float relief_depth = 1.44;
uniform float readable_fill = 0.14;
uniform float glow_strength = 0.0;
uniform float scene_opacity = 1.0;
uniform int facing_mode = 1;
uniform vec2 sheet_size = vec2(1.);

#include "res://addons/sprite_rig/live/paint.gdshaderinc"
#define LIVE_STACK
global uniform bool xmas_character_lite;
#include "res://addons/sprite_rig/live/light.gdshaderinc"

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
	float upper = 1.0 - smoothstep(0.28, 0.79, UV.y);
	float dome = 1.0 / (1.0 + 12.0 * pow(abs(UV.x - anatomy.x), 2.0));
	VERTEX.z += sheet_size.y * upper * (live_pose.w * (dome - 0.6) + live_pose.y * 0.022);
}

void fragment() {
	vec2 p = live_uv(UV);
	vec4 authored = texture(live_albedo,p);
	vec4 painted = paper_cut_sample(live_albedo,p,authored,live_motion.z,live_motion.w);
	float body = paper_body_fraction(authored.a,painted.a);
	paper_light_coverage = body;
	{
		vec4 layer = texture(stack, p);
		vec3 normal_rgb = texture(relief_map, p).rgb;
		float part = 0.0;
		if (use_stack && layer.a > 0.12) {
			vec2 unpacked = layer.rg / max(0.01, layer.a);
			vec2 xy = unpacked * 2.0 - 1.0;
			float nz = sqrt(max(0.0, 1.0 - clamp(dot(xy, xy), 0.0, 1.0)));
			normal_rgb = vec3(unpacked, nz * 0.5 + 0.5);
			part = clamp(layer.b / max(0.01, layer.a), 0.0, 1.0);
		}
		float feather = use_stack ? (1.0 - smoothstep(.06, .18, part)) : 0.0;
		float hair = use_stack ? smoothstep(.65, .78, part) : 0.0;
		float contour = 1.0 - texture(live_albedo, p + vec2(.0025, -.001)).a;
		float chin = 1.0 - smoothstep(.016, .073, length((p - (anatomy.xy + vec2(0., .014))) * vec2(.47, 1.)));
		float value = dot(painted.rgb, vec3(.21, .72, .07));
		vec3 base = painted.rgb * mix(1., .94 + .11 * smoothstep(.09, .29, value), live_style.w);
		ALBEDO = base * (1.0 - chin * .14 * live_style.y);
		NORMAL_MAP = normal_rgb;
		NORMAL_MAP_DEPTH = relief_depth * body;
		ROUGHNESS = clamp(.96 - hair * .17 - feather * .06, .72, .96);
		SPECULAR = mix(.10, .19, hair + feather * .2) * body;
		// The warm aura is controlled by the story; no ambient auto-flashes.
		vec3 aura = vec3(1., .93, .78) * glow_strength * (.08 + .35 * contour) * authored.a * body;
		EMISSION = base * (readable_fill * .45) + aura;
		light_coord = p;
		surface_response = vec3(.12 + .20 * hair + .08 * feather, contour, part);
		ALPHA = painted.a * scene_opacity;
	}
}
