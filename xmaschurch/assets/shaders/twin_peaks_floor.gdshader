shader_type spatial;
render_mode diffuse_burley;

uniform vec4 ink : source_color = vec4(0.12, 0.105, 0.12, 1.0);
uniform vec4 chalk : source_color = vec4(0.64, 0.596, 0.549, 1.0);
uniform sampler2D ceramic : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D ceramic_relief : hint_normal, repeat_enable, filter_linear_mipmap;

varying vec3 world_at;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash21(i), hash21(i+vec2(1.0,0.0)),f.x),
		mix(hash21(i+vec2(0.0,1.0)), hash21(i+vec2(1.0,1.0)),f.x), f.y);
}

void vertex() {
	world_at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_at.xz * vec2(.75,.84);
	// Slight unease in the pattern, not physical motion under the player's feet.
	p.y += sin(TIME * .78 + world_at.x * .54) * .049;
	float zig = abs(fract(p.x) - .5) * 2.0;
	float stripe = p.y + zig * .5;
	float dist = (abs(fract(stripe + .25) - .5) - .25) * 2.0;
	// Anti-alias before the distant diagonal stripes compress below a pixel.
	float aa = clamp(max(fwidth(p.x), fwidth(p.y)) * 1.1, .006, .44);
	float band = smoothstep(-aa, aa, dist);
	float coarse = noise2(world_at.xz * .89) - .5;
	float mottling = noise2(world_at.xz * 8.4) - .5;
	float detail = 1.0 - smoothstep(.25,.72,fwidth(p.x) * 42.0 + fwidth(p.y) * 42.0);
	float fleck = hash21(floor(world_at.xz * 32.0)) - .5;
	float perimeter = 1.0 - .32 * smoothstep(3.8, 5.68, abs(world_at.x))
			- .21 * smoothstep(5.85, 7.96, abs(world_at.z));
	float junction = 1.0 - .045 * (1.0 - smoothstep(.008, .039 + aa, abs(dist)));
	// Veins and shallow local joins in the finish, separate from the slow
	// hallucination in the printed zigzag. The seams stay on the real floor.
	vec2 tile = world_at.xz * vec2(1.18,1.26);
	vec2 split = abs(fract(tile + .5) - .5);
	float tile_edge = min(split.x,split.y);
	float tile_aa = clamp(max(fwidth(tile.x),fwidth(tile.y))*.75,.002,.058);
	float grout = 1.0 - smoothstep(.009 - tile_aa,.014 + tile_aa,tile_edge);
	float rubbed = noise2(world_at.xz * vec2(2.7,4.2)) - .5;
	ALBEDO = mix(ink.rgb, chalk.rgb, band) * perimeter * junction
		* (1.0 + .20 * coarse + .11 * mottling + .073 * detail * fleck + .14 * rubbed
		- .11 * grout);
	ROUGHNESS = clamp(mix(.86, .92, band) + .05 * mottling + grout*.09,.82,.99);
	SPECULAR = .16;
	vec3 n = normalize(NORMAL);
	vec3 dx = dFdx(VERTEX);
	vec3 dy = dFdy(VERTEX);
	float depth_m = (rubbed * .0018 - grout * .0011);
	vec3 tangent_x = cross(dy,n);
	vec3 tangent_y = cross(n,dx);
	float denom = dot(dx,tangent_x);
	vec3 gradient = (dFdx(depth_m)*tangent_x + dFdy(depth_m)*tangent_y)
		* (sign(denom) / max(abs(denom),.000002));
	NORMAL = normalize(n - gradient * min(1.0,.11/max(.0001,length(gradient))));
	float close_tile = 1.0 - smoothstep(5.5, 11.0, length(VERTEX));
	if (close_tile > .001) {
		// Per-tile displacement is fixed in world-space while the printed
		// zigzag still shifts. No chart of seams is baked into the image.
		vec2 tile_uv = tile + vec2(.15,.31) * hash21(floor(tile));
		vec4 finish = texture(ceramic, tile_uv);
		float patina = smoothstep(.41,.72,finish.a);
		ALBEDO *= 1.0 + (patina-.52) * .085 * close_tile * (1.0-grout);
		ROUGHNESS = mix(ROUGHNESS, clamp(.70 + finish.a*.26 + grout*.08,.76,.98), close_tile*.82);
		AO = 1.0 - .19*grout*close_tile;
		vec2 detail_slope = texture(ceramic_relief,tile_uv).rg*2.0-1.0;
		vec3 micro = (VIEW_MATRIX*vec4(detail_slope.x,0.0,-detail_slope.y,0.0)).xyz;
		NORMAL = normalize(NORMAL + (micro-n*dot(n,micro)) * (.19 * close_tile * (1.0-grout)));
	}
}
