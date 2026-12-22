shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform float opacity = 1.;
void fragment(){
	vec2 p = UV-.5;
	vec2 foot = vec2(abs(p.x)-.14,p.y)*vec2(9.,5.);
	ALBEDO=vec3(.018,.009,.025);
	ALPHA=opacity*(.42*exp(-dot(foot,foot))+.16*exp(-dot(p,p)*24.));
}
