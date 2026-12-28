shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D scene_color:hint_screen_texture,filter_linear,repeat_disable;
uniform float energy;
uniform float clock;
global uniform bool xmas_character_lite;
void fragment(){
	vec2 d=(UV-.5)*2.;
	float mask=1.-smoothstep(.04,1.,dot(d,d));
	if (xmas_character_lite) {
		ALBEDO=vec3(.12,.04,.03);
		ALPHA=mask*min(.28,energy*.35);
	} else {
		vec2 wave=vec2(sin(UV.y*33.+clock*9.)+.32*sin(UV.y*71.-clock*5.),.25*cos(UV.x*29.+clock*6.));
		ALBEDO=texture(scene_color,SCREEN_UV+energy*wave*.003*mask).rgb;
		ALPHA=mask*min(1.,energy*1.6);
	}
}
