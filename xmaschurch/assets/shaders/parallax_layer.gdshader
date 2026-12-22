shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 fog_color : source_color = vec4(0.12, 0.16, 0.25, 1.0);
uniform float fog_amount : hint_range(0.0, 1.0, 0.01) = 0.30;
uniform float edge_fade_x : hint_range(0.0, 0.49, 0.01) = 0.0;
uniform float edge_fade_bottom : hint_range(0.0, 0.49, 0.01) = 0.0;
uniform float alpha_scale : hint_range(0.0, 1.0, 0.01) = 1.0;

void fragment() {
	vec4 tex = texture(albedo_tex, UV);

	float fade_left = edge_fade_x > 0.001 ? smoothstep(0.0, edge_fade_x, UV.x) : 1.0;
	float fade_right = edge_fade_x > 0.001 ? smoothstep(0.0, edge_fade_x, 1.0 - UV.x) : 1.0;
	float fade_bottom = edge_fade_bottom > 0.001 ? smoothstep(0.0, edge_fade_bottom, 1.0 - UV.y) : 1.0;
	float mask = fade_left * fade_right * fade_bottom;

	vec3 col = mix(tex.rgb, fog_color.rgb, fog_amount);
	ALBEDO = col;
	ALPHA = tex.a * mask * alpha_scale;
}
