shader_type canvas_item;
render_mode unshaded;

// Infinite optimized sideways snow + subtle Fears to Fathom VHS/CRT glitch overlay.
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform float time_sec = 0.0;
uniform float snow_amount : hint_range(0.0, 2.0) = 1.0;
uniform float vhs_amount : hint_range(0.0, 1.0) = 0.72;
uniform float scanline_strength : hint_range(0.0, 1.0) = 0.14;
uniform float grain_strength : hint_range(0.0, 1.0) = 0.055;
uniform float glitch_strength : hint_range(0.0, 1.0) = 0.65;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.48;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float snow_layer(vec2 uv, float scale, float speed_x, float speed_y, float size, float seed, float t) {
	vec2 drift = vec2(t * speed_x, -t * speed_y);
	// Slight sinusoidal wind gust wobble
	float gust = sin(t * 0.45 + seed * 3.1) * 0.08 + sin(t * 1.15 + uv.y * 2.2) * 0.03;
	vec2 p = uv * scale + drift + vec2(gust, 0.0);
	vec2 id = floor(p);
	vec2 f = fract(p) - 0.5;

	float rnd = hash21(id + seed);
	if (rnd < 0.76) {
		return 0.0;
	}
	vec2 offset = (vec2(hash21(id + seed + 11.3), hash21(id + seed + 27.9)) - 0.5) * 0.68;
	vec2 d = f - offset;
	// Stretch flake slightly horizontally in the wind direction
	d.x *= 0.62;
	float dist = length(d);
	float alpha = smoothstep(size, size * 0.18, dist);
	float twinkle = 0.78 + 0.22 * sin(t * 2.5 + rnd * 40.0);
	return alpha * twinkle * smoothstep(0.76, 1.0, rnd);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 res = vec2(1280.0, 720.0);
	float aspect = res.x / res.y;
	vec2 aspect_uv = vec2(uv.x * aspect, uv.y);

	// Occasional quick horizontal tracking glitch band (analog VHS feel)
	float t = time_sec;
	float glitch_gate = smoothstep(0.935, 0.99, sin(t * 0.83) * sin(t * 2.17 + 1.3));
	float band_y = fract(t * 0.19);
	float band_mask = 1.0 - smoothstep(0.015, 0.07, abs(uv.y - band_y));
	float line_id = floor(uv.y * 180.0);
	float line_jitter = (hash21(vec2(line_id, floor(t * 18.0))) - 0.5);
	float shift_x = 0.0;
	shift_x += band_mask * glitch_gate * 0.018 * line_jitter * glitch_strength;
	// Tiny constant analog head wobble
	shift_x += (hash21(vec2(floor(uv.y * 260.0), floor(t * 14.0))) - 0.5) * 0.0012 * vhs_amount;
	vec2 sample_uv = clamp(uv + vec2(shift_x, 0.0), vec2(0.001), vec2(0.999));

	// Edge-weighted subtle RGB chromatic aberration
	vec2 centered = uv - 0.5;
	float edge = dot(centered, centered) * 2.4;
	float chroma = (0.0009 + edge * 0.0022 + band_mask * glitch_gate * 0.0045) * vhs_amount;
	vec3 col;
	col.r = texture(screen_tex, clamp(sample_uv + vec2(chroma, 0.0), vec2(0.001), vec2(0.999))).r;
	col.g = texture(screen_tex, sample_uv).g;
	col.b = texture(screen_tex, clamp(sample_uv - vec2(chroma, 0.0), vec2(0.001), vec2(0.999))).b;

	// Subtle cool-blue horror grade matching Fears to Fathom mood
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(vec3(luma), col, 0.92);
	col *= vec3(0.96, 0.98, 1.04);

	// Snow is rendered in menu_snow_overlay.gdshader on top of the UI text.
	// Fine CRT horizontal scanlines
	float scan = sin(uv.y * 540.0 * 3.14159265) * 0.5 + 0.5;
	col *= 1.0 - scan * scanline_strength * vhs_amount;

	// Animated static film grain / noise
	float grain = hash21(floor(FRAGCOORD.xy * 0.9) + vec2(floor(t * 24.0) * 17.3, floor(t * 24.0) * 7.1)) - 0.5;
	col += grain * grain_strength * vhs_amount;

	// Rare white VHS static streak inside glitch band
	float streak = smoothstep(0.985, 1.0, hash21(vec2(floor(t * 24.0), line_id))) * band_mask * glitch_gate;
	col += vec3(0.28, 0.32, 0.38) * streak * glitch_strength;

	// Soft dark edge vignette (stronger on left/right corners for text readability)
	float vig = smoothstep(0.32, 1.08, length(centered * vec2(1.18, 1.05)));
	col *= 1.0 - vig * vignette_strength;

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
