shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled, blend_mix;

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 trail_direction = vec3(-1.0, 0.0, -1.0);
uniform float opening : hint_range(0.0, 1.0) = 0.0;
uniform bool clearing_banks = false;
global uniform float xmas_fog_multiplier;

// Shallow world-space volumes beyond the tree, not a fog plate.
// Integrate their tapered density only along the visible part of the ray.
float bank_depth(vec3 eye, vec3 ray, float scene_depth, vec3 center, vec3 radii) {
	vec3 p = (eye - center) / radii;
	vec3 d = ray / radii;
	float a = dot(d,d);
	float b = dot(p,d);
	float c = dot(p,p) - 1.0;
	float disc = b * b - a * c;
	if (disc <= 0.0) return 0.0;
	float rad = sqrt(disc);
	float near_d = max((-b-rad) / a, 0.0);
	float far_d = min((-b+rad) / a, scene_depth);
	if (far_d <= near_d) return 0.0;
	float dist = far_d - near_d;
	vec3 s0 = p + d * (near_d + dist * .211325);
	vec3 s1 = p + d * (near_d + dist * .788675);
	float f0 = max(0.0, 1.0 - dot(s0,s0));
	float f1 = max(0.0, 1.0 - dot(s1,s1));
	return dist * .5 * (f0*f0 + f1*f1);
}

void vertex() {
	// Full viewport quad; the depth buffer still belongs to the world.
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(depth_tex, SCREEN_UV).x;
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ndc.z = depth * 2.0 - 1.0;
#endif
	vec4 view = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	float distance_m = min(length(view.xyz) / max(view.w, .00001), 130.0);
	vec3 ray = normalize((INV_VIEW_MATRIX * vec4(view.xyz, 0.0)).xyz);
	vec3 horizontal = normalize(vec3(ray.x, 0.0, ray.z) + vec3(.00001,0.0,0.0));
	float forward_sector = smoothstep(.73, .965, dot(horizontal, trail_direction));
	// Leave the horizon and the sides hazy. Only the snow and trees in
	// the direction of the turn gain contrast, not an opening in the sky.
	float ground_sector = 1.0 - smoothstep(.035, .27, ray.y);
	float relief = forward_sector * ground_sector * opening;
	// The coldest, densest layer stays ankle-high: crowns should read as
	// dark foliage against night, not flattened into a bright grey card.
	float sample_height = CAMERA_POSITION_WORLD.y + ray.y * min(distance_m, 18.0);
	float high_air = smoothstep(1.25, 6.2, sample_height);
	float distance_fog = max(distance_m - 3.4, 0.0);
	float density = mix(mix(.073, .024, high_air), .011, relief);
	float yard_weight = smoothstep(-8.5, 11.2, CAMERA_POSITION_WORLD.z);
	float low_layer = (1.0 - exp(-distance_fog * density)) * mix(.74, .49, high_air);
	// Preserve a little extra far-field haze over the ground to hide the
	// outer edge without brightening the near trees.
	float horizon_veil = smoothstep(24.0, 65.0, distance_m) * (1.0 - high_air) * .19;
	vec3 cold_air = mix(vec3(.020, .030, .051), vec3(.015, .023, .041), high_air);
	float approach_alpha = (low_layer + (1.0 - low_layer) * horizon_veil) * yard_weight;
	float clearing_alpha = 0.0;
	vec3 bank_tint = vec3(.069, .089, .113);
	if (clearing_banks && CAMERA_POSITION_WORLD.z < 7.0 && distance_m > 4.0) {
		// Nearest edge is behind the playable stump; the second low bank
		// recedes through gaps in the far silhouettes, not over the bark.
		float low_right = bank_depth(CAMERA_POSITION_WORLD, ray, distance_m, vec3(3.74,.42,-16.96), vec3(3.42,.61,2.78));
		float deep_left = bank_depth(CAMERA_POSITION_WORLD, ray, distance_m, vec3(-3.40,.75,-22.80), vec3(7.80,1.02,5.25));
		clearing_alpha = 1.0 - exp(-(low_right * .160 + deep_left * .102));
	}
	// Snow squall at the supermarket. Preserve upper storeys and the exit.
	float squall = smoothstep(10.,25.,CAMERA_POSITION_WORLD.z) * (1.-.93*relief);
	float drift = sin(ray.x*5.+ray.z*9.+TIME*.19)*.006;
	float optical = distance_fog * (mix(.128,.041,high_air)+drift);
	float whiteout = 1.-exp(-optical);
	approach_alpha = mix(approach_alpha,whiteout,squall);
	cold_air = mix(cold_air,mix(vec3(.068,.094,.139),vec3(.039,.060,.098),high_air),squall);
	float bank_alpha = clearing_alpha * (1.0-approach_alpha);
	float author_alpha = approach_alpha + bank_alpha;
	vec3 scatter = mix(cold_air, bank_tint, bank_alpha / max(author_alpha, .001));
	// The lamp and sky colour the objects; the foreground mist is near-neutral.
	// Keep the same optical depth and sector reveal.
	ALBEDO = mix(scatter, vec3(dot(scatter, vec3(.2126,.7152,.0722))), .56);
	ALPHA = xmas_fog_multiplier > 1.0
		? 1.0 - pow(1.0 - clamp(author_alpha, 0.0, 1.0), xmas_fog_multiplier)
		: author_alpha;
}
