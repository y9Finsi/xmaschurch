shader_type canvas_item;
render_mode unshaded;

// The cold cue is physical breath and snow. Retain only the authored blink.
uniform float eyelids = 0.0;
uniform float mist = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float shut = smoothstep(1.12, 1.26, abs(p.y) + 0.12 * p.x * p.x + 1.26 * eyelids);
	COLOR = vec4(0.0, 0.0, 0.0, shut);
}
