shader_type spatial;

uniform sampler2D front_atlas : source_color, filter_nearest_mipmap, repeat_disable;
uniform sampler2D paint_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D paint_roughness : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform vec4 stain : source_color = vec4(1.);

void fragment() {
	// Keep the Punga front and its exact authored atlas registration; only
	// the micro-surface changes. The second UV spans one 91x60 cm panel.
	vec2 atlas_uv = vec2(.219,.003) + UV * vec2(.776,.554);
	vec2 grain_uv = UV * vec2(1.42,.91) + vec2(.31,.12);
	ALBEDO = texture(front_atlas,atlas_uv).rgb * stain.rgb;
	ROUGHNESS = clamp(.77 + .24 * texture(paint_roughness,grain_uv).r,.77,.94);
	SPECULAR = .31;
	NORMAL_MAP = texture(paint_normal,grain_uv).rgb;
	NORMAL_MAP_DEPTH = .19 * (1.-smoothstep(3.5,6.,length(VERTEX)));
}
