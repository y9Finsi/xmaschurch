shader_type spatial;
uniform sampler2D original : source_color,filter_nearest_mipmap,repeat_disable;
uniform sampler2D chip_detail : hint_normal,filter_nearest_mipmap,repeat_enable;
varying vec3 tool_p;
void vertex() { tool_p=VERTEX; }
void fragment() {
	vec3 paint=texture(original,UV).rgb;
	float blade=1.-smoothstep(.274,.316,tool_p.y);
	float grain=dot(paint,vec3(.27,.56,.17));
	// Worn, snow-scuffed sheet steel and unvarnished wood share one source atlas.
	vec3 steel=vec3(.19,.224,.248)*(.52+grain*1.15);
	vec3 grip=vec3(.32,.218,.133)*(.59+grain*1.4);
	ALBEDO=mix(grip,steel,blade);
	float rim=1.-smoothstep(.0,.095,tool_p.y);
	ALBEDO+=vec3(.12,.14,.15)*rim;
	ROUGHNESS=mix(.93,.69,blade);
	SPECULAR=mix(.2,.36,blade);
	vec2 grit=texture(chip_detail,vec2(tool_p.x*2.2+tool_p.z,tool_p.y*.92)).rg*2.-1.;
	vec3 view_n=normalize(NORMAL);
	vec3 micro=TANGENT*grit.x-BINORMAL*grit.y;
	NORMAL=normalize(view_n+mix(.10,.19,blade)*(micro-view_n*dot(view_n,micro)));
	EMISSION=ALBEDO*vec3(.13,.16,.20);
}
