shader_type spatial;
// Every instance is actual, bounded air. The proxy's back faces work from
// inside as well as outside; opaque depth truncates the ray before any wall.
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, blend_mix;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 half_box;
uniform vec2 start_radius;
uniform vec2 finish_radius;
uniform vec4 scattering_tint : source_color = vec4(.74,.68,.57,1.);
uniform float extinction : hint_range(0., .20) = .10;
uniform float peak_alpha : hint_range(0., .28) = .15;
uniform float rectangularity : hint_range(0., 1.0) = 0.;
uniform float split_window : hint_range(0., 1.0) = 0.;
uniform vec2 range_fade = vec2(17.,23.);
instance uniform float strength : hint_range(0.,1.) = 1.;

void fragment() {
	vec3 ray_view = normalize(VERTEX);
	mat4 view_to_local = inverse(MODEL_MATRIX) * INV_VIEW_MATRIX;
	vec3 origin = view_to_local[3].xyz;
	vec3 ray = mat3(view_to_local) * ray_view;
	vec3 inv_ray = sign(ray) / max(abs(ray), vec3(.00001)) + (1. - abs(sign(ray))) * 100000.;
	vec3 ma = (-half_box - origin) * inv_ray;
	vec3 mb = (half_box - origin) * inv_ray;
	vec3 box_enter = min(ma, mb);
	vec3 box_leave = max(ma, mb);
	float enter = max(max(max(box_enter.x, box_enter.y),box_enter.z),0.);
	float leave = min(min(box_leave.x,box_leave.y),box_leave.z);
	float depth = textureLod(depth_tex, SCREEN_UV, 0.).r;
	if (depth > .000001) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV,depth) * 2. - 1.;
#else
		vec3 ndc = vec3(SCREEN_UV * 2. - 1., depth);
#endif
		vec4 hit = INV_PROJECTION_MATRIX * vec4(ndc,1.);
		float opaque = (hit.z / hit.w) / min(-.00001,ray_view.z);
		leave = min(leave, opaque - .015);
	}
	if (leave <= enter || strength <= .005) {
		discard;
	}
	float increment = (leave-enter) / 9.;
	float thickness = 0.;
	for (int i=0; i<9; i++) {
		vec3 p = origin + ray * (enter + (float(i) + .5) * increment);
		float fraction = clamp(p.y / max(.01, 2. * half_box.y) + .5, 0.,1.);
		vec2 relative = p.xz / mix(start_radius,finish_radius, fraction);
		float ell = length(relative);
		float rect = max(abs(relative.x),abs(relative.y));
		float soft_side = 1. - smoothstep(.10,.98,mix(ell,rect,rectangularity));
		float path_falloff = smoothstep(.01,.17,fraction) * (1.-smoothstep(.45,.98,fraction));
		float lead = smoothstep(.032,.12,abs(relative.x));
		float band = (1.-smoothstep(.024,.123, abs(relative.y + .16)));
		float division = mix(1.,(.62+.38*lead) * (1.-.38*band),split_window * (1.-.83*fraction));
		float slow_drift = sin(p.x*5.8+p.y*4.6+p.z*3.1 + TIME*.35) * cos(p.z*7.0-p.y*2.0-TIME*.29);
		thickness += soft_side * path_falloff * division * (.92+.08*slow_drift) * increment;
	}
	float range = 1.-smoothstep(range_fade.x,range_fade.y,enter);
	ALBEDO = scattering_tint.rgb;
	ALPHA = min(peak_alpha, (1. - exp(-extinction * thickness))) * range * strength * scattering_tint.a;
}
