shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, fog_disabled;

// UV-space flow anchors the smoke to the frame instead of the player's camera.
uniform float layer_phase = 0.0;

float grain(vec2 p) {
	vec3 v = fract(p.xyx * vec3(0.1031, 0.1030, 0.0973));
	v += dot(v, v.yzx + 33.33);
	return fract((v.x + v.y) * v.z);
}

float cloud(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(grain(cell), grain(cell + vec2(1.0, 0.0)), f.x),
		mix(grain(cell + vec2(0.0, 1.0)), grain(cell + vec2(1.0)), f.x), f.y);
}

void fragment() {
	vec2 local = (UV - 0.5) * vec2(2.12, 1.93);
	float clock = TIME * 0.48 + layer_phase;
	vec2 drift = UV * vec2(3.2, 4.4) + vec2(0.19 * sin(clock + 3.0 * UV.y), clock);
	float slow = cloud(drift);
	float detail = cloud(2.18 * drift + vec2(slow, -0.36 * clock));
	float rim = length(local) + 0.27 * (0.53 - slow) + 0.13 * (0.5 - detail);
	float density = 1.0 - smoothstep(0.43, 0.99, rim);
	float fringe = smoothstep(0.28, 0.85, rim) * (0.35 + detail * 0.65);
	// The dark heart stays opaque; reflected purple is confined to the curling edge.
	ALBEDO = mix(vec3(0.004, 0.003, 0.007), vec3(0.055, 0.033, 0.068), fringe);
	ALPHA = density;
}
