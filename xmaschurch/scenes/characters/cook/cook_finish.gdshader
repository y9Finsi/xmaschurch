shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://scenes/characters/cook/cook_deform.gdshaderinc"

uniform sampler2D live_albedo : source_color, filter_linear, repeat_disable;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D surface_masks : filter_linear_mipmap, repeat_disable;
uniform float relief_depth = 0.78;
uniform float readable_fill = 0.12;
uniform int facing_mode = 0;

void vertex() {
	if (facing_mode == 0 || facing_mode == 1) {
		vec3 up = facing_mode == 0 ? normalize(MODEL_MATRIX[1].xyz) : INV_VIEW_MATRIX[1].xyz;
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

global uniform bool xmas_character_lite;
#include "res://addons/sprite_rig/live/light.gdshaderinc"
void fragment() {
	vec2 painted_coord = live_uv(UV);
	vec4 authored = texture(live_albedo,painted_coord);
	vec4 painted = paper_cut_sample(live_albedo,painted_coord,authored,live_motion.z,live_motion.w);
	float body = paper_body_fraction(authored.a,painted.a);
	paper_light_coverage = body;
	if (xmas_character_lite) {
		ALBEDO = painted.rgb;
		EMISSION = painted.rgb * (readable_fill * .56);
		ROUGHNESS = .95;
		ALPHA = painted.a;
	} else {
		vec2 src = cook_original_uv(painted_coord);
		vec4 surface = texture(surface_masks, src);
		float textile = surface.r;
		float cross_metal = surface.g;
		float skin = surface.a;
		// The diffuse is still the supplied artwork. Actual world lights provide
		// the folds/shape; only the small existing cross has metallic response.
		ALBEDO = painted.rgb * mix(vec3(1.0), vec3(1.018,1.003,0.985), skin);
		NORMAL_MAP = texture(relief_map, src).rgb;
		NORMAL_MAP_DEPTH = relief_depth * (1.0 - .53 * skin) * body;
		ROUGHNESS = clamp(.94 + .035 * textile - .34 * cross_metal, .57, .98);
		SPECULAR = (.16 - .045 * skin + .11 * cross_metal) * body;
		METALLIC = .23 * cross_metal * body;
		EMISSION = ALBEDO * (readable_fill * .56);
		float contour=1.-texture(live_albedo,painted_coord+vec2(.002,-.001)).a;
		light_coord=painted_coord;
		surface_response=vec3((.11+.67*cross_metal+.14*skin),contour,0.);
		ALPHA = painted.a;
	}
}
