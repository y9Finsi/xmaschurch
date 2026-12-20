shader_type spatial;

uniform sampler2D paper : source_color, repeat_enable, filter_nearest_mipmap;

void fragment() {
	vec2 q = (floor(UV*vec2(104.0,124.0))+.5)/vec2(104.0,124.0);
	vec2 edge = min(q,1.0-q);
	float grain = texture(paper,q*.84+vec2(.08,.12)).r;
	float frame = smoothstep(.045,.07,min(edge.x,edge.y))*(1.0-smoothstep(.074,.092,min(edge.x,edge.y)));
	float header = step(q.y,.234)*step(.116,q.y)*step(.114,edge.x);
	float foot = step(.805,q.y)*step(q.y,.871)*step(.114,edge.x);
	float ornament = (1.0-smoothstep(.006,.019,abs(q.y-(.705 + .085*abs(q.x-.5)*2.0))))*step(.14,edge.x);
	vec3 warm = vec3(.68,.56,.37)*(.81+.22*grain);
	vec3 ink = vec3(.42,.084,.048)*(.84+.17*grain);
	ALBEDO = mix(warm,ink,max(max(header,foot)*.83,max(frame,ornament)*.71));
	ROUGHNESS = .95;
	SPECULAR = .14;
}
