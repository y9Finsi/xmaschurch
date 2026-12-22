shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Keep the imported star's glTF maps and its red resin. This local mask
// only cuts the part of its thickness occupied by the real door passage.
uniform mat4 piece_to_gate;
uniform vec4 pigment : source_color = vec4(1.);
uniform vec4 emissive_tint : source_color = vec4(0.,0.,0.,1.);
uniform float emissive_gain = 0.;
uniform float metallic_value = .42;
uniform float roughness_value = .32;
uniform float specular_value = .5;
uniform sampler2D albedo_map : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D orm_map : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D bump_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float bump_scale = 0.;
varying vec3 aperture;
varying flat vec3 gate_eye;

void vertex() {
	aperture = (piece_to_gate * vec4(VERTEX,1.)).xyz;
	gate_eye = (piece_to_gate * inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD,1.)).xyz;
}

void fragment() {
	if (gate_eye.z >= -.42 && abs(aperture.x) < 1.018 && aperture.y > .025 && aperture.y < 3.260) {
		// From an oblique angle only cut rays that pass inside the front
		// jamb, so the hole never shows up beside the freestanding frame.
		if (gate_eye.z <= .0351) { discard; }
		float t = (gate_eye.z-.035) / (gate_eye.z-aperture.z);
		vec2 mouth = mix(gate_eye.xy, aperture.xy, t);
		if (abs(mouth.x) <= 1.0141 && mouth.y >= .0299 && mouth.y <= 3.2551) { discard; }
	}
	vec3 orm = texture(orm_map,UV).rgb;
	ALBEDO = texture(albedo_map,UV).rgb * pigment.rgb;
	ROUGHNESS = orm.g * roughness_value;
	METALLIC = orm.b * metallic_value;
	SPECULAR = specular_value;
	AO = orm.r;
	NORMAL_MAP = texture(bump_map,UV).rgb;
	NORMAL_MAP_DEPTH = bump_scale;
	EMISSION = emissive_tint.rgb * emissive_gain;
}