shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled, diffuse_burley, specular_schlick_ggx;
uniform sampler2D art : source_color, filter_linear_mipmap, repeat_disable;
uniform float clock = 0.0;
uniform float activity = 1.0;

#include "res://addons/sprite_rig/live/paint.gdshaderinc"
#include "res://addons/sprite_rig/live/paper.gdshaderinc"
global uniform bool xmas_character_lite;
#include "res://addons/sprite_rig/live/light.gdshaderinc"
uniform float sheet_relief = .6;
void fragment() {
	vec2 p = painted_uv(UV,vec4(0.,live_motion.y*sin(clock*1.48-.55),clock,live_motion.w),live_zone);
	float shift_arm = exp(-dot((p - vec2(.88,.38))*vec2(7.6,10.0),(p - vec2(.88,.38))*vec2(7.6,10.0)));
	float shoulder = exp(-dot((p - vec2(.63,.23))*vec2(5.4,7.4),(p - vec2(.63,.23))*vec2(5.4,7.4)));
	float head = 1.0 - smoothstep(.10,.26,p.y);
	float breathe = sin(clock*1.48);
	float stir = sin(clock*2.45)*activity;
	p += shift_arm * vec2(-.012*stir,.006*cos(clock*2.45)*activity);
	p += shoulder * vec2(.006*stir,.0026*breathe);
	p += head * vec2(.005*breathe,-.0022*breathe);
	vec4 authored=texture(art,p);
	vec4 painted=paper_cut_sample(art,p,authored,clock,live_motion.w);
	float body=paper_body_fraction(authored.a,painted.a);
	paper_light_coverage=body;
	float in_bounds = step(0.0,p.x)*step(0.0,p.y)*step(p.x,1.0)*step(p.y,1.0);
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	NORMAL_MAP=paper_normal(art,p,live_zone.xy,sheet_relief);
	NORMAL_MAP_DEPTH=body;
	light_coord=p;
	surface_response=vec3(.16,1.-texture(art,p+vec2(.003,.002)).a,0.);
	ALBEDO = painted.rgb;
	ROUGHNESS = .964;
	SPECULAR = .13 * body;
	EMISSION = painted.rgb*.066;
	ALPHA = painted.a * in_bounds;
}
