shader_type spatial;
render_mode unshaded;
float hash21(vec2 p) {
	return fract(sin(dot(p,vec2(17.589,91.377)))*43758.5453);
}
void fragment() {
	vec2 p = UV;
	float flicker = floor(TIME * 11.0);
	float scan = 0.68 + 0.32 * sin(p.y * 414.0);
	float grit = hash21(floor(p * vec2(129.0, 83.0)) + flicker * 1.37);
	float white_line = 1.0 - smoothstep(0.0, 0.13, abs(fract(p.y + TIME * 0.16) - 0.42));
	float signal = 0.21 + 0.14 * grit + 0.09 * white_line;
	float vignette = 1.0 - clamp(dot((p-.5) * vec2(1.35,1.2),(p-.5) * vec2(1.35,1.2)),0.0,0.7);
	ALBEDO = vec3(.38, .56, .64) * signal * scan * vignette;
	EMISSION = vec3(.54,.78,1.) * signal * (.56+.44*scan) * vignette;
}
