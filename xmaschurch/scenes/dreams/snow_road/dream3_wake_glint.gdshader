shader_type spatial;
render_mode blend_add, depth_draw_never, cull_disabled, unshaded, fog_disabled;

uniform float pulse = 0.0;

void fragment() {
	// The glass carries a narrow soft reflection like one strip of a window.
	// This is an achromatic surface accent, not a screen overlay or a flash.
	vec2 uv = UV * 2.0 - 1.0;
	float taper = 1.0 - smoothstep(0.61, 1.0, abs(uv.y));
	float edge = (1.0 - smoothstep(0.04, 0.26, abs(uv.x + uv.y * .08)));
	float haze = exp(-abs(uv.x) * 5.2) * 0.24;
	ALBEDO = vec3(0.78);
	ALPHA = pulse * taper * (edge * .76 + haze);
}
