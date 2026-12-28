shader_type canvas_item;
render_mode unshaded;

uniform sampler2D room : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform bool waking = false;
uniform float progress : hint_range(0.0, 1.0) = 0.0;

float ink(vec2 i) {
	return fract(sin(dot(i, vec2(127.1, 311.7))) * 43758.5453);
}

float noise_at(vec2 at) {
	vec2 i = floor(at);
	vec2 f = fract(at);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(ink(i), ink(i + vec2(1, 0)), f.x),
		mix(ink(i + vec2(0, 1)), ink(i + vec2(1, 1)), f.x), f.y);
}

vec2 swivel(vec2 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec2(c * v.x - s * v.y, s * v.x + c * v.y);
}

vec3 ribbons(vec2 p, float t, float spin) {
	float r = length(p);
	vec2 swept = swivel(p, 4.8 * r - spin);
	float low = noise_at(swept * vec2(5.0, 17.0) + vec2(t * 1.25, -.67));
	float fine = noise_at(swept * vec2(8.0, 30.0) + vec2(-t * 1.52, 5.21));
	float filaments = smoothstep(.53, .91, .63 * low + .37 * fine);
	float area = smoothstep(.26, .80, r);
	float band = noise_at(swept * 3.75 + 4.29);
	vec3 ink_light = mix(vec3(.11, .27, .49), vec3(.55, .27, .11), smoothstep(.29, .73, band));
	return ink_light * filaments * area;
}

void fragment() {
	float t = clamp(progress, 0.0, 1.0);
	vec2 aspect = vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	vec2 anchor = vec2(.48, .53);
	vec2 p = (UV - anchor) * aspect;
	float r = length(p);
	if (!waking) {
		// Think of light from the fall smearing into the dark, not a closing
		// circle. The whole viewport then reaches true black together.
		float wash = smoothstep(.0, 1.0, t);
		float curl = smoothstep(.12, .38, t) * (1.0 - smoothstep(.52, .91, t));
		vec3 threads = ribbons(p, t, 1.26 + 1.20 * t) * curl * .24;
		COLOR = vec4(threads, wash);
	} else {
		float exposure = smoothstep(.01, .58, t);
		float blink = smoothstep(.285,.342,t)*(1.-smoothstep(.342,.453,t));
		float lid = smoothstep(.0,.26,t)*(1.-.93*blink);
		float opening = smoothstep(-.08,.09,lid*.77-abs(p.y+.027)-.12*p.x*p.x);
		float focus = smoothstep(.10,.82,t)*(1.-.72*blink);
		float unwind = smoothstep(.08, .33, t) * (1.0 - smoothstep(.36, .80, t));
		float edge_motion = smoothstep(.23, .86, r);
		// Only sample positions toward the edges curl. The real camera
		// rises off the pillow; no extra roll or rotation in screen space.
		vec2 warped = swivel(p, .30 * unwind * edge_motion * (.72 + .31 * p.y));
		vec2 at = clamp(anchor + warped / aspect, vec2(.002), vec2(.998));
		vec2 drift = vec2(-warped.y, warped.x) / aspect * (.025 * unwind * edge_motion);
		float lod = 2.9 * pow(1.0 - focus, 1.3);
		vec3 field = textureLod(room, at, lod).rgb * .60;
		field += textureLod(room, clamp(at + drift, vec2(.002), vec2(.998)), lod).rgb * .20;
		field += textureLod(room, clamp(at - drift, vec2(.002), vec2(.998)), lod).rgb * .20;
		// Broad uneven diffusion, steered by the actual scene's light, not by
		// screen radius. Background never has a black ring or cardinal edge.
		float mist = noise_at(UV * vec2(3.9, 2.65) + vec2(-.28 * t, .47 * t));
		float key = dot(field, vec3(.26, .64, .10));
		float lifted = clamp(exposure + exposure * (1.0 - exposure) *
			(.66 * mist - .27 + .30 * smoothstep(.05, .41, key)), 0.0, 1.0);
		vec3 tone = mix(vec3(.78, .80, .84), vec3(1.0), focus);
		vec3 light_trail = ribbons(p, t, 2.46 - 1.48 * t) * unwind * .21;
		vec3 diffusion = field * tone * lifted;
		COLOR = vec4((diffusion + light_trail)*mix(opening,1.,smoothstep(.46,.63,t)), 1.0);
	}
}
