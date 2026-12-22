shader_type canvas_item;
render_mode unshaded;

void fragment() {
	// The very same persistent cover is opaque when its alpha reaches 1.
	// Only the Family departure uses this short eyelid-shaped close.
	float close_amount = COLOR.a;
	vec2 eye = UV - vec2(.5, .52);
	float curve = abs(eye.y) * 2.0 + .22 * pow(abs(eye.x) * 2.0, 2.0);
	float lid = mix(1.31, -.14, close_amount);
	float cover = smoothstep(lid - .08, lid + .055, curve);
	cover *= smoothstep(0.0, .33, close_amount);
	cover = mix(cover, 1.0, smoothstep(.87, 1.0, close_amount));
	COLOR = vec4(0.0, 0.0, 0.0, cover);
}
