shader_type canvas_item;
render_mode unshaded;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

float seed_for(float id) {
	return fract(sin(id * 91.37 + 27.19) * 4872.21);
}

void fragment() {
	// Upward streaks on the two sides only. No screen copy, bloom or painted
	// light pool: black stays black, except for the moving silhouettes of air.
	float band = (1.0 - smoothstep(0.11, 0.22, min(UV.x, 1.0 - UV.x)));
	float streak = 0.0;
	for (int i = 0; i < 16; ++i) {
		float id = float(i);
		float seed = seed_for(id + 2.0);
		float side = mod(id, 2.0) * 2.0 - 1.0;
		float x = 0.5 + side * (0.34 + 0.15 * seed);
		float speed = 0.50 + seed_for(id + 17.0) * 0.85;
		float y = fract(seed_for(id + 31.0) - speed * (progress * 2.2 + progress * progress * 4.0));
		float dy = UV.y - y;
		float lane = abs(UV.x - x + dy * side * 0.075);
		float width = 0.0009 + 0.0017 * seed;
		float length = (0.032 + 0.086 * seed) * (0.6 + 0.68 * intensity);
		float body = 1.0 - smoothstep(width, width * 2.6, lane);
		float trail = smoothstep(-0.018, 0.005, dy) * (1.0 - smoothstep(0.004, length, dy));
		streak = max(streak, body * trail * (0.44 + 0.56 * seed));
	}
	COLOR = vec4(vec3(0.38, 0.40, 0.43), streak * band * intensity * 0.41);
}
