shader_type spatial;

uniform sampler2D snow_grain : source_color, filter_nearest_mipmap, repeat_enable;
uniform sampler2D relief_map : hint_normal, filter_nearest_mipmap, repeat_enable;
varying flat vec3 patch_x_view;
varying flat vec3 patch_z_view;
varying vec2 local_patch;
varying float top_face;

void vertex() {
	// Original 1.40 × 0.68 m slush patch at the foot of the steps.
	local_patch = VERTEX.xz / vec2(0.70, 0.34);
	top_face = NORMAL.y;
	patch_x_view = normalize(MODELVIEW_MATRIX[0].xyz);
	patch_z_view = normalize(MODELVIEW_MATRIX[2].xyz);
}

void fragment() {
	vec2 patch_uv = local_patch * vec2(1.51, 0.74);
	vec4 wet_snow = texture(snow_grain, patch_uv);
	// Clip only the paint-like outline, not geometry or any collision.
	float edge = length(local_patch * vec2(0.94, 1.02));
	float shape = 0.94 + (wet_snow.a - 0.52) * 0.38;
	if (top_face < 0.5 || edge > shape) {
		discard;
	}
	float gravel = smoothstep(0.62, 0.98, edge);
	// Packed melt over grit immediately beneath the sill; the dusty fringe
	// keeps the original high roughness even at night.
	float melt = (1.0-gravel) * smoothstep(.47,.68,wet_snow.a);
	ALBEDO = mix(wet_snow.rgb * (1.0-melt*.19),wet_snow.rgb,gravel);
	ROUGHNESS = mix(max(.69,wet_snow.a),.43,melt*.74);
	SPECULAR = mix(.31,.45,melt);
	vec2 d = texture(relief_map, patch_uv).rg * 2.0 - 1.0;
	NORMAL = normalize(normalize(NORMAL) + 0.14 * (patch_x_view * d.x - patch_z_view * d.y));
}
