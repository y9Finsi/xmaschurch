shader_type canvas_item;
render_mode unshaded;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = dot(p, p * vec2(.91, 1.04));
	float breath = .025 * sin(TIME * .91);
	COLOR = vec4(.009, .007, .021, (.49 + breath) * smoothstep(.24, 1.72, r));
}
