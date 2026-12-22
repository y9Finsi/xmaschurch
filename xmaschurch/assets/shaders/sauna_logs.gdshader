shader_type spatial;

uniform float log_rows = 9.0;
uniform vec3 log_dark : source_color = vec3(0.16, 0.09, 0.05);
uniform vec3 log_light : source_color = vec3(0.38, 0.22, 0.11);

float hash(float n) { return fract(sin(n) * 43758.5453); }

void fragment() {
	float py = UV.y * log_rows;
	float id = floor(py);
	float fy = fract(py);
	// Выпуклое бревно: тень снизу и сверху на шве
	float curve = sin(fy * 3.1415926);
	float seam = smoothstep(0.0, 0.08, fy) * smoothstep(1.0, 0.92, fy);
	float grain = sin(UV.x * 26.0 + hash(id) * 15.0) * 0.18 + 0.82;
	vec3 col = mix(log_dark, log_light, curve * grain);
	col *= mix(0.28, 1.0, seam);
	ALBEDO = col;
	ROUGHNESS = 0.82;
}
