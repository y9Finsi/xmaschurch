shader_type spatial;
render_mode unshaded,blend_mix,cull_disabled,depth_draw_never,shadows_disabled;
uniform float weight=1.;
void fragment(){
	vec2 ellipse=(UV-.5)*vec2(4.4,3.9);
	ALBEDO=vec3(.012);
	ALPHA=weight*.46*exp(-dot(ellipse,ellipse))*(1.-smoothstep(.39,.50,max(abs(UV.x-.5),abs(UV.y-.5))));
}
