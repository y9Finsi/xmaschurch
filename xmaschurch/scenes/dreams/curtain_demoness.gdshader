shader_type spatial;
render_mode cull_back, shadows_disabled, specular_schlick_ggx, diffuse_burley;

uniform sampler2D ink_torso : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ink_head : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ink_eyes : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ink_brows : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ink_nose : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ink_mouth : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ink_grin : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D ink_hair : source_color, filter_linear_mipmap, repeat_disable;
uniform float expression : hint_range(0., 1.) = 0.;
uniform float head_roll = 0.;
uniform float sheet_relief = 1.44;

#include "res://addons/sprite_rig/live/paint.gdshaderinc"
#include "res://addons/sprite_rig/live/paper.gdshaderinc"
global uniform bool xmas_character_lite;
#include "res://addons/sprite_rig/live/light.gdshaderinc"

// Keep the full authored hair/collar. The folds occlude this art in depth;
// there is no rectangular cut in the source image at the shoulder.
vec4 premul(vec4 c) {
	c.a *= smoothstep(.028,.085,c.a);
	return vec4(c.rgb * c.a, c.a);
}

vec4 over(vec4 below, vec4 above) {
	return above + below * (1.-above.a);
}

void fragment() {
	vec2 uv = painted_uv(UV,vec4(.0,live_motion.y*sin(TIME*2.35),TIME,live_motion.w),live_zone);
	vec2 px = mix(vec2(286.,0.),vec2(1045.,1545.),uv);
	vec2 source_size = vec2(1344.,2985.);
	vec2 nape = vec2(675.,538.);
	float c = cos(head_roll);
	float s = sin(head_roll);
	vec2 face = (nape + mat2(vec2(c,s),vec2(-s,c)) * (px-nape)) / source_size;
	vec2 torso = px / source_size;
	vec4 art = over(premul(texture(ink_torso,torso)),premul(texture(ink_head,face)));
	art = over(art,premul(texture(ink_eyes,face)));
	art = over(art,premul(texture(ink_brows,face)));
	art = over(art,premul(texture(ink_nose,face)));
	art = over(art,mix(premul(texture(ink_mouth,face)),premul(texture(ink_grin,face)),expression));
	art = over(art,premul(texture(ink_hair,face)));
	vec4 finished = paper_cut_edge(vec4(art.rgb/max(.001,art.a),art.a),uv,TIME,paper_edge_strength(live_motion.w));
	float body_fraction=paper_body_fraction(art.a,finished.a);
	paper_light_coverage=body_fraction;
	vec3 ink=finished.rgb;
	float under_curtain = 1.-.52*smoothstep(495.,1030.,px.y);
	vec3 cheek = paper_normal(ink_head,face,vec2(.5,.112),1.);
	vec3 hair = paper_normal(ink_hair,face,vec2(.5,.112),1.);
	vec3 cloth = paper_normal(ink_torso,torso,vec2(.5,.25),1.);
	NORMAL_MAP = mix(mix(cheek,hair,texture(ink_hair,face).a),cloth,smoothstep(460.,625.,px.y));
	NORMAL_MAP_DEPTH=sheet_relief*body_fraction;
	light_coord = uv;
	surface_response = vec3(.24,.42,0.);
	ALBEDO = ink * vec3(.74,.52,.52) * under_curtain;
	EMISSION = ink * vec3(.21,.105,.118) * under_curtain;
	ROUGHNESS = .91;
	SPECULAR = .17 * body_fraction;
	ALPHA = finished.a;
	ALPHA_SCISSOR_THRESHOLD = .40;
}
