shader_type spatial;
uniform float arrival = 1.;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;

// One live viewport feeds colour and silhouette. It already contains the
// breathing, feet, wings and mouth; the material does not redraw them.
uniform sampler2D live_albedo : source_color, filter_linear, repeat_disable;
uniform sampler2D relief_map : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D surface_masks : filter_linear_mipmap, repeat_disable;
uniform float relief_depth : hint_range(0.0, 1.5) = 0.72;
uniform float readable_fill : hint_range(0.0, 0.2) = 0.10;

void fragment() {
	vec4 ink = texture(live_albedo, UV);
	vec3 masks = texture(surface_masks, UV).rgb;
	vec3 normal_rgb = texture(relief_map, UV).rgb;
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
	ALPHA = ink.a * veil;
}
