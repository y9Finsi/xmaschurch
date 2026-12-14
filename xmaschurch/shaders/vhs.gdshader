shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

uniform float grain_amount : hint_range(0.0, 0.2) = 0.04;
uniform float scanline_amount : hint_range(0.0, 0.5) = 0.12;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.45;
uniform float chromatic_aberration : hint_range(0.0, 0.01) = 0.0018;

float rand(vec2 co) {
	return fract(sin(dot(co.xy, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec2 uv = SCREEN_UV;

	// Subtle chromatic aberration
	float r = texture(screen_texture, uv + vec2(chromatic_aberration, 0.0)).r;
	float g = texture(screen_texture, uv).g;
	float b = texture(screen_texture, uv - vec2(chromatic_aberration, 0.0)).b;
	vec3 col = vec3(r, g, b);

	// Scanlines
	float scanline = sin(uv.y * 480.0 * 3.14159) * 0.5 + 0.5;
	col -= scanline * scanline_amount * 0.25;

	// Film grain
	float noise = (rand(uv + fract(TIME)) - 0.5) * grain_amount;
	col += noise;

	// Vignette
	vec2 center = uv - 0.5;
	float dist = length(center);
	col *= 1.0 - smoothstep(0.35, 0.85, dist) * vignette_strength;

	COLOR = vec4(col, 1.0);
}
