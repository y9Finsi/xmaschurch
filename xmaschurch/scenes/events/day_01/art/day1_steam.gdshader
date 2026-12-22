shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform float wisp_phase = 0.;
uniform float wisp_strength : hint_range(0., 1.) = .4;
uniform vec4 steam_tint : source_color = vec4(.87, .84, .77, 1.);

void vertex() {
	vec3 size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), 1.);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
		vec4(INV_VIEW_MATRIX[0].xyz * size.x, 0.),
		vec4(INV_VIEW_MATRIX[1].xyz * size.y, 0.),
		vec4(INV_VIEW_MATRIX[2].xyz, 0.),
		MODEL_MATRIX[3]
	);
}
void fragment() {
	float drift = sin(UV.y * 5. + TIME * .58 + wisp_phase) * .14;
	float bend = abs(UV.x - .5 + drift);
	float width = mix(.22, .43, UV.y) + .035 * sin(UV.y * 14. - TIME * 2.4);
	float plume = 1. - smoothstep(.01, width, bend);
	float next_wisp = .63 + .37 * sin(UV.y * 11. + TIME * 1.8 + wisp_phase);
	float taper = smoothstep(.0, .26, 1. - UV.y) * smoothstep(.0, .42, UV.y);
	ALBEDO = steam_tint.rgb;
	ALPHA = clamp(plume * taper * next_wisp * wisp_strength, 0., .4);
}
