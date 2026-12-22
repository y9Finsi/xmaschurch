shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;

uniform sampler2D wood_map : source_color, filter_nearest_mipmap, repeat_enable;
varying vec3 gate_pos;
varying flat vec3 eye;

void vertex() {
	gate_pos = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.)).xyz;
}

void fragment() {
	// Only the lining seen THROUGH the mouth is drawn. Nothing can appear
	// behind the frame as a solid cuboid when viewed from the side or rear.
	if (eye.z < -.42) { discard; }
	if (eye.z > .0351 && gate_pos.z < .035) {
		float t = (eye.z-.035)/(eye.z-gate_pos.z);
		vec2 mouth = mix(eye.xy, gate_pos.xy, t);
		if (abs(mouth.x) > 1.0141 || mouth.y < .0299 || mouth.y > 3.2551) { discard; }
	}
	float depth = max(-gate_pos.z, 0.);
	float distance_to_side = abs(abs(gate_pos.x)-1.);
	bool is_floor = gate_pos.y < .13 && abs(gate_pos.y) < distance_to_side+.09;
	bool is_ceiling = gate_pos.y > 3.09 && abs(gate_pos.y-3.255) < distance_to_side+.09;
	vec2 board_uv = vec2(depth*.78, (is_floor || is_ceiling ? gate_pos.x : gate_pos.y)*.92);
	vec3 grain = texture(wood_map, board_uv).rgb;
	float grain_light = dot(grain, vec3(.30,.52,.18));
	// Short spill from the landing lanterns, with a warm sill and cooler
	// ceiling. At the far end this converges continuously to true black.
	float reflected = exp(-2.20*depth) * (1.-smoothstep(1.3,2.4,depth));
	float lateral = .82 + .18*clamp(gate_pos.x,-1.,1.);
	vec3 rim = is_floor ? vec3(.090,.063,.050) : (is_ceiling ? vec3(.040,.042,.044) : vec3(.079,.060,.052));
	ALBEDO = rim * (.57 + 3.5*grain_light) * reflected * lateral;
}