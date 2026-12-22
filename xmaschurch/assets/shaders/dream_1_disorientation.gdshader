shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_texture : hint_screen_texture, repeat_disable, filter_linear;
uniform float phase = 0.0;
uniform float amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	// This canvas layer sits behind the HUD, so subtitles never bend or smear.
	vec2 pivot = vec2(.5,.51) + vec2(sin(phase*.97)*.020,cos(phase*.82)*.013)*amount;
	vec2 p = SCREEN_UV - pivot;
	float r = dot(p*vec2(1.06,.94), p);
	float edge = smoothstep(.027,.40,r);
	// Only the awakening beat gets a short peripheral swerve. Keep the
	// middle legible and the scene unblurred; no chromatic overlay.
	float swell = amount * (.108+.025*sin(phase*1.45)) * edge;
	float roll = amount * (.012+.045*edge) * sin(phase*1.20);
	mat2 rotation = mat2(vec2(cos(roll), sin(roll)), vec2(-sin(roll), cos(roll)));
	vec2 displaced = rotation * (p * (1.0 + r * swell - amount * .043));
	displaced += amount * vec2(sin(phase * 0.9) * 0.005, sin(phase * 1.38) * 0.004);
	vec2 inset = SCREEN_PIXEL_SIZE * 1.1;
	vec2 uv = clamp(displaced + pivot, inset, vec2(1.0) - inset);
	COLOR = vec4(texture(scene_texture, uv).rgb, 1.0);
}
