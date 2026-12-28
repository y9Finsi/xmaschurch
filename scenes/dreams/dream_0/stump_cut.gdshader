shader_type spatial;

varying vec2 cross_section;
void vertex() {
	cross_section = VERTEX.xz + vec2(.05,.026);
}
void fragment() {
	float radius = length(cross_section * vec2(1.04,.96));
	float a = atan(cross_section.y, cross_section.x);
	float bands = sin(radius*174.0 + .65*sin(a*4.0) + .42*sin(a*11.0 + radius*19.0));
	float edge = smoothstep(.232,.278,radius);
	float split = smoothstep(.995,.999,cos(a+.73+radius*.76)) * smoothstep(.077,.18,radius);
	float chip = (1.0-smoothstep(.008,.021,abs(cross_section.x+.078+cross_section.y*.29))) *
		(1.0-smoothstep(.052,.135,abs(cross_section.y+.029)));
	float fiber = fract(sin(dot(floor(cross_section*134.0),vec2(17.31,83.17)))*4536.9);
	vec3 sapwood = vec3(.315,.202,.107) * (.89+.105*bands+.075*fiber-.47*split+.15*chip);
	ALBEDO = mix(sapwood,vec3(.098,.066,.041),edge*.75);
	ROUGHNESS = .91;
}
