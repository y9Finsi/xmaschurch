shader_type canvas_item;
render_mode unshaded, blend_disabled;

// One native-resolution camera finish, below UI. No resize, blur, or chromatic offsets.
uniform sampler2D screen_buffer : hint_screen_texture, repeat_disable, filter_nearest;
uniform sampler3D display_grade : repeat_disable, filter_linear;
uniform bool use_display_grade = false;
// Only the night doorway blend uses a second lookup in this same pass.
uniform sampler3D secondary_display_grade : repeat_disable, filter_linear;
uniform float secondary_grade_mix : hint_range(0., 1.) = 0.;
// Default 1.0 preserves the original LUT. Only the offline camera lab changes it.
uniform float display_grade_strength : hint_range(0., 1.) = 1.0;
uniform bool hdr_canvas = false;
uniform float world_brightness : hint_range(0., 1.) = 1.0;
uniform float vignette_strength : hint_range(0., 1.) = .20;
uniform float grain_strength : hint_range(0., 1.) = .03;
uniform float psx_amount : hint_range(0., 1.) = 0.;

// Photographic exposure and film-like noise adapted from TuniTem,
// Realistic Photography Camera (CC0 1.0). The controller meters the
// existing scene rather than replacing its exposure.
// https://godotshaders.com/shader/realistic-photography-camera/
uniform bool photographic_enabled = true;
uniform bool photo_lite = false;
uniform float photo_exposure_multiplier = 1.;
uniform float photo_grain_strength = .015;

// PixelDither by annie, 2025 – MIT, adapted to the shared screen finish.
// https://godotshaders.com/shader/pixeldither-color-quantizer-with-palette-support/
/*
Copyright (c) 2025 annie

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
*/

// PixelDither is disabled in normal gameplay. Its optional nearest-palette
// table is computed once on CPU for the quantized RGB lattice.
uniform bool pixel_dither_enabled = false;
uniform bool pixel_dither_use_palette = true;
uniform sampler2D pixel_dither_palette_lookup : repeat_disable, filter_nearest;
uniform bool pixel_dither_ordered = false;
uniform int pixel_dither_size : hint_range(1, 16) = 2;
uniform int pixel_dither_scale : hint_range(1, 64) = 2;
uniform int pixel_dither_levels : hint_range(2, 16) = 16;
uniform float pixel_dither_threshold : hint_range(0., 1.) = .5;
uniform float pixel_dither_intensity : hint_range(0., 1.) = 1.;
const int PIXEL_DITHER_PATTERN[16] = int[16](
	-4, 0, -3, 1, 2, -2, 3, -1,
	-3, 1, -4, 0, 3, -1, 2, -2
);

// Pixel grid and 4x4 ordered dither adapted from Francisco Cidade's
// PSX - Godot Shader (Free) v1.0.2, shaders/psx_screen.gdshader (CC0 1.0).
// https://fcidade.itch.io/psx-godot-shader-free
// https://creativecommons.org/publicdomain/zero/1.0/
const int BAYER4[16] = int[16](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
const float PSX_LEVELS = 31.0; // 5 bits per RGB channel.
const float PSX_DITHER = .85;
const float PSX_GRID_BLEND = .62;

float grain_hash(vec2 p) {
	vec3 h = fract(vec3(p.xyx) * vec3(.1031,.1030,.0973));
	h += dot(h, h.yzx + 33.33);
	return fract((h.x + h.y) * h.z);
}

// TuniTem uses 3 channels of gradient Perlin noise. Keep a single
// monochrome smoothed value field: 4 scalar hashes, no extra texture
// fetches or history. Lower quality keeps the original two-hash grain.
float film_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 blend = smoothstep(vec2(0.), vec2(1.), fract(p));
	float a = grain_hash(cell);
	float b = grain_hash(cell + vec2(1.,0.));
	float c = grain_hash(cell + vec2(0.,1.));
	float d = grain_hash(cell + vec2(1.,1.));
	return (mix(mix(a,b,blend.x),mix(c,d,blend.x),blend.y)-.5) * 2.;
}

vec3 linear_to_display(vec3 v) {
	return mix(12.92 * v, 1.055 * pow(max(v, vec3(0.)), vec3(1. / 2.4)) - .055, step(vec3(.0031308), v));
}

vec3 display_to_linear(vec3 v) {
	return mix(v / 12.92, pow(max((v + .055) / 1.055, vec3(0.)), vec3(2.4)), step(vec3(.04045), v));
}

void fragment() {
	vec3 scene_rgb = texture(screen_buffer, SCREEN_UV).rgb;
	vec2 finish_uv = SCREEN_UV;
	float pixel_mix = pixel_dither_enabled ? pixel_dither_intensity : 0.;
	// At zero or disabled the legacy path is exactly unchanged. At full
	// PixelDither strength, do not quantize a second time with PSX.
	float legacy_psx = psx_amount * (1. - pixel_mix);
	vec2 psx_cell = vec2(0.);
	if (legacy_psx > 0.) {
		// Physical screen pixels only. Never change the viewport or 3D render scale.
		float pixel_size = SCREEN_PIXEL_SIZE.y <= 1.0 / 640.0 ? 2.0 : 1.0;
		psx_cell = floor(FRAGCOORD.xy / pixel_size);
		if (pixel_size > 1.) {
			vec2 cell_uv = (psx_cell + .5) * pixel_size * SCREEN_PIXEL_SIZE;
			vec3 grid_rgb = texture(screen_buffer, cell_uv).rgb;
			scene_rgb = mix(scene_rgb, grid_rgb, legacy_psx * PSX_GRID_BLEND);
		}
	}
	ivec2 pixel_dither_cell = ivec2(0);
	if (pixel_mix > 0.) {
		ivec2 dimensions = textureSize(screen_buffer, 0);
		ivec2 pixel = clamp(ivec2(SCREEN_UV * vec2(dimensions)), ivec2(0), dimensions - ivec2(1));
		pixel_dither_cell = pixel / pixel_dither_scale;
		ivec2 anchor = pixel_dither_cell * pixel_dither_scale;
		// Original upper-left texel sampling; one extra screen read only
		// while enabled. Post effects share this pixel coordinate at full mix.
		scene_rgb = mix(scene_rgb, texelFetch(screen_buffer, anchor, 0).rgb, pixel_mix);
		finish_uv = mix(SCREEN_UV, (vec2(anchor) + .5) / vec2(dimensions), pixel_mix);
	}
	vec3 c = hdr_canvas ? linear_to_display(scene_rgb) : scene_rgb;
	if (use_display_grade) {
		vec3 bounded_grade = clamp(c, vec3(0.), vec3(1.));
		vec3 graded = texture(display_grade, bounded_grade).rgb;
		if (secondary_grade_mix > 0.) {
			graded = mix(graded, texture(secondary_display_grade, bounded_grade).rgb, secondary_grade_mix);
		}
		graded += max(c - 1., vec3(0.));
		c = mix(c, graded, display_grade_strength);
	}
	const vec3 LUMA = vec3(.299,.587,.114);
	float y = dot(clamp(c, vec3(0.), vec3(1.)), LUMA);
	// Gentle lens trim after the shared LUT; keep near-black detail intact.
	// The controller softens it further in authored dreams, without altering
	// the environment's exposure or its local compositing/desaturation.
	c *= mix(1.0, world_brightness, smoothstep(.020,.18,y));
	if (photographic_enabled) {
		// Metered exposure trim on display-band midtones only. Preserve
		// authored black floor, highlight rolloff and HDR headroom.
		float photo_weight = smoothstep(.025,.16,y) * (1.-smoothstep(.72,1.,y));
		c *= mix(1., photo_exposure_multiplier, photo_weight);
	}
	float r = length(finish_uv - vec2(.5));
	// The selected lens profile darkens the perimeter, never the middle.
	// Deep shadows get a little more headroom instead of a second dark grade.
	float vignette = smoothstep(.27,.61,r) * mix(.78,1.,smoothstep(.045,.22,y));
	c *= 1. - vignette_strength * vignette;
	if (legacy_psx > 0.) {
		// Quantize only the graded display band; preserve HDR headroom above it.
		// Do this before existing grain so the ordered pattern stays stable.
		ivec2 ic = ivec2(psx_cell);
		float t = (float(BAYER4[(ic.y & 3) * 4 + (ic.x & 3)]) + 0.5) / 16.0 - 0.5;
		vec3 bounded = clamp(c, vec3(0.), vec3(1.));
		vec3 quantized = clamp(floor(bounded * PSX_LEVELS + t * PSX_DITHER + .5) / PSX_LEVELS, vec3(0.), vec3(1.));
		c += (quantized - bounded) * legacy_psx;
	}
	if (pixel_mix > 0.) {
		vec3 bounded = clamp(c, vec3(0.), vec3(1.));
		vec3 input_color = bounded;
		if (pixel_dither_ordered) {
			int x = pixel_dither_cell.x % 4;
			int y = pixel_dither_cell.y % 4;
			float dither = float(PIXEL_DITHER_PATTERN[y * 4 + x] * pixel_dither_size) / 255.;
			input_color = clamp(input_color + vec3(dither), vec3(0.), vec3(1.));
		}
		float last = float(pixel_dither_levels - 1);
		// Threshold .5 is the source shader's round-to-nearest. Other
		// values move the transition without changing the level lattice.
		ivec3 quantized_index = ivec3(clamp(floor(input_color * last + (1. - pixel_dither_threshold)), vec3(0.), vec3(last)));
		vec3 quantized = vec3(quantized_index) / last;
		if (pixel_dither_use_palette) {
			// CPU lookup stores the nearest palette color for each snapped
			// RGB lattice point. No per-fragment nearest search or filtering.
			ivec2 lookup = ivec2(quantized_index.r + quantized_index.g * pixel_dither_levels, quantized_index.b);
			quantized = texelFetch(pixel_dither_palette_lookup, lookup, 0).rgb;
		}
		// Preserve HDR headroom and the existing post-quantization film grain.
		c += (quantized - bounded) * pixel_mix;
	}
	float luma = dot(clamp(c, vec3(0.), vec3(1.)), LUMA);
	float edge_luma = abs(luma * 2. - 1.);
	float weight = (1. - .7 * edge_luma * edge_luma) * smoothstep(.0,.055,luma);
	float tick = floor(TIME * 24.);
	vec2 o = vec2(mod(tick,97.)*17.13,mod(tick,89.)*5.71);
	vec2 cell = floor(FRAGCOORD.xy / 2.05);
	if (photographic_enabled && !photo_lite) {
		// 24-Hz smoothly correlated film-grain clusters ~2 screen pixels.
		// The dark floor stays quiet, particularly in the woods and red room.
		float mono = film_noise(FRAGCOORD.xy / 2.15 + o);
		c += vec3(mono * photo_grain_strength * weight);
	} else {
		float mono = grain_hash(cell + o) + grain_hash(cell + o + vec2(13.7,3.1)) - 1.;
		c += vec3(mono * (photographic_enabled ? photo_grain_strength : grain_strength) * weight);
	}
	COLOR = vec4(hdr_canvas ? display_to_linear(max(c,vec3(0.))) : clamp(c,vec3(0.),vec3(1.)), 1.);
}
