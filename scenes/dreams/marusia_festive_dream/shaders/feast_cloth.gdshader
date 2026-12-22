shader_type spatial;
render_mode cull_disabled;
void fragment(){
	vec2 p = UV * vec2(12.,9.);
	vec2 d = abs(fract(p)-.5);
	vec2 aa = max(fwidth(p),vec2(.002));
	vec2 plaid = smoothstep(vec2(.29)-aa,vec2(.29)+aa,d);
	float band = max(plaid.x,plaid.y)*.24 + plaid.x*plaid.y*.22;
	vec2 line = 1.-smoothstep(vec2(.011),vec2(.011)+aa,abs(d-.23));
	float trim = max(line.x,line.y)*clamp(1.-max(aa.x,aa.y)*4.,0.,1.);
	float hem = 1.-smoothstep(.004,.008,abs(max(abs(UV.x-.5),abs(UV.y-.5))-.46));
	ALBEDO = mix(mix(vec3(.30,.012,.029),vec3(.052,.006,.02),band*1.9),vec3(.95,.57,.19),max(trim*.52,hem));
	ROUGHNESS = .89;
}
