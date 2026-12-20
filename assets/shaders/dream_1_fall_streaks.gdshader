shader_type canvas_item;
render_mode unshaded;

uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

float noise1(float x) {
	return fract(sin(x * 91.37 + 27.19) * 4872.21);
}

void fragment() {
	// Sparse flecks rise past the viewer; the actual black set is untouched.
	float flecks = 0.0;
	for (int i = 0; i < 12; ++i) {
		float j = float(i);
		float seed = noise1(j);
		float side = mod(j, 2.0) * 2.0 - 1.0;
		float x = 0.5 + side * (0.28 + seed * 0.20);
		float speed = 0.46 + noise1(j + 11.0) * 0.88;
		float y = fract(noise1(j + 9.0) - progress * speed * 2.5 - progress * progress * speed * 3.2);
		float x_delta = UV.x - x + (UV.y - y) * side * 0.14;
		float width = 0.0009 + 0.0009 * seed;
		float length = (0.014 + seed * 0.053) * (0.44 + intensity * 0.75);
		float line = 1.0 - smoothstep(width, width * 2.2, abs(x_delta));
		float tail = 1.0 - smoothstep(0.0, length, abs(UV.y - y));
		flecks = max(flecks, line * tail * (0.40 + 0.60 * noise1(j + 4.0)));
	}
	COLOR = vec4(vec3(0.57, 0.66, 0.78), flecks * intensity * 0.24);
}
