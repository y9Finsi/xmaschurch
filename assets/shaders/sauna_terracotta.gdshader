shader_type spatial;

uniform float tile_count = 10.0;
uniform vec3 tile_a : source_color = vec3(0.245, 0.213, 0.175);
uniform vec3 tile_b : source_color = vec3(0.34, 0.286, 0.228);
uniform vec3 grout_color : source_color = vec3(0.106, 0.097, 0.084);

float hash2(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 uv = UV * tile_count;
	vec2 id = floor(uv);
	vec2 f = fract(uv);
	float gx = smoothstep(0.0, 0.035, f.x) * (1.0 - smoothstep(0.965, 1.0, f.x));
	float gy = smoothstep(0.0, 0.035, f.y) * (1.0 - smoothstep(0.965, 1.0, f.y));
	float tile_mask = gx * gy;
	float rnd = hash2(id);
	float speckle = hash2(floor(uv * 13.0));
	vec3 col = mix(tile_a, tile_b, rnd) * (0.89 + 0.19 * speckle);
	ALBEDO = mix(grout_color, col, tile_mask);
	ROUGHNESS = mix(0.94, 0.67, tile_mask * (0.6 + rnd * 0.4));
	SPECULAR = 0.29;
}
