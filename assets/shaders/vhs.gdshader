shader_type canvas_item;
render_mode unshaded;

// Story-only peripheral pulse driven by the existing shadow-distance cue.
// No screen read, resampling, exposure, vignette or film grain in normal play.
uniform float threat_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 side = (UV - vec2(0.5)) * vec2(1.63, 1.0);
	float edge = smoothstep(0.46, 0.89, length(side));
	float easing = smoothstep(0.06, 0.92, threat_amount);
	float pulse = 0.72 + 0.28 * sin(TIME * mix(3.1, 5.6, easing));
	COLOR = vec4(0.076, 0.083, 0.121, edge * easing * (0.041 + 0.060 * pulse));
}
