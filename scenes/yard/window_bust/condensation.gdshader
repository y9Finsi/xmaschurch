shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform sampler2D contacts : source_color, filter_linear_mipmap;
uniform bool breath = false;
uniform float age : hint_range(0.0, 1.0) = 0.0;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(21.6, 83.4))) * 43204.126);
}

float flecks(vec2 p) {
	vec2 ip = floor(p);
	vec2 fq = fract(p);
	fq = fq * fq * (3.0 - 2.0 * fq);
	return mix(mix(hash21(ip), hash21(ip + vec2(1,0)), fq.x),
		mix(hash21(ip + vec2(0,1)), hash21(ip + vec2(1,1)), fq.x), fq.y);
}

void fragment() {
	if (breath) {
		vec2 p = UV - vec2(0.47 + age * 0.14, 0.50 - age * 0.14);
		vec2 width = mix(vec2(5.9, 7.0), vec2(3.0, 4.2), age);
		float lobe = exp(-dot(p * width, p * width) * 2.6);
		float filament = flecks(UV * vec2(10.0, 13.0) - vec2(age * 2.0, age * 3.0));
		float edge = smoothstep(0.0, 0.17, min(min(UV.x, 1.0 - UV.x), min(UV.y, 1.0 - UV.y)));
		ALBEDO = vec3(0.22, 0.29, 0.35);
		ALPHA = lobe * filament * edge * intensity;
	} else {
		vec4 mark = texture(contacts, UV);
		float grazing = 1.0 - abs(dot(normalize(NORMAL), normalize(VIEW)));
		ALBEDO = mark.rgb * (0.48 + 0.37 * grazing);
		ALPHA = mark.a * intensity;
	}
}
