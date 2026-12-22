shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, diffuse_burley, specular_schlick_ggx;

varying vec2 local_p;

void vertex() {
	local_p = VERTEX.xy;
}

void fragment() {
	vec2 p = local_p;
	// The near joinery supplies the timber cross. Small diagonal lead
	// diamonds remain in the pane itself; no narrative image in the glass.
	vec2 grid = vec2(p.x + p.y, p.y - p.x) * 1.3;
	vec2 tiles = floor(grid);
	float seed = fract(sin(dot(tiles, vec2(13.72, 37.21))) * 923.62);
	float bar = min(abs(fract(grid.x) - .5), abs(fract(grid.y) - .5));
	float aa = clamp(length(fwidth(p)) * 1.5, .002, .055);
	float clear = smoothstep(.015 - aa, .015 + aa, bar);
	float facing = abs(dot(normalize(VIEW), normalize(NORMAL)));
	vec3 glass = mix(vec3(.16,.27,.31),vec3(.32,.39,.40), seed * .67);
	ALBEDO = mix(vec3(.028,.033,.038), glass, clear);
	EMISSION = glass * .09 * clear;
	ALPHA = IN_SHADOW_PASS ? 1.0 - clear : mix(.91, mix(.37, .145, smoothstep(.1,.85,facing)), clear);
	ROUGHNESS = mix(.82, .22 + seed * .12, clear);
	SPECULAR = mix(.2,.46,clear);
}
