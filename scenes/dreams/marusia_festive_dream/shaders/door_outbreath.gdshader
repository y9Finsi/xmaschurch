shader_type spatial;
render_mode unshaded, cull_front, depth_test_disabled, depth_draw_never, fog_disabled;
uniform sampler2D opaque_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D airflow : repeat_enable, filter_linear;
varying vec3 local_exit;
varying flat vec3 local_eye;

varying flat vec4 puff_a;
varying flat vec4 puff_b;
varying flat vec4 puff_c;
varying flat vec4 puff_d;
varying flat vec4 puff_e;
varying flat vec4 puff_f;

// Six emissions are staggered in time. Their centers leave the real jamb
// and travel up to three metres OUT onto the landing, never toward the sky.
vec4 emission(float phase,float lane) {
	float u=fract(TIME/3.65+phase);
	float wave=6.28318*u;
	float z=-.21+3.45*u;
	float spread=smoothstep(.02,.85,u);
	float x=mix(-.11, lane<0. ? -1.24 : .57,spread)+(.12+.18*u)*sin(wave*1.6+lane);
	float y=lane<0. ? .82+.21*u+.33*sin(wave+.30) : 1.35+.59*u+.29*sin(wave*1.35+.55);
	float strength=smoothstep(0.,.11,u)*(1.-smoothstep(.76,1.,u));
	return vec4(x,y,z,strength);
}
void vertex() {
	local_exit=VERTEX;
	puff_a=emission(0.,-1.); puff_b=emission(.333,-1.); puff_c=emission(.667,-1.);
	puff_d=emission(.16,1.); puff_e=emission(.493,1.); puff_f=emission(.827,1.);
	local_eye = (inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
}
float field(vec2 p) {
	vec2 f=fract(p);
	return textureLod(airflow,(floor(p)+f*f*(3.-2.*f)+.5)/64.,0.).r;
}
// Coordinates in metres relative to the actual threshold: +Z is out
// toward the landing. The source stays in the jamb; curls travel forward,
// swell and fray in front of it. No sprites, aperture card or screen wipe.
float billow(vec3 p,vec4 puff,vec3 radius,float fold) {
	vec3 d=(p-puff.xyz)/radius;
	float boundary=dot(d,d)+fold;
	return (1.-smoothstep(.10,1.20,boundary))*puff.w;
}
vec2 smoke_at(vec3 p) {
	float z=p.z;
	float t=TIME;
	float n=field(vec2(p.x*3.4+p.z*.96,p.y*3.1+p.z*1.34-t*1.27))-.5;
	float fine=field(vec2(p.x*6.9+p.y*1.3+12.,p.y*5.6-p.z*2.7+t*1.75))-.5;
	float fold=.68*n+.24*fine;
	vec3 low=vec3(.46,.43,.63);
	vec3 high=vec3(.50,.62,.65);
	float left=billow(p,puff_a,low,fold)+billow(p,puff_b,low,fold)+billow(p,puff_c,low,fold);
	float right=billow(p,puff_d,high,-fold)+billow(p,puff_e,high,-fold)+billow(p,puff_f,high,-fold);
	vec2 root=(p.xy-vec2(-.15,1.30))/vec2(.73,.97);
	float root_mass=(1.-smoothstep(.22,1.,dot(root,root)+fold))*(1.-smoothstep(.05,.81,z))*smoothstep(-.65,-.27,z);
	// A broken, thin feeder joins the low curls, deliberately below the handle.
	float reach=clamp(z/2.5,0.,1.);
	vec2 tendril=(p.xy-vec2(-.13-1.06*reach+.12*sin(z*2.8-t),.79+.14*sin(z*3.4-t*1.5)))/vec2(.31,.22);
	float tail=(1.-smoothstep(.12,1.,dot(tendril,tendril)+fold))*smoothstep(-.16,.22,z)*(1.-smoothstep(1.7,2.9,z));
	float density=4.8*left+4.0*right+2.6*root_mass+1.15*tail;
	float edge=clamp(.19+.64*(1.-clamp(max(left,right)+.49*root_mass,0.,1.))+.22*n,0.,1.);
	return vec2(density,edge);
}
void fragment() {
	vec3 d=normalize(local_exit-local_eye);
	vec3 inv=(step(vec3(0.),d)*2.-1.)/max(abs(d),vec3(.00001));
	vec3 half_span=vec3(1.80,1.99,2.20);
	vec3 a=(-half_span-local_eye)*inv;
	vec3 b=(half_span-local_eye)*inv;
	vec3 near_edge=min(a,b); vec3 far_edge=max(a,b);
	float front=max(0.,max(near_edge.x,max(near_edge.y,near_edge.z)));
	float back=min(far_edge.x,min(far_edge.y,far_edge.z));
	vec3 ndc=vec3(SCREEN_UV*2.-1.,texture(opaque_depth,SCREEN_UV).r);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	ndc.z=ndc.z*2.-1.;
#endif
	vec4 surface=INV_PROJECTION_MATRIX*vec4(ndc,1.);
	back=min(back,length(surface.xyz)/max(.0001,surface.w));
	float length_in_medium=back-front;
	if(length_in_medium<=.001){discard;}
	float step_m=length_in_medium/10.;
	float depth=0.;
	float edge=0.;
	for(int i=0;i<10;i++){
		vec3 sample_p=local_eye+d*(front+(float(i)+.5)*step_m)+vec3(0.,1.65,1.52);
		vec2 sample_data=smoke_at(sample_p);
		float portion=sample_data.x*step_m;
		depth+=portion; edge+=portion*sample_data.y;
	}
	if(depth<.003){discard;}
	// Charcoal, not a pure-black featureless plug. The rising edge catches
	// cold reflected light, so both motion and the real door leaf read.
	float edge_light=clamp(edge/depth,0.,1.);
	ALBEDO=mix(vec3(.002,.003,.006),vec3(.071,.077,.090),edge_light*edge_light);
	float range_fade=1.-smoothstep(32.,40.,length(local_eye));
	ALPHA=(1.-exp(-depth))*range_fade;
}