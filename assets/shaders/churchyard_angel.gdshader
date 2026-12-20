shader_type spatial;

uniform sampler2D stone_albedo : source_color, filter_nearest_mipmap, repeat_disable;
uniform sampler2D stone_orm : filter_nearest_mipmap, repeat_disable;
uniform sampler2D stone_relief : hint_normal, filter_nearest_mipmap, repeat_disable;
uniform float pose : hint_range(0.0, 2.0, 1.0) = 0.0;

mat2 turn(float a) {
	float c = cos(a);
	float s = sin(a);
	return mat2(vec2(c,s),vec2(-s,c));
}

void vertex() {
	float weight = smoothstep(.23,.69,VERTEX.y);
	float yaw = (pose>1.5 ? .18 : -.115) * weight * step(.5,pose);
	float incline = (pose>1.5 ? -.041 : .026) * weight * step(.5,pose);
	VERTEX.xz = turn(yaw)*(VERTEX.xz - vec2(-.025,.040)) + vec2(-.025,.040);
	VERTEX.xy = turn(incline)*(VERTEX.xy - vec2(-.025,.37)) + vec2(-.025,.37);
	NORMAL.xz = turn(yaw)*NORMAL.xz;
	NORMAL.xy = turn(incline)*NORMAL.xy;
	TANGENT.xz = turn(yaw)*TANGENT.xz;
	TANGENT.xy = turn(incline)*TANGENT.xy;
	BINORMAL.xz = turn(yaw)*BINORMAL.xz;
	BINORMAL.xy = turn(incline)*BINORMAL.xy;
}

void fragment() {
	vec3 src = texture(stone_albedo,UV).rgb;
	float value = dot(src,vec3(.213,.715,.072));
	vec3 grey = mix(src,vec3(value)*vec3(.97,1.00,1.00),.78);
	ALBEDO = grey * vec3(.85,.89,.88);
	vec3 data = texture(stone_orm,UV).rgb;
	ROUGHNESS = max(.81,data.g);
	METALLIC = 0.0;
	SPECULAR = .17;
	NORMAL_MAP = texture(stone_relief,UV).rgb;
	NORMAL_MAP_DEPTH = .37;
}
