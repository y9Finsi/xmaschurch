shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;

uniform float speed : hint_range(0.5, 12.0) = 4.8;
uniform float sway : hint_range(0.0, 0.25) = 0.045;
uniform vec3 inner_color : source_color = vec3(1.0, 0.96, 0.72);
uniform vec3 mid_color : source_color = vec3(1.0, 0.56, 0.12);
uniform vec3 outer_color : source_color = vec3(0.85, 0.16, 0.04);

void vertex() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	VERTEX.x += sin(TIME * speed + h * 5.0) * sway * h * h;
	VERTEX.z += cos(TIME * speed * 0.8 + h * 4.0) * sway * 0.6 * h * h;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453123);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x),
		f.y
	);
}

void fragment() {
	float h = clamp(1.0 - UV.y, 0.0, 1.0);
	float cx = (UV.x - 0.5) * 2.0;

	float n = noise(vec2(UV.x * 3.0, UV.y * 4.0 - TIME * speed * 0.65));
	float width = mix(0.62, 0.04, pow(h, 0.72)) + (n - 0.5) * 0.24 * h;
	float shape = smoothstep(width, width * 0.25, abs(cx));
	float vertical = smoothstep(0.0, 0.14, h) * smoothstep(1.0, 0.55, h);
	float flame = clamp(shape * vertical, 0.0, 1.0);

	vec3 col = mix(outer_color, mid_color, smoothstep(0.15, 0.55, flame));
	col = mix(col, inner_color, smoothstep(0.62, 0.96, flame) * (1.0 - h * 0.55));

	ALBEDO = col * (1.7 + n * 0.7);
	ALPHA = flame;
}
