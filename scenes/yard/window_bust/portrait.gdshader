shader_type spatial;
render_mode cull_back, shadows_disabled, specular_schlick_ggx, diffuse_burley;

uniform sampler2D plate : source_color, filter_linear_mipmap;
uniform sampler2D widening : source_color, filter_linear_mipmap;
uniform sampler2D grin : source_color, filter_linear_mipmap;
uniform bool face = false;
uniform float expression : hint_range(0.0, 2.0) = 0.0;
uniform bool glass_hands = false;
uniform vec2 brace_contact = vec2(0.);
uniform vec3 brace_body = vec3(0.);
uniform float rebound : hint_range(0.0, 1.0) = 0.44;

vec4 blend_plate(vec4 a, vec4 b, float t) {
	float coverage = mix(a.a, b.a, t);
	return vec4(mix(a.rgb * a.a, b.rgb * b.a, t) / max(0.001, coverage), coverage);
}

#include "res://addons/sprite_rig/live/paint.gdshaderinc"
#include "res://addons/sprite_rig/live/paper.gdshaderinc"
global uniform bool xmas_character_lite;
#include "res://addons/sprite_rig/live/light.gdshaderinc"
uniform float sheet_relief = 1.44;
void vertex() {
	if (glass_hands) {
		bool far_hand = UV.x > .5;
		float contact = far_hand ? brace_contact.y : brace_contact.x;
		float free = 1.0 - contact;
		float pad = 1.0 - smoothstep(.55, .636, UV.y);
		// The heel comes in behind the fingers. Beyond the articulated wrist
		// blend the same motion and plane as the sewn torso/cuff underneath.
		float heel = smoothstep(.40, .565, UV.y);
		vec3 reach = vec3(far_hand ? .038 : -.028, far_hand ? -.13 : -.09,
			-.108 - .063 * heel) * free;
		VERTEX += mix(brace_body, reach, pad);
	}
}
void fragment() {

	vec2 painted_coord=painted_uv(UV,vec4(0.,live_motion.y*sin(2.65*TIME-.67),TIME,live_motion.w),live_zone);

	if (glass_hands) {
		// The ink in pressure contact is registered to the glass as well.
		painted_coord = mix(UV, painted_coord, smoothstep(.55, .66, UV.y));
	}
	vec4 art = texture(plate, painted_coord);
	if (face) {
		vec4 wide = texture(widening, painted_coord);
		art = expression <= 1.0 ? blend_plate(art, wide, expression) : blend_plate(wide, texture(grin, painted_coord), expression - 1.0);
	}
	float original_alpha=art.a;
	art=paper_cut_edge(art,painted_coord,TIME,max(.8,live_motion.w));
	float body=paper_body_fraction(original_alpha,art.a);
	paper_light_coverage=body;
	NORMAL_MAP=paper_normal(plate,painted_coord,live_zone.xy,1.);
	NORMAL_MAP_DEPTH=sheet_relief*body;
	light_coord=painted_coord;
	surface_response=vec3(.16,1.-texture(plate,painted_coord+vec2(.003,.002)).a,0.);
	ALBEDO = art.rgb;
	// Soft snow/overcast fill only on the painted subject. Scene lights
	// still shape it; this neither illuminates the room nor flashes the glass.
	EMISSION = art.rgb * rebound * vec3(0.65, 0.81, 1.0);
	ROUGHNESS = 0.91;
	SPECULAR = 0.20*body;
	ALPHA = art.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
}
