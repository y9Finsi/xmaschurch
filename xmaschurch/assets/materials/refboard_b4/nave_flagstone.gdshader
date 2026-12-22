shader_type spatial;

uniform sampler2D color_map : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief_map : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm_map : repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 world;
varying vec3 face;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 stone = texture(color_map, UV).rgb;
	vec3 arm = texture(orm_map, UV).rgb;
	// Fine footsteps have honed only the exposed line beside the central
	// runner and below the aisle gate. Do not lower roughness on stairs,
	// walls or recessed mortar. Authentic AO identifies the joints.
	float central = 1.0 - smoothstep(.98, 1.53, abs(world.x));
	float edges = smoothstep(.53, .83, abs(world.x)) * central;
	float nave = smoothstep(-10.6,-9.8,world.z) * (1.0 - smoothstep(10.5,11.9,world.z));
	float worn = edges * nave * smoothstep(.78,.97,arm.r)
		* smoothstep(.74,.97,face.y) * (1.0 - smoothstep(.09,.26,abs(world.y)));
	float dry = clamp(.15 + arm.g * .79, .63, .97);
	ALBEDO = stone * (1.0 - worn * .075);
	NORMAL_MAP = texture(relief_map, UV).rgb;
	NORMAL_MAP_DEPTH = mix(.31,.19,worn);
	ROUGHNESS = mix(dry, max(.38, dry * .59), worn);
	SPECULAR = mix(.34,.49,worn);
	AO = mix(1.0,arm.r,.64);
	AO_LIGHT_AFFECT = .26;
}
