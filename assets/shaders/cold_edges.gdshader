shader_type canvas_item;

// Холодная дымка на периферии. Середина кадра остаётся прозрачной.
void fragment() {
	vec2 p = abs(UV * 2.0 - 1.0);
	float edge = dot(p * p, p * p);
	float grain = fract(sin(dot(floor(UV * 640.0), vec2(12.9898, 78.233))) * 43758.5453);
	float mist = smoothstep(.35, 1.8, edge + grain * .17);
	COLOR = vec4(.42, .63, .82, COLOR.a * mist * (.21 + .09 * grain));
}
