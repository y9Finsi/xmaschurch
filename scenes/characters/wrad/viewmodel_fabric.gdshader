shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

// XYZ comes from the unmodified skinned mesh; the color channels are a
// wrist-relative sleeve mask, rib and seam, not baked scene lighting.
uniform sampler2D skin_texture : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
uniform vec3 coat : source_color = vec3(.267, .252, .271);
instance uniform float world_gray : hint_range(0., 1.) = 0.;
instance uniform float skin_soil : hint_range(0., 1.) = 0.;
instance uniform float skin_wetness : hint_range(0., 1.) = 0.;

float perceptual_gray(vec3 c) {
	return dot(c, vec3(.2126, .7152, .0722));
}

void fragment() {
	vec3 skin = texture(skin_texture, UV).rgb;
	skin = mix(vec3(perceptual_gray(skin)), skin, .79) * vec3(.78, .76, .74);
	float sleeve = smoothstep(.20, .80, COLOR.r);
	float cuff = COLOR.g * sleeve;
	vec2 cell = UV * vec2(120., 80.);
	float filter_strength = 1. - smoothstep(.24, .72, max(length(dFdx(cell)), length(dFdy(cell))));
	vec2 w = sin(cell * 6.2831853);
	float weave = w.x * w.y * filter_strength;
	float grain = .5 + .5 * weave;
	float smudge = smoothstep(.10, .49, COLOR.g) * (.60 + .39 * grain);
	float dirt = skin_soil * clamp(smudge + COLOR.b * (.18 + .34 * grain) + .07 * grain, 0., .92);
	skin = mix(skin, vec3(.017, .013, .010), dirt);
	skin *= 1. - .05 * skin_wetness;
	vec3 cloth = coat * (1. + weave * .065 - cuff * .19 + COLOR.b * .065);
	vec3 pigment = mix(skin, cloth, sleeve);
	ALBEDO = mix(pigment, vec3(perceptual_gray(pigment)), world_gray);
	ROUGHNESS = mix(mix(.58, .28, skin_wetness), .91, sleeve);
	SPECULAR = mix(mix(.25, .41, skin_wetness), .13, sleeve);
	NORMAL_MAP = vec3(vec2(w.x, w.y) * .034 * sleeve * filter_strength + .5, 1.);
	NORMAL_MAP_DEPTH = 1.44;
}

// Use the same local lights and depth as the world, but do not allow a
// colored source to re-tint this hand in the achromatic final composition.
void light() {
	vec3 emitted = mix(LIGHT_COLOR, vec3(perceptual_gray(LIGHT_COLOR)), world_gray);
	float ndl = max(dot(NORMAL, LIGHT), 0.);
	float over_half = max(dot(NORMAL, normalize(LIGHT + VIEW)), 0.);
	DIFFUSE_LIGHT += emitted * ATTENUATION * (ndl / PI);
	SPECULAR_LIGHT += emitted * ATTENUATION * pow(over_half, mix(55., 14., ROUGHNESS)) * SPECULAR_AMOUNT * .095 * ndl;
}
