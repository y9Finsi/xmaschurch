shader_type spatial;

// Preserve the pack's authored UVs. Architectural deposits live in world
// metres, so adjoining modular units share the same low-frequency variation.
uniform sampler2D diffuse_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D orm : filter_linear_mipmap, repeat_enable;
uniform bool slate = false;
uniform float relief_strength : hint_range(0.0, 1.0) = 0.35;
varying vec3 point;
varying vec3 face;

float grain(vec2 cell) {
	return fract(sin(dot(cell, vec2(127.1, 311.7))) * 43758.5453);
}

float spread(vec2 position) {
	vec2 cell = floor(position);
	vec2 local = fract(position);
	vec2 blend = local * local * (3.0 - 2.0 * local);
	return mix(mix(grain(cell), grain(cell + vec2(1.0, 0.0)), blend.x),
		mix(grain(cell + vec2(0.0, 1.0)), grain(cell + vec2(1.0)), blend.x), blend.y);
}

void vertex() {
	point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	face = MODEL_NORMAL_MATRIX * NORMAL;
}

void fragment() {
	vec3 tex = texture(diffuse_map, UV).rgb;
	vec3 packed = texture(orm, UV).rgb;
	vec3 world_normal = normalize(face);
	float luma = dot(tex, vec3(0.27, 0.61, 0.12));
	float snow = 0.0;
	float damp = 0.0;
	vec3 surface_color;
	if (slate) {
		// Diffuse slate, not blue albedo or a painted lighting strip.
		// Fine dust accumulates at joints and the leeward shoulder; steeper
		// faces and exposed seams keep the original slate visible.
		vec2 roof = vec2(point.x + point.z * 0.38, point.z - point.x * 0.16);
		float shelter = .78 * spread(roof * vec2(.42, .29)) + .22 * spread(roof * vec2(1.3, .83));
		float slope = smoothstep(0.45, 0.78, world_normal.y);
		float seam = 1.0 - packed.r;
		snow = smoothstep(0.49, 0.79, shelter + seam * .24) * slope * 0.64;
		surface_color = mix(tex, vec3(luma), .22) * (.66 + .14 * shelter);
	} else {
		vec2 surface_position = vec2(point.x + point.z * 0.81, point.y + point.z * 0.12);
		float weather = spread(surface_position * 0.64);
		float tide = 0.32 + 0.43 * spread(vec2(surface_position.x * 0.48, 3.3));
		// Narrow capillary band. Never put a continuous coat across all
		// facades: patch shape is world-space and vanishes above splash height.
		float pores = spread(surface_position * vec2(1.97, 2.71));
		damp = (1.0 - smoothstep(0.03, tide, point.y)) * (1.0 - abs(world_normal.y))
			* mix(0.26, 0.95, smoothstep(0.18, 0.80, pores));
		// The exposed joints/pores are less reflective than rounded stone.
		// No constant fill/emission baked into the facade.
		float joints = 1.0 - smoothstep(.46, .84, packed.r);
		surface_color = mix(tex, vec3(luma), 0.34);
		surface_color *= (0.88 + weather * 0.105) * (1.0 - damp * 0.24) * (1.0 - joints * .08);
	}
	ALBEDO = mix(surface_color, vec3(0.56, 0.57, 0.578), snow);
	NORMAL_MAP = texture(relief, UV).rgb;
	NORMAL_MAP_DEPTH = mix(relief_strength, 0.13, snow);
	AO = mix(1.0, packed.r, 0.72);
	// Occlude the ambient fill, not a local lantern directly illuminating the stone.
	AO_LIGHT_AFFECT = 0.10;
	// Direct and probe highlights remain dielectric. Use scanned G channel,
	// not a global high gloss, so the damp stone still reads as porous.
	float dry_roughness = clamp(0.19 + packed.g * 0.79, 0.73, 0.97);
	if (slate) {
		ROUGHNESS = mix(clamp(0.19 + packed.g * 0.78, 0.68, 0.96), 0.96, snow);
		SPECULAR = mix(0.32, 0.24, snow);
	} else {
		ROUGHNESS = mix(dry_roughness, 0.59, damp * 0.64 * smoothstep(.65,.95,packed.r));
		SPECULAR = mix(0.27, 0.37, damp);
	}
	METALLIC = 0.0;
}
