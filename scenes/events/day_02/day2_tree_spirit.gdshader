shader_type spatial;
render_mode unshaded, cull_disabled, depth_prepass_alpha;

uniform sampler2D portrait : source_color, filter_linear_mipmap, repeat_disable;
uniform float opacity : hint_range(0.0, 1.0) = 1.0;

void vertex() {
	// The branch runs below the pelvis. The knees come forward away from the
	// trunk, the boots hang back. No face from the source image is painted.
	float legs = clamp((UV.y - 0.46) / 0.54, 0.0, 1.0);
	float knees = sin(legs * 3.14159265);
	VERTEX.x += 0.23 * knees + 0.037 * legs + 0.006 * sin(TIME * 0.81) * (1.0 - legs);
	VERTEX.y += 0.088 * legs;
}
void fragment() {
	float ink = texture(portrait, UV).a;
	if (ink < 0.025) { discard; }
	vec2 px = max(fwidth(UV) * 0.86, vec2(1.2 / 461.0, 1.2 / 1024.0));
	float rim = clamp(ink - texture(portrait, UV - vec2(px.x, px.y * 0.62)).a, 0.0, 1.0);
	ALBEDO = mix(vec3(0.004, 0.005, 0.010), vec3(0.076, 0.107, 0.156), rim * 0.86);
	ALPHA = ink * opacity;
}
