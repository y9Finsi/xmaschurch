shader_type spatial;
varying vec3 world_normal;
varying vec3 point;
void vertex(){
	world_normal = NORMAL;
	point = VERTEX;
}
void fragment(){
	vec3 n = normalize(world_normal);
	float grit = .028*sin(point.x*.9+point.z)*sin(point.y*.76);
	float snowline = smoothstep(.46,.79,n.y+grit+clamp(point.y*.003,-.12,.24));
	ALBEDO = mix(vec3(.045,.054,.095),vec3(.69,.78,.97),snowline);
	ALBEDO *= mix(vec3(.40,.51,.73),vec3(1.,.87,.79),smoothstep(-35.,55.,point.y));
	ROUGHNESS = .92;
}
