shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded, depth_draw_never, shadows_disabled;
void fragment() {
	vec2 d = UV * 2.0 - vec2(1.0);
	float patch = 1.0 - smoothstep(.06, .99, dot(d,d));
	ALBEDO = vec3(.026,.018,.031);
	ALPHA = patch * patch * .36;
}
