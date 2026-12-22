shader_type spatial;
render_mode blend_mix,cull_disabled,unshaded,shadows_disabled;
void fragment(){
	vec2 e=(UV-vec2(.50,.52))*vec2(1.85,1.78);
	float len=length(e+vec2(sin(UV.y*67.)*.013,sin(UV.x*51.)*.017));
	float softened=(1.-smoothstep(.31,.98,len))*.88;
	float floor_grain=.96+.04*sin(UV.x*24.)*sin(UV.y*17.);
	ALPHA=softened;
	ALBEDO=vec3(.016,.032,.039)*floor_grain;
}
