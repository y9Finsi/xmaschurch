shader_type spatial;
render_mode cull_back, shadows_disabled, specular_schlick_ggx, diffuse_burley;

uniform sampler2D plate : source_color, filter_linear_mipmap;
uniform sampler2D widening : source_color, filter_linear_mipmap;
uniform sampler2D grin : source_color, filter_linear_mipmap;
uniform bool face = false;
uniform float expression : hint_range(0.0, 2.0) = 0.0;
uniform float rebound : hint_range(0.0, 1.0) = 0.44;

vec4 blend_plate(vec4 a, vec4 b, float t) {
	float coverage = mix(a.a, b.a, t);
	return vec4(mix(a.rgb * a.a, b.rgb * b.a, t) / max(0.001, coverage), coverage);
}

#include "res://addons/sprite_rig/live/paint.gdshaderinc"
#include "res://addons/sprite_rig/live/paper.gdshaderinc"
#include "res://addons/sprite_rig/live/light.gdshaderinc"
uniform float sheet_relief = .6;
void fragment() {
	vec2 painted_coord=painted_uv(UV,vec4(0.,live_motion.y*sin(2.65*TIME-.67),TIME,live_motion.w),live_zone);

	vec4 art = texture(plate, painted_coord);
	if (face) {
		vec4 wide = texture(widening, painted_coord);
		art = expression <= 1.0 ? blend_plate(art, wide, expression) : blend_plate(wide, texture(grin, painted_coord), expression - 1.0);
	}
	NORMAL_MAP=paper_normal(plate,painted_coord,live_zone.xy,sheet_relief);
	light_coord=painted_coord;
	surface_response=vec3(.16,1.-texture(plate,painted_coord+vec2(.003,.002)).a,0.);
	ALBEDO = art.rgb;
	// Soft snow/overcast fill only on the painted subject. Scene lights
	// still shape it; this neither illuminates the room nor flashes the glass.
	EMISSION = art.rgb * rebound * vec3(0.65, 0.81, 1.0);
	ROUGHNESS = 0.91;
	SPECULAR = 0.20;
	ALPHA = art.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
}
