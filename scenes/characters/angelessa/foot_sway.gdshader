shader_type canvas_item;
uniform float sway_rad = 0.0;
varying vec4 tint;

void vertex() {
	tint = COLOR;
}

void fragment() {
	const vec2 atlas = vec2(592.0, 1032.0);
	const vec2 ankle = vec2(143.0, 731.0);
	vec2 p = UV * atlas;
	float region = (1.0 - smoothstep(173.0, 226.0, p.x)) * smoothstep(678.0, 761.0, p.y);
	float angle = -sway_rad * region;
	vec2 local = p - ankle;
	float sn = sin(angle);
	float cs = cos(angle);
	vec2 sample_point = ankle + vec2(cs * local.x - sn * local.y, sn * local.x + cs * local.y);
	COLOR = texture(TEXTURE, sample_point / atlas) * tint;
}
