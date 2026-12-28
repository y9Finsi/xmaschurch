// Used by the layered rig and by existing authored finish materials.
// Run once per Godot light so attenuation and world shadows still apply.
#include "res://addons/sprite_rig/live/pigment.gdshaderinc"
// detail (zero disables), lock exponent, specular scale, pale-paint trim
uniform vec4 pigment_response = vec4(0.,44.,1.,0.);
uniform float live_bounce = .55;
varying vec3 surface_response;
varying vec2 light_coord;
varying float paper_light_coverage; // authored alpha / final alpha

void light(){
	float ndl=dot(NORMAL,LIGHT);
	{
		float protect=smoothstep(.003,.085,max(ALBEDO.r,max(ALBEDO.g,ALBEDO.b)));
		float wrapped=.19+.45*smoothstep(-.28,.17,ndl)+.36*smoothstep(.49,.85,ndl);
		float diffuse=mix(max(0.,ndl),wrapped,clamp(live_style.w*.53,0.,1.));
		vec3 bounce=vec3(.115,.048,.127)*live_bounce*max(-ndl,0.)*protect;
		vec3 lighting=LIGHT_COLOR*ATTENUATION/PI;
		vec3 shadow=vec3(1.);
	#ifdef LIVE_STACK
		if(!xmas_character_lite && use_stack && live_style.y>.001){
			vec2 offset=vec2(LIGHT.x,-LIGHT.y)*vec2(.012,.006)+vec2(0.,-.003);
			vec4 closer=textureLod(stack,light_coord+offset,0.);
			vec4 near_part=textureLod(stack,light_coord+offset*.55,0.);
			// Stack RGB is premultiplied by viewport coverage. Compare
			// the real relative depth, never an antialiased cut fringe.
			float center=textureLod(stack,light_coord,0.).a;
			float occlusion=smoothstep(.078,.19,stack_layer_depth(closer)-surface_response.z)*smoothstep(.55,.95,closer.a)*.53;
			occlusion+=smoothstep(.078,.19,stack_layer_depth(near_part)-surface_response.z)*smoothstep(.55,.95,near_part.a)*.47;
			occlusion*=smoothstep(.66,.97,center);
			shadow-=min(1.5,live_style.y)*vec3(.22,.31,.18)*occlusion;
		}
	#endif
		DIFFUSE_LIGHT+=(vec3(diffuse)+bounce)*lighting*shadow;
		float glint;
		// A back/side light catches the paper, not the frontal key. Tint
		// that response toward real pigment instead of adding white
		// along a binary coverage/normal edge (especially on dark cloth).
		float grazing = 1.-smoothstep(-.52,.08,ndl);
		float rim=surface_response.y*grazing*live_style.x;
		vec3 rim_ink=mix(ALBEDO,vec3(1.),.19);
		if(pigment_response.x>0. && !xmas_character_lite){
			float pale=smoothstep(.38,.86,max(ALBEDO.r,max(ALBEDO.g,ALBEDO.b)));
			glint=pigment_peak(surface_response.x,dot(NORMAL,normalize(LIGHT+VIEW)),ndl,pigment_response.y);
			glint*=pigment_response.z*(1.-pale*pigment_response.w)*min(shadow.r,min(shadow.g,shadow.b));
			rim_ink=mix(ALBEDO,vec3(1.),.09);
		} else {
			glint=pow(max(dot(NORMAL,normalize(LIGHT+VIEW)),0.),mix(46.,14.,surface_response.x));
		}
		SPECULAR_LIGHT+=lighting*protect*(vec3(glint*surface_response.x*live_style.z*.28)+rim_ink*rim*.36)*paper_light_coverage;
	}
}
