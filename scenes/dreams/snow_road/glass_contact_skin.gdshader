shader_type spatial;
render_mode cull_back, ambient_light_disabled, specular_disabled;

// Original hand atlas only. The old skinned forearm is masked under a real
// cloth cuff; it must not blend or ghost through the new garment.
uniform sampler2D skin_texture : source_color, repeat_disable, filter_linear_mipmap_anisotropic;
instance uniform float world_gray : hint_range(0., 1.) = 1.;

float value_of(vec3 rgb) {
	return dot(rgb, vec3(.2126,.7152,.0722));
}

void fragment() {
	// Hide the cut just behind the folded cuff lip, not through the seam.
	if (COLOR.a > .084) { discard; }
	vec3 original = texture(skin_texture,UV).rgb;
	float print_luma = pow(max(.002,value_of(original)),.87);
	float grain = fract(sin(dot(floor(UV*512.0),vec2(12.9898,78.233))) * 43758.5453)-.5;
	float detail = 1.0-smoothstep(.38,1.20,length(fwidth(UV*150.0)));
	float value = .067+.255*print_luma + grain*.007*detail;
	vec3 skin = mix(vec3(value),original*.39,.21);
	ALBEDO = mix(skin,vec3(value_of(skin)),world_gray);
	EMISSION = ALBEDO*.237;
	ROUGHNESS = .79;
	SPECULAR = 0.0;
}

void light() {
	float luminance = value_of(LIGHT_COLOR);
	float face = max(dot(NORMAL,LIGHT),0.0);
	// Prevent a centimeter-scale glass key from clipping the whole hand.
	// Matte skin, not theatrical chrome; scene sources still give a gradient.
	DIFFUSE_LIGHT += vec3(min(.67,luminance*ATTENUATION)*face*.84);
}
