shader_type spatial;
render_mode cull_back;
varying vec3 local;
// Small overcast reflection on the dark meniscus, not a polished metal disk.
void vertex() { local=VERTEX; }
void fragment() {
	vec2 pos=local.xz;
	float ripple=.5+.5*sin(length(pos-vec2(.12,.01))*71.-TIME*1.8+sin(pos.y*15.)*.36);
	float shoal=smoothstep(.54,.70,length(pos));
	float strip=smoothstep(.84,.997,ripple)*(.55+.45*sin(pos.x*21.));
	ALBEDO=mix(vec3(.029,.053,.061),vec3(.054,.081,.082),shoal)+strip*.015;
	ROUGHNESS=.74;
	SPECULAR=.18;
	EMISSION=vec3(.017,.029,.036)*(1.+strip*.65);
}
