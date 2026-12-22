// Used by the layered rig and by existing authored finish materials.
// Run once per Godot light so attenuation and world shadows still apply.
uniform float live_bounce = .55;
varying vec3 surface_response;
varying vec2 light_coord;

void light(){
	float ndl=dot(NORMAL,LIGHT);
	float protect=smoothstep(.003,.085,max(ALBEDO.r,max(ALBEDO.g,ALBEDO.b)));
	float wrapped=.19+.45*smoothstep(-.28,.17,ndl)+.36*smoothstep(.49,.85,ndl);
	float diffuse=mix(max(0.,ndl),wrapped,clamp(live_style.w*.53,0.,1.));
	vec3 bounce=vec3(.115,.048,.127)*live_bounce*max(-ndl,0.)*protect;
	vec3 lighting=LIGHT_COLOR*ATTENUATION/PI;
	vec3 shadow=vec3(1.);
#ifdef LIVE_STACK
	if(use_stack && live_style.y>.001){
		vec2 offset=vec2(LIGHT.x,-LIGHT.y)*vec2(.012,.006)+vec2(0.,-.003);
		vec4 closer=textureLod(stack,light_coord+offset,0.);
		vec4 near_part=textureLod(stack,light_coord+offset*.55,0.);
		float occlusion=smoothstep(.055,.12,closer.b-surface_response.z)*closer.a*.53;
		occlusion+=smoothstep(.055,.12,near_part.b-surface_response.z)*near_part.a*.47;
		shadow-=min(1.5,live_style.y)*vec3(.22,.31,.18)*occlusion;
	}
#endif
	DIFFUSE_LIGHT+=(vec3(diffuse)+bounce)*lighting*shadow;
	float glint=pow(max(dot(NORMAL,normalize(LIGHT+VIEW)),0.),mix(46.,14.,surface_response.x));
	float rim=surface_response.y*max(.0,ndl)*live_style.x;
	SPECULAR_LIGHT+=lighting*protect*(glint*surface_response.x*live_style.z*.28+rim*.36);
}
