// One world-space optical profile. It is shared by opaque depth, the stained
// bottle, and its paper. Render order gives each sample exactly one air path.
global uniform float xmas_fog_multiplier;
global uniform bool xmas_low_render;
#ifdef SNOW_AIR_TEXTURE_PROFILE
// All paper figures share one tiny 14×2 float field from MemoryPassage, not
// twelve different mutable uniforms for every render instance.
uniform sampler2D snow_air_field : filter_nearest, repeat_disable;
vec4 snow_place(int index) { return texelFetch(snow_air_field, ivec2(index, 0), 0); }
vec4 snow_brush(int index) { return texelFetch(snow_air_field, ivec2(index, 1), 0); }
vec4 snow_controls() { return texelFetch(snow_air_field, ivec2(12, 0), 0); }
vec3 snow_goal() { return texelFetch(snow_air_field, ivec2(13, 0), 0).xyz; }
#else
uniform vec4 memory_places[12];
uniform vec4 memory_brushes[12];
uniform float grave_grade = 0.0;
uniform float finale : hint_range(0., 1.) = 0.0;
uniform float father_swell = 0.0;
uniform float father_clear = 0.0;
uniform vec3 father_goal = vec3(0.0);
vec4 snow_place(int index) { return memory_places[index]; }
vec4 snow_brush(int index) { return memory_brushes[index]; }
vec4 snow_controls() { return vec4(grave_grade, finale, father_swell, father_clear); }
vec3 snow_goal() { return father_goal; }
#endif

const float SNOW_AIR_NEAR_END = 11.4;
const float SNOW_NEAR_KNOTS[5] = float[5](1.45, 2.9, 5.05, 8.8, SNOW_AIR_NEAR_END);
const float SNOW_FAR_KNOTS[5] = float[5](18.5, 29.5, 47.5, 82.0, 178.0);
const float SNOW_NEAR_LOW[3] = float[3](2.9, 7.6, SNOW_AIR_NEAR_END);
const float SNOW_FAR_LOW[3] = float[3](29.5, 67.0, 178.0);

float snow_weather_hash(vec2 q) {
	vec3 p = fract(vec3(q.x, q.y, q.x) * 0.1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}

float snow_weather_field(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(snow_weather_hash(i), snow_weather_hash(i + vec2(1., 0.)), f.x),
		mix(snow_weather_hash(i + vec2(0., 1.)), snow_weather_hash(i + 1.0), f.x), f.y);
}

vec2 snow_air_density(vec3 w, float metres, bool read_near_strands, vec4 state, vec3 goal) {
	// Advect stations in world metres. A backwards look samples the same
	// moving air, not an overlay glued to a screen coordinate or view cone.
	vec2 a = w.xz - vec2(0.19, -0.11) * TIME;
	float broad = snow_weather_field(a * vec2(.061, .072) + vec2(w.y * .042));
	float deck = exp(-max(0.0, w.y - .40) * .33);
	float k = (.010 + .030 * deck) * (.73 + .51 * broad);
	float clearing = 0.0;
	float belt = 0.0;
	for (int j = 0; j < 12; j++) {
		vec4 center = snow_place(j);
		// The ellipsoid has no influence outside its longitudinal extent.
		// Reject exactly zero contributions before fetching the brush or
		// normalizing across all three axes. Rooms and padded slots are sparse.
		if (abs(w.z - center.z) >= center.w) { continue; }
		vec4 brush = snow_brush(j);
		vec3 q = (w - center.xyz) / vec3(brush.y, brush.z, center.w);
		float shell = 1.0 - smoothstep(.23, 1.0, dot(q, q));
		clearing = max(clearing, shell * brush.x);
		belt = max(belt, shell * (1.0 - brush.x));
	}
	if (read_near_strands) {
		// Lacy horizontal strands from 1.5 m, much denser at 3–9 m.
		// Large connected shapes first, no screen noise or clipping planes.
		vec2 film = vec2((a.x + .37 * a.y) * .233, (a.y - .17 * a.x) * .156);
		float fold = snow_weather_field(film + vec2(w.y * .67, -w.y * .21));
		float gaps = smoothstep(.23, .77, .59 * fold + .41 * broad);
		float height_at = .86 + 1.12 * broad;
		float d = (w.y - height_at) * .93;
		float strand = exp(-d * d) * (.22 + .78 * gaps);
		float range = smoothstep(1.45, 3.0, metres) * (1.0 - smoothstep(8.6, SNOW_AIR_NEAR_END, metres));
		k += range * (.021 + .114 * strand);
	}
	k = k * (1.0 - .69 * clearing) + .021 * belt;
	if (!read_near_strands) {
		// Separate distant silhouettes without whitening the nearby track,
		// clear memory pockets, or the staged glass/father handoff.
		float far_air = smoothstep(14.0, 45.0, metres) * smoothstep(-338.0, -316.0, w.z);
		k *= 1.0 + .16 * far_air * (1.0 - .85 * clearing);
	}
	// Local optical clearance at the bottle. Reversing the camera does not
	// clear the earlier road. The father's trail keeps its own soft pocket.
	float bottle = 1.0 - smoothstep(13.0, 32.0, distance(w.xz, vec2(0.0, -352.0)));
	k *= 1.0 - .61 * state.y * bottle;
	vec2 swing_offset = (w.xz - goal.xz) / vec2(5.5, 8.4);
	float open_trail = exp(-dot(swing_offset, swing_offset) * .62) * state.w;
	float gale = state.z * (1.0 - state.w * .86) * (1.0 - open_trail * .98) * bottle;
	k += gale * (.15 + .93 * deck) * smoothstep(1.0, 3.0, metres);
	// Props and fingers inside the first metre are not washed out.
	k *= .10 + .90 * smoothstep(.63, 2.25, metres);
	return vec2(k, k * (1.0 - smoothstep(9.0, 23.0, abs(w.z + 178.0))));
}

vec4 snow_air_along(vec3 cam, vec3 ray, float segment, int legacy_steps) {
	// Integrate a continuous, piecewise-linear density at fixed ray knots,
	// rather than redistributing samples over the full hit distance. The thin
	// near air is always sampled and a deeper hit cannot give LESS air.
	// The last argument remains for existing bottle callsites.
	vec2 optical = vec2(0.0);
	vec4 state = snow_controls();
	vec3 goal = snow_goal();
	float a = 0.0;
	vec2 previous = vec2(0.0);
	int knot_count = xmas_low_render ? 3 : 5;
	for (int i = 0; i < knot_count; i++) {
		float b = xmas_low_render ? SNOW_NEAR_LOW[i] : SNOW_NEAR_KNOTS[i];
		vec2 next = snow_air_density(cam + ray * b, b, true, state, goal);
		float length_in_segment = max(0.0, min(segment, b) - a);
		optical += length_in_segment * mix(previous, next, .5 * length_in_segment / (b - a));
		previous = next;
		a = b;
		if (segment <= b) { break; }
	}
	if (segment > SNOW_AIR_NEAR_END) {
		for (int i = 0; i < knot_count; i++) {
			float b = xmas_low_render ? SNOW_FAR_LOW[i] : SNOW_FAR_KNOTS[i];
			vec2 next = snow_air_density(cam + ray * b, b, false, state, goal);
			float length_in_segment = max(0.0, min(segment, b) - a);
			optical += length_in_segment * mix(previous, next, .5 * length_in_segment / (b - a));
			previous = next;
			a = b;
			if (segment <= b) { break; }
		}
	}
	float horizon = smoothstep(-.12, .86, ray.y);
	float glow = pow(max(0.0, dot(ray, normalize(vec3(-.52, .28, -.76)))), 9.0);
	vec3 inscatter = mix(vec3(.018, .027, .040), vec3(.033, .052, .078), horizon) * (1.0 + .16 * glow);
	float ash = state.x * .58 * clamp(optical.y / max(.001, optical.x), 0.0, 1.0);
	inscatter = mix(inscatter, vec3(dot(inscatter, vec3(.22, .66, .12))) * vec3(.94, .98, 1.06), ash);
	return vec4(inscatter, exp(-optical.x * xmas_fog_multiplier));
}
