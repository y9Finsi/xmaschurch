shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
uniform sampler2D depth_map : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D airflow : repeat_enable, filter_linear;
uniform vec4 bank_light : source_color = vec4(.53, .61, .65, 1.);
uniform vec4 high_light : source_color = vec4(.69, .66, .64, 1.);
global uniform float xmas_fog_multiplier;
uniform float unveiled : hint_range(0., 1.) = 0.;

// Snow Road's cubic lattice interpolation, with the values cached in 4 KiB
// once per scene instead of rebuilding 64 3-component hashes per far pixel.
float weather(vec2 p) {
	vec2 f=fract(p);
	return textureLod(airflow,(floor(p)+f*f*(3.-2.*f)+.5)/64.,0.).r;
}
const float SHELVES[6] = float[6](3.8, 14., 31., 55., 102., 236.);
vec2 bank_sample(vec3 w, float d) {
	vec2 advected=w.xz-vec2(.19,-.11)*TIME;
	float drift=weather(advected*vec2(.040,.057)+w.y*.022)-.5;
	float h=w.y-5.2*drift;
	float deck=1.-smoothstep(5.,23.,h);
	float shoulder=1.-smoothstep(20.,45.,h);
	float extinction=.0032*(1.-smoothstep(60.,102.,h))+.012*shoulder+.115*deck;
	// Thicken the low, distant fir basin, not the elevated jump route.
	extinction+=.013*smoothstep(22.,70.,d)*(1.-smoothstep(2.,16.,h));
	vec2 q=(w.xz-vec2(0.,-63.))/vec2(18.,18.5);
	float ceiling=mix(30.,10.2,unveiled)+4.*drift;
	extinction+=(1.-smoothstep(.19,1.18,dot(q,q)))*(1.-smoothstep(ceiling-3.,ceiling+4.,w.y))*mix(.31,.12,unveiled);
	extinction*=1.+(.39*deck+.14*shoulder)*drift;
	float shade=.72+.20*smoothstep(0.,24.,h)+.30*drift;
	return vec2(extinction*smoothstep(.9,3.8,d),mix(1.,shade,max(deck,.65*shoulder)));
}
void vertex() { POSITION=vec4(VERTEX.xy,1.,1.); }
void fragment() {
	float depth=texture(depth_map,SCREEN_UV).r;
	vec3 ndc=vec3(SCREEN_UV*2.-1.,depth);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ndc.z=depth*2.-1.;
#endif
	vec4 view=INV_PROJECTION_MATRIX*vec4(ndc,1.);
	vec3 ray=normalize((INV_VIEW_MATRIX*vec4(normalize(view.xyz),0.)).xyz);
	float segment=min(236.,length(view.xyz)/max(view.w,.0001));
	vec3 camera=CAMERA_POSITION_WORLD;
	float start=0.; vec2 prev=vec2(0.,1.); float optical=0.; float gain=0.;
	for (int i=0;i<6;i++) {
		float end=SHELVES[i];
		vec2 next=bank_sample(camera+end*ray,end);
		float span=min(end,segment)-start;
		vec2 mid=mix(prev,next,.5*span/(end-start));
		float step_depth=span*mid.x;
		gain+=mid.y*step_depth/((1.+optical)*(1.+optical+step_depth));
		optical+=step_depth;
		if (segment<=end) { break; }
		prev=next; start=end;
	}
	float sky=smoothstep(-.19,.45,ray.y);
	float light=pow(max(dot(ray,normalize(vec3(-.44,.29,-.79))),0.),6.);
	float light_scale=optical>.0001 ? gain*(1.+optical)/optical : 1.;
	ALBEDO=mix(bank_light.rgb,high_light.rgb,.26*sky+.17*light)*light_scale;
	ALPHA=1.-exp(-optical*xmas_fog_multiplier);
}
