shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;

uniform sampler2D portrait : source_color, filter_linear_mipmap, repeat_disable;
uniform float sheet_relief = 1.44;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;
#include "res://addons/sprite_rig/live/paint.gdshaderinc"

void vertex() {
	// The branch runs below the pelvis. The knees come forward away from the
	// trunk, the boots hang back. No face from the source image is painted.
	float legs = clamp((UV.y - 0.46) / 0.54, 0.0, 1.0);
	float knees = sin(legs * 3.14159265);
	VERTEX.x += 0.23 * knees + 0.037 * legs + 0.006 * sin(TIME * 0.81) * (1.0 - legs);
	VERTEX.y += 0.088 * legs;
}
void fragment() {
	vec2 p = painted_uv(UV, vec4(0.0, live_motion.y * sin(TIME * 2.15), TIME, live_motion.w), live_zone);
	float authored_alpha=texture(portrait,p).a;
	vec4 spirit=paper_cut_sample(portrait,p,vec4(0.,0.,0.,authored_alpha),TIME,live_motion.w);
	float body=paper_body_fraction(authored_alpha,spirit.a);
	float ink = spirit.a;
	if (ink < 0.025) { discard; }
	vec2 px = max(fwidth(UV) * 0.86, vec2(1.2 / 461.0, 1.2 / 1024.0));
	float rim = clamp(authored_alpha - texture(portrait, p - vec2(px.x, px.y * 0.62)).a, 0.0, 1.0) * body;
	// Alpha-derived slope only. Source facial colors/normal maps never
	// become visible on the mystery silhouette.
	vec2 slope = vec2(texture(portrait,p+vec2(px.x,0.)).a-texture(portrait,p-vec2(px.x,0.)).a,
		texture(portrait,p+vec2(0.,px.y)).a-texture(portrait,p-vec2(0.,px.y)).a);
	vec3 n = normalize(vec3(slope, 1.));
	NORMAL_MAP = n*.5+.5;
	NORMAL_MAP_DEPTH = sheet_relief*body;
	ALBEDO = vec3(.004,.005,.010);
	EMISSION = vec3(.004,.005,.010) + vec3(.076,.107,.156)*clamp(rim*live_style.x*.60,0.0,1.0);
	SPECULAR = .06 * live_style.z * body;
	ROUGHNESS = .92;
	ALPHA = ink * opacity;
}
