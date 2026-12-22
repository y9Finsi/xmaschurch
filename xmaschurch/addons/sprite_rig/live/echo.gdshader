shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D history:filter_linear,repeat_disable;
uniform float strength;
void fragment(){
	vec2 d=vec2(.012,0.);
	float a=texture(history,UV).a*.5+.25*(texture(history,UV+d).a+texture(history,UV-d).a);
	ALBEDO=vec3(.013,.006,.022);
	ALPHA=strength*a;
}
