shader_type spatial;

varying vec3 yard_location;

void vertex() {
	yard_location = VERTEX;
}

float stone_hash(vec3 p) {
	return fract(sin(dot(p, vec3(17.81, 41.73, 4.17))) * 6821.431);
}

void fragment() {
	// A broad fleck pattern, not the modular church wall texture laid over a carved stone.
	float broad = stone_hash(floor(yard_location * 13.0));
	float small = stone_hash(floor(yard_location * 52.0));
	float oxide = smoothstep(.60, .84, stone_hash(floor(vec3(yard_location.xz * 6.6, 1.0))));
	float stain = (1.0 - smoothstep(.06, .36, yard_location.y + .20)) * oxide;
	ALBEDO = COLOR.rgb * (.91 + .12 * broad + .050 * small - .13 * stain);
	ROUGHNESS = .89 + .053 * broad;
	SPECULAR = .19;
}
