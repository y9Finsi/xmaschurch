shader_type sky;

// A stationary cloud deck, visible in the sky and reflected by snow/wet wood.
// The cheaper cubemap branch keeps phase fades from re-baking cloud noise.
uniform vec4 zenith : source_color = vec4(.19, .27, .39, 1.0);
uniform vec4 horizon : source_color = vec4(.43, .49, .60, 1.0);
uniform vec4 nadir : source_color = vec4(.12, .16, .22, 1.0);
uniform vec3 light_opening = vec3(-.39, .37, -.85);
uniform float cloud_weight : hint_range(0.0, 1.0) = .54;
uniform float horizon_blush : hint_range(0.0, 1.0) = .0;

// The screen sky remains authored. Only its prefiltered radiance cubemap can
// receive the bounded HDR opening, aligned with the actual phase key light.
// Zero by default, so dream or preview users of this shader stay unchanged.
uniform float ibl_mix : hint_range(0.0, 1.0) = 0.0;
uniform vec3 ibl_key_direction = vec3(-.39, .37, -.85);
uniform vec4 ibl_key_color : source_color = vec4(.66, .76, .94, 1.0);
uniform float ibl_key_radiance : hint_range(0.0, 4.0) = 0.0;

float hash_2d(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * .1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}

float cloud_noise(vec2 p) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash_2d(cell), hash_2d(cell + vec2(1.0, .0)), f.x),
		mix(hash_2d(cell + vec2(.0, 1.0)), hash_2d(cell + 1.0), f.x), f.y);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	float up = max(dir.y, 0.0);
	float reveal = pow(max(dot(dir, normalize(light_opening)), 0.0), 9.0);
	vec3 upper = mix(horizon.rgb, zenith.rgb, pow(up, .58));
	vec3 lower = mix(horizon.rgb, nadir.rgb, smoothstep(.0, .72, -dir.y));
	vec3 sky_color = mix(lower, upper, smoothstep(-.025, .02, dir.y));
	float band = exp(-9.0 * abs(dir.y - .055));
	sky_color += horizon_blush * band * (.22 + reveal) * vec3(.62, .103, .023);
	sky_color += upper * (.22 * reveal);
	if (AT_CUBEMAP_PASS && ibl_mix > 0.0) {
		float alignment = max(dot(dir, normalize(ibl_key_direction)), 0.0);
		// A narrow high-energy core and a weak soft shoulder emulate an
		// opening in the cloud deck without broadly lifting night shadows.
		float sharpness = mix(172.0, 80.0, cloud_weight);
		float lobe = pow(alignment, sharpness) + 0.035 * pow(alignment, 12.0);
		sky_color += ibl_key_color.rgb * ibl_key_radiance * ibl_mix * lobe;
	}
	if (!AT_CUBEMAP_PASS && dir.y > .012) {
		vec2 q = dir.xz / (up + .21);
		q = vec2(q.x*.62 + q.y*.38, q.y*.96 - q.x*.22);
		float deck = cloud_noise(q * vec2(2.2, 4.3)) * .62;
		deck += cloud_noise(q * vec2(4.6, 8.4) + 8.1) * .26;
		deck += cloud_noise(q * vec2(9.2, 17.0) - 4.8) * .12;
		deck += (cloud_noise(q * vec2(23.,48.))-.5)*.093;
		deck += (cloud_noise(q * vec2(51.,97.))-.5)*.042;
		float altitude = smoothstep(.16, .41, up);
		float sheet = smoothstep(.32, .65, deck) * altitude;
		float lip = max(cloud_noise(q * vec2(2.2, 4.3) + vec2(.16, .29)) - deck, 0.0) * altitude;
		sky_color *= 1.0 - sheet * cloud_weight * (.78 - reveal * .25);
		sky_color += upper * lip * (.52 + reveal);
		float night = 1.0-smoothstep(.036,.09,horizon.r);
		float radius = distance(dir, normalize(light_opening));
		float veil = exp(-sheet*3.7);
		float disc = 1.0-smoothstep(.018,.021,radius);
		float halo = .21*exp(-radius*8.) + .72*exp(-radius*36.);
		sky_color += night * veil * vec3(.52,.76,1.) * (disc*4.5+halo);
		sky_color += horizon_blush*lip*band*vec3(.86,.19,.045);
	}
	COLOR = sky_color;
}
