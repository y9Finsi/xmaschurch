shader_type spatial;
render_mode diffuse_burley;

instance uniform float deserted = 0.0;
instance uniform float occupied_glow = 0.56;
varying vec2 pane_uv;
varying vec3 world_pos;

float grain(vec2 p) {
	return fract(sin(dot(p, vec2(21.71, 57.13))) * 4670.31);
}

void vertex() {
	pane_uv = VERTEX.xy / vec2(3.68, 1.61) + 0.5;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = clamp(pane_uv, vec2(0.0), vec2(1.0));
	vec2 side_distance = min(uv, vec2(1.0) - uv);
	float frost = 1.0 - smoothstep(0.025, 0.245, min(side_distance.x * 1.6, side_distance.y));
	float grit = grain(floor(world_pos.xy * 34.0));
	float streak = grain(vec2(floor(world_pos.x * 19.0), floor(world_pos.y * 1.8)));
	float band = 1.0 - smoothstep(0.03, 0.19, abs(uv.y - 0.66));
	float shadow_strip = mix(0.83, 1.0, smoothstep(0.34, 0.53, uv.x));
	vec3 cold = mix(vec3(0.111, 0.154, 0.187), vec3(0.31, 0.382, 0.419), frost);
	ALBEDO = cold * (0.78 + 0.18 * grit + 0.15 * streak);
	ROUGHNESS = mix(0.61, 0.88, frost);
	vec3 occupied = vec3(0.62, 0.442, 0.291) * occupied_glow * shadow_strip * (0.38 + 0.40 * band);
	vec3 shuttered = vec3(0.081, 0.104, 0.127) * (0.29 + 0.26 * band);
	EMISSION = mix(occupied, shuttered, deserted) * (1.0 - frost * 0.49);
}
