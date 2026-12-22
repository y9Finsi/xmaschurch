shader_type spatial;

uniform float plank_count = 16.0;
uniform vec3 wood_dark : source_color = vec3(0.22, 0.12, 0.06);
uniform vec3 wood_light : source_color = vec3(0.46, 0.27, 0.13);

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	float px = UV.x * plank_count;
	float id = floor(px);
	float fx = fract(px);
	float seam = smoothstep(0.0, 0.06, fx) * smoothstep(1.0, 0.94, fx);
	float grain = sin(UV.y * 42.0 + hash(id) * 20.0 + sin(UV.x * 90.0) * 1.6) * 0.5 + 0.5;
	float shade = 0.72 + hash(id * 3.17) * 0.38;
	vec3 col = mix(wood_dark, wood_light, grain * 0.65 + 0.15) * shade;
	col *= mix(0.32, 1.0, seam);
	ALBEDO = col;
	ROUGHNESS = mix(0.92, 0.58, grain * 0.5);
	SPECULAR = 0.35;
}
