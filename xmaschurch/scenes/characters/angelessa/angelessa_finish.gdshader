shader_type spatial;
uniform float arrival = 1.;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

// The colour viewport feeds the silhouette. It already contains the
// breathing, feet, wings and mouth; the material does not redraw them.
uniform sampler2D live_albedo : source_color, filter_linear, repeat_disable;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D surface_masks : filter_linear_mipmap, repeat_disable;
uniform float relief_depth : hint_range(0.0, 1.5) = 0.72;
uniform float readable_fill : hint_range(0.0, 0.2) = 0.10;

#include "res://addons/sprite_rig/live/paint.gdshaderinc"

uniform sampler2D stack : filter_linear,repeat_disable;
uniform bool use_stack;
#define LIVE_STACK
#include "res://addons/sprite_rig/live/light.gdshaderinc"
void fragment() {
	vec2 painted_coord = live_uv(UV);
	vec4 ink = texture(live_albedo, painted_coord);
	vec3 masks = texture(surface_masks, painted_coord).rgb;
	vec3 normal_rgb = texture(relief_map, painted_coord).rgb;
	vec4 layers=texture(stack,painted_coord);
	if(use_stack && layers.a>.12)normal_rgb=vec3(layers.rg/layers.a,1.);
	// Real scene lights still model the form. Skin has no raised ink; feathers
	// take a cool undertone without a silhouette glow or transparent fringe.
	vec3 neutral = vec3(.909, .916, .957);
	vec3 warm_face = vec3(.978, .947, .920);
	vec3 cool_feather = vec3(.846, .929, 1.025);
	vec3 paper = mix(mix(neutral, warm_face, masks.r), cool_feather, masks.g * .72);
	ALBEDO = ink.rgb * paper;
	NORMAL_MAP = normal_rgb;
	NORMAL_MAP_DEPTH = relief_depth;
	ROUGHNESS = clamp(.94 + masks.b * .04 - masks.g * .025, .90, .99);
	SPECULAR = .19 - masks.r * .065;
	METALLIC = 0.0;
	// Small in-surface lift only, deliberately lower than the original fallback.
	EMISSION = ALBEDO * (readable_fill * .62) * mix(vec3(1.0), vec3(.74, .96, 1.14), masks.g);
	float veil = smoothstep(UV.y*.53,UV.y*.53+.47,arrival);
	ALBEDO *= veil;
	EMISSION *= veil;
	float contour=1.-texture(live_albedo,painted_coord+vec2(.002,-.001)).a;
	light_coord=painted_coord;
	surface_response=vec3((.16+.23*masks.g+.09*masks.r),contour,layers.b);
	ALPHA = ink.a * veil;
}
