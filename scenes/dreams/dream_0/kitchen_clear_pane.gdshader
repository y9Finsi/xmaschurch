shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// This is a single-depth, transparent view of actual architecture behind two
// original window bays, not an image-card projection nor an emission colour.
varying vec2 pane_m;
void vertex() {
	pane_m = VERTEX.zy;
}

void fragment() {
	vec2 rim = vec2(0.925, 0.725) - abs(pane_m);
	float glazing_edge = 1.0 - smoothstep(0.008, 0.080, min(rim.x, rim.y));
	float lower = 1.0 - smoothstep(0.020, 0.23, pane_m.y + 0.725);
	float view_angle = clamp(abs(dot(normalize(NORMAL), normalize(VIEW))), 0.0, 1.0);
	float fresnel = 0.043 + (1.0 - 0.043) * pow(1.0 - view_angle, 5.0);
	float old_haze = glazing_edge * (0.67 + 0.33 * lower);
	ALBEDO = mix(vec3(0.099, 0.123, 0.147), vec3(0.16, 0.19, 0.205), old_haze);
	METALLIC = 0.0;
	// The old lamp is genuinely in front of this window, but direct
	// spec is constrained so a single point source cannot mask the view.
	ROUGHNESS = mix(0.33, 0.51, old_haze);
	SPECULAR = 0.19;
	ALPHA = min(0.54, 0.082 + 0.30 * fresnel + 0.15 * old_haze);
}
