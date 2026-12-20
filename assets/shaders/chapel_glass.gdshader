shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, diffuse_burley, specular_schlick_ggx;

uniform vec4 tint : source_color = vec4(0.92, 0.96, 1.0, 1.0);
uniform float radiance = 1.8;
instance uniform float window_finish = 0.0;
uniform sampler2D window_actor_atlas : source_color, filter_nearest, repeat_disable;
instance uniform float window_actor = 0.0;
instance uniform vec2 window_actor_center = vec2(0.0);
varying vec3 local;

void vertex() {
	local = VERTEX;
}

// Distances in metres, with filtered edges on the lead came.
void fragment() {
	vec2 p = local.xy;
	bool rose = abs(NODE_POSITION_WORLD.y - 12.0) < 0.1 && NODE_POSITION_WORLD.z > 11.0;
	rose = rose || (abs(NODE_POSITION_WORLD.x) < 0.1 && NODE_POSITION_WORLD.z < -11.0 && NODE_POSITION_WORLD.y > 5.0);
	vec2 q = p - vec2(0.015, 2.84);
	float r = length(q);
	float a = atan(q.y, q.x);
	float aa = clamp(length(fwidth(p)), 0.001, 0.06);
	vec2 grid = vec2(p.x + p.y, p.y - p.x) * 2.25;
	vec2 d = abs(fract(grid) - 0.5);
	float joint = (0.5 - max(d.x, d.y)) * 0.31;
	vec2 tile = floor(grid);
	float seed = fract(sin(dot(tile,vec2(13.72,37.21))) * 923.62);
	vec3 cobalt = vec3(0.068,0.108,0.245);
	vec3 amber = vec3(0.60,0.33,0.135);
	vec3 ruby = vec3(0.36,0.077,0.087);
	vec3 glass = mix(cobalt,vec3(0.10,0.285,0.35),seed * seed);
	float band = abs(fract(p.x) - 0.5);
	float ornament = abs(fract(p.y * 0.68) - 0.5) + band;
	if (rose) {
		float petal = abs(cos(6.0*a));
		float scallop = abs(r - 0.67 - 0.82 * petal);
		float spoke = abs(sin(12.0*a))*r/12.0;
		joint = min(min(scallop,spoke),abs(fract(r*2.5 + 0.12)-0.5)*0.4);
		glass = mix(cobalt, vec3(0.12,0.33,0.385), petal*0.8);
		if (r < 0.67 + 0.82 * petal) { glass = ruby; }
		if (scallop < 0.075 || abs(r-1.78) < 0.085 || r < 0.35) { glass = amber; }
	} else if (window_finish == 1.0 || window_finish == 3.0) {
		vec2 grid_side = vec2(p.x + p.y, p.y - p.x) * 1.30;
		vec2 side_dist = abs(fract(grid_side) - 0.5);
		joint = (0.5 - max(side_dist.x, side_dist.y)) * 0.54;
		glass = mix(vec3(0.085, 0.19, 0.27), vec3(0.18, 0.33, 0.34), 0.35 + seed * 0.65);
		if (abs(p.x) > 0.51 && abs(p.x) < 0.66) { glass = vec3(0.47, 0.25, 0.12); }
		if (window_finish == 3.0 && p.y > 2.46 && p.y < 2.96 && p.x > 0.04 && p.x < 0.39) {
			glass = vec3(0.42, 0.53, 0.53);
			joint = min(joint, min(min(p.y - 2.46, 2.96 - p.y), min(p.x - 0.04, 0.39 - p.x)));
		}
	} else {
		if (ornament < 0.33) { glass = ruby; }
		if (abs(ornament - 0.33) < 0.052 || ornament < 0.105 || band > 0.456) { glass = amber; }
		joint = min(joint,abs(ornament - 0.39)*0.76);
	}
	float lead = smoothstep(0.009-aa*0.35,0.016+aa*0.48,joint);
	float grain = sin(dot(p,vec2(63.0,104.0))) * sin(dot(p,vec2(72.0,-43.0)));
	float actor_density = 0.0;
	if (window_actor > 0.0) {
		// Project the head crop onto the glass. Keep its lead lines and cold color.
		vec2 at = (p - window_actor_center) / vec2(0.80, -0.66) + 0.5;
		if (all(greaterThanEqual(at, vec2(0.0))) && all(lessThanEqual(at, vec2(1.0)))) {
			vec2 uv = (vec2(119.0, 0.0) + at * vec2(225.0, 187.0)) / vec2(461.0, 1024.0);
			vec4 actor = texture(window_actor_atlas, uv);
			float eye_and_face = smoothstep(0.06, 0.77, dot(actor.rgb, vec3(0.23, 0.65, 0.12)));
			float opacity = actor.a * window_actor;
			actor_density = opacity;
			glass = mix(glass, mix(glass * 0.10, vec3(0.28, 0.30, 0.35), eye_and_face * 0.74), opacity);
		}
	}
	glass *= (0.83 + 0.27*seed + 0.055*grain) * lead;
	vec3 lit = mix(glass,vec3(dot(glass,vec3(0.6,0.8,0.4)),0.08,0.04),smoothstep(.48,.96,1.0-tint.g));
	ALBEDO = mix(vec3(0.019),glass * 0.38,lead);
	float brightness = (window_finish == 1.0 || window_finish == 3.0) ? 0.52 : (window_finish == 2.0 ? 0.97 : 0.86);
	EMISSION = lit * mix(0.54,1.63,seed) * tint.rgb * radiance * lead * brightness;
	// Real geometry is visible through the panes. At a grazing angle the
	// thicker optical path hides more of the view. Only the face crop
	// becomes less transparent during the story beat, not the whole pane.
	float glass_gate = smoothstep(0.16, 0.95, lead);
	float view_angle = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float clear_fraction = mix(0.35, 0.46, seed) * mix(0.52, 1.0, smoothstep(0.04, 0.72, view_angle));
	clear_fraction *= mix(1.0, 0.73, smoothstep(0.16, 0.86, tint.r - tint.g));
	clear_fraction *= mix(1.0, 0.24, actor_density);
	// Lead casts a shadow; the panes transmit rather than blocking the window.
	ALPHA = IN_SHADOW_PASS ? (1.0 - glass_gate) : (1.0 - glass_gate * clear_fraction);
	ROUGHNESS = mix(0.82, mix(0.30, 0.43, seed), glass_gate);
	SPECULAR = mix(0.21, 0.34, glass_gate);
}
