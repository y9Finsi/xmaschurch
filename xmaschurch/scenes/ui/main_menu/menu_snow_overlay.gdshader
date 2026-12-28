shader_type canvas_item;
render_mode unshaded;

// Lightweight transparent sideways snow layer drawn ON TOP of menu UI text.
uniform float time_sec = 0.0;
uniform float snow_amount : hint_range(0.0, 2.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float snow_layer(vec2 uv, float scale, float speed_x, float speed_y, float size, float seed, float t) {
	vec2 drift = vec2(t * speed_x, -t * speed_y);
	float gust = sin(t * 0.45 + seed * 3.1) * 0.08 + sin(t * 1.15 + uv.y * 2.2) * 0.03;
	vec2 p = uv * scale + drift + vec2(gust, 0.0);
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;

	float rnd = hash21(id + seed);
	if (rnd < 0.78) {
		return 0.0;
	}
	vec2 offset = (vec2(hash21(id + seed + 11.3), hash21(id + seed + 27.9)) - 0.5) * 0.68;
	vec2 d = f - offset;
	d.x *= 0.62;
	float dist = length(d);
	float alpha = smoothstep(size, size * 0.18, dist);
	float twinkle = 0.78 + 0.22 * sin(t * 2.5 + rnd * 40.0);
	return alpha * twinkle * smoothstep(0.78, 1.0, rnd);
}

void fragment() {
	vec2 aspect_uv = vec2(UV.x * (16.0 / 9.0), UV.y);
	float t = time_sec;

	// Foreground + midground flakes blowing sideways across the menu and title
	float s1 = snow_layer(aspect_uv, 8.5, 3.0, 0.78, 0.092, 1.0, t) * 0.72;
	float s2 = snow_layer(aspect_uv, 16.5, 4.3, 1.10, 0.070, 13.7, t) * 0.55;
	float s3 = snow_layer(aspect_uv, 28.0, 5.9, 1.48, 0.056, 31.2, t) * 0.40;
	float snow = clamp((s1 + s2 + s3) * snow_amount, 0.0, 0.92);
	COLOR = vec4(0.90, 0.94, 1.0, snow);
}
