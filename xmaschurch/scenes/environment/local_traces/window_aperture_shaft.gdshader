shader_type spatial;
// A sheared world-space aperture volume: local X and Z really lie in the
// glass plane, while Y follows the optical direction. The aperture start
// is not a floating radial cone or a screen-facing glow card.
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, blend_mix;
global uniform bool xmas_low_render;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 half_box;
uniform vec2 start_radius;
uniform vec2 finish_radius;
uniform vec4 scattering_tint : source_color = vec4(.93,.79,.60,1.);
uniform float extinction : hint_range(0.0,.2) = .055;
uniform float peak_alpha : hint_range(0.,.28) = .11;
uniform vec2 range_fade = vec2(16.,28.);
uniform bool round_aperture = false;
uniform float end_fade = .57;
instance uniform float strength : hint_range(0.,1.) = 1.;

void fragment(){
	if (strength <= .005) discard;
	vec3 ray_view = normalize(VERTEX);
	mat4 view_to_local = inverse(MODEL_MATRIX) * INV_VIEW_MATRIX;
	vec3 origin = view_to_local[3].xyz;
	vec3 ray = mat3(view_to_local) * ray_view;
	vec3 inv_ray = sign(ray)/max(abs(ray),vec3(.00001)) + (1.-abs(sign(ray)))*100000.;
	vec3 ma=(-half_box-origin)*inv_ray;
	vec3 mb=(half_box-origin)*inv_ray;
	vec3 a=min(ma,mb);
	vec3 b=max(ma,mb);
	float enter=max(max(max(a.x,a.y),a.z),0.);
	float leave=min(min(b.x,b.y),b.z);
	float depth=textureLod(depth_tex,SCREEN_UV,0.).r;
	if(depth>.000001){
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc=vec3(SCREEN_UV,depth)*2.-1.;
#else
		vec3 ndc=vec3(SCREEN_UV*2.-1.,depth);
#endif
		vec4 hit=INV_PROJECTION_MATRIX*vec4(ndc,1.);
		float opaque=(hit.z/hit.w)/min(-.00001,ray_view.z);
		leave=min(leave,opaque-.012);
	}
	if(leave<=enter) discard;
	int steps=xmas_low_render ? 6 : 12;
	float dt=(leave-enter)/float(steps);
	float thickness=0.;
	for(int i=0;i<steps;i++){
		vec3 p=origin+ray*(enter+(float(i)+.5)*dt);
		float fraction=clamp(p.y/(2.*half_box.y)+.5,0.,1.);
		vec2 uv=p.xz/mix(start_radius,finish_radius,fraction);
		// The glass edges remain narrow and clear at the wall; softens only
		// with travel. A tiny physical overlap with the actual inner pane means
		// the very first 3–8 cm of visible air already have useful density.
		float feather=mix(.22,.70,smoothstep(0.,.85,fraction));
		float edge=round_aperture ? (1.-smoothstep(1.-feather,1.,length(uv))) : (1.-smoothstep(1.-feather,1.,abs(uv.x)))*(1.-smoothstep(1.-feather,1.,abs(uv.y)));
		float start= mix(.88,1.,smoothstep(0.,.015,fraction));
		// Area grows as the transmitted daylight scatters; fading the density
		// as the aperture expands prevents a uniformly bright solid cone.
		vec2 radius=mix(start_radius,finish_radius,fraction);
		float area_loss=(start_radius.x*start_radius.y)/max(.001,radius.x*radius.y);
		float far=(1.-smoothstep(end_fade,1.0,fraction))*area_loss*exp(-.85*fraction);
		// Clip the physical end where the rays actually reach the floor,
		// including a sloped cross-section whose bottom arrives first.
		float world_y=(MODEL_MATRIX*vec4(p,1.)).y;
		float floor_mask=smoothstep(.02,.18,world_y);
		float dust=1.+.06*sin(p.x*3.1+p.y*2.7+p.z*2.9+TIME*.23)*cos(p.z*4.4+p.y*2.2-TIME*.17);
		thickness+=edge*start*far*floor_mask*dust*dt;
	}
	float range=1.-smoothstep(range_fade.x,range_fade.y,enter);
	ALBEDO=scattering_tint.rgb;
	// Soft saturation, no abrupt alpha ceiling contour on dense paths.
	ALPHA=peak_alpha*(1.-exp(-extinction*thickness/max(.001,peak_alpha)))*range*strength*scattering_tint.a;
}
