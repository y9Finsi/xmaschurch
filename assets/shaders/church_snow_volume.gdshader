shader_type spatial;
render_mode skip_vertex_transform, cull_disabled, depth_draw_never, diffuse_lambert, specular_disabled;

// Small physical flakes receive the room's lights and terrain's shadows.
// Mode 1 owns the temple enclosure, mode 2 the two Dream courtyard enclosures.
uniform int shell_mask = 1;
uniform bool soft_flakes = false;
uniform vec2 distance_range = vec2(0.55, 29.0);
instance uniform int fall_region = 0;
varying float visibility;
varying float ice;

bool inside(vec3 p, vec3 low, vec3 high) {
	return all(greaterThan(p, low)) && all(lessThan(p, high));
}

bool covered(vec3 p) {
	if (shell_mask == 1) {
		return inside(p, vec3(-5.89,-0.08,-11.88),vec3(5.89,12.12,6.03))
			|| inside(p,vec3(-5.89,-0.08,6.01),vec3(5.89,5.90,11.91))
			|| inside(p,vec3(-2.94,5.86,6.02),vec3(2.94,18.0,11.91))
			|| inside(p,vec3(-9.88,-0.08,-2.88),vec3(-5.85,5.96,2.88))
			|| inside(p,vec3(5.85,-0.08,-8.88),vec3(14.89,3.54,2.90));
	}
	if (shell_mask == 2) {
		return inside(p,vec3(9.35,-.1,29.31),vec3(14.24,2.56,32.69))
			|| inside(p,vec3(14.94,0.32,98.88),vec3(17.06,5.70,105.17))
			|| inside(p,vec3(3.65,0.0,78.15),vec3(6.35,3.32,87.85));
	}
	return false;
}

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float distance_view = distance(CAMERA_POSITION_WORLD, at);
	float seed = float((INSTANCE_ID * 37) % 103) / 102.0;
	visibility = COLOR.a * mix(0.63, 0.96, seed);
	ice = fract(seed * 3.811);
	// Main ↔ Descent ↔ Grounds use complementary weights across the
	// measured overlap belts; no doubled snowfall at the emitter seams.
	if (fall_region == 1) {
		visibility *= smoothstep(-33., -27., at.z);
	} else if (fall_region == 2) {
		visibility *= (1. - smoothstep(-33., -27., at.z)) * smoothstep(-97., -87., at.z);
	} else if (fall_region == 3) {
		visibility *= 1. - smoothstep(-97., -87., at.z);
	}
	visibility *= smoothstep(distance_range.x, distance_range.x * 2.39, distance_view)
		* (1.0 - smoothstep(distance_range.y * .57, distance_range.y, distance_view));
	// Preserve continuous world motion. A minimum projected footprint keeps
	// tiny distant flakes from blinking as they cross pixel boundaries.
	float scale = length(MODEL_MATRIX[0].xyz);
	float time = TIME * mix(.65,1.17,ice) + seed*23.;
	at.xz += vec2(sin(time+at.y*.49),cos(.87*time+seed*5.))*.12;
	vec3 center = (VIEW_MATRIX * vec4(at,1.)).xyz;
	float pixel = 2.*max(-center.z,.01)/(VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]);
	float width = max(.044*scale, .0001);
	float spread = max(1., 4.3*pixel/width);
	visibility *= pow(spread,-.88);
	vec2 offset = VERTEX.xy * scale * spread;
	offset.y *= mix(.82,1.15,ice) * (soft_flakes ? 1.24 : 1.);
	offset.x -= offset.y*(.13+.09*sin(time));
	VERTEX = center + vec3(offset,0.);
	NORMAL = vec3(0.,0.,1.);
	if (covered(at) || visibility < .001) {
		VERTEX = vec3(0.,0.,1.);
	}
}

void fragment() {
	vec2 q = UV * 2. - 1.;
	float r2 = dot(q,q);
	float profile = exp(-2.55*r2)*(1.-smoothstep(.53,1.,r2));
	ALBEDO = mix(vec3(.73,.79,.88),vec3(.96,.97,1.),ice);
	EMISSION = vec3(.105,.13,.17);
	ROUGHNESS = 1.;
	SPECULAR = 0.;
	ALPHA = visibility * profile;
}
