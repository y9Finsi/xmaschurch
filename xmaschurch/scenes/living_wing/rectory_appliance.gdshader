
shader_type spatial;
// Baked enamel colour; one small smoothness wear mask around
// the handle nearest the playable aisle. The sides and top remain dry enamel.
uniform sampler2D enamel_map : source_color, repeat_enable, filter_nearest_mipmap;
uniform vec4 base : source_color = vec4(1.0);
uniform vec2 grip = vec2(0.234,0.0);
varying vec3 local_m;
varying vec3 face_normal;
void vertex() {
	local_m = VERTEX;
	face_normal = NORMAL;
}
void fragment() {
	vec2 sample_uv = local_m.zy * 1.60 + vec2(.39,.62);
	vec3 rgb = texture(enamel_map,sample_uv).rgb;
	float undertone = texture(enamel_map,sample_uv*2.92 + vec2(.14,.28)).r;
	float touch = (1.0 - smoothstep(.37,1.0,length((local_m.zy-grip)*vec2(14.4,8.7))))
		* smoothstep(.3,.87,-face_normal.x);
	float grime = touch * (.44+.56*undertone);
	ALBEDO = base.rgb * rgb * (1.0-grime*.23);
	ROUGHNESS = .82 - .12*grime;
	SPECULAR = .20;
}

