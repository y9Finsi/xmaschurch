shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;

uniform float downscale_factor : hint_range(1.0, 8.0, 0.5) = 3.0;
uniform float color_levels : hint_range(2.0, 64.0, 1.0) = 24.0;
uniform float dither_strength : hint_range(0.0, 2.0, 0.05) = 0.75;
uniform float vignette_intensity : hint_range(0.0, 1.0, 0.05) = 0.35;
uniform float vignette_softness : hint_range(0.1, 1.0, 0.05) = 0.45;

const mat4 BAYER_4X4 = mat4(
	vec4(0.0,  8.0,  2.0, 10.0),
	vec4(12.0, 4.0, 14.0,  6.0),
	vec4(3.0, 11.0,  1.0,  9.0),
	vec4(15.0, 7.0, 13.0,  5.0)
) / 16.0;

void fragment() {
	vec2 screen_size = 1.0 / SCREEN_PIXEL_SIZE;
	vec2 low_res_size = max(vec2(1.0), floor(screen_size / downscale_factor));
	vec2 pixel_pos = floor(SCREEN_UV * low_res_size);
	vec2 snapped_uv = (pixel_pos + 0.5) / low_res_size;

	vec4 col = texture(screen_texture, snapped_uv);

	int bx = int(mod(pixel_pos.x, 4.0));
	int by = int(mod(pixel_pos.y, 4.0));
	float bayer = BAYER_4X4[by][bx] - 0.5;

	vec3 dithered = col.rgb + (bayer * dither_strength) / color_levels;
	vec3 quantized = floor(clamp(dithered, 0.0, 1.0) * color_levels + 0.5) / color_levels;

	vec2 centered_uv = SCREEN_UV - 0.5;
	float dist = length(centered_uv) * 1.41421356;
	float vignette = smoothstep(1.0 - vignette_softness, 1.0, dist) * vignette_intensity;
	quantized *= (1.0 - vignette);

	COLOR = vec4(quantized, col.a);
}
