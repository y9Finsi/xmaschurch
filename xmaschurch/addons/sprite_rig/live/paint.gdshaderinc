#include "res://addons/sprite_rig/live/ink_line.gdshaderinc"

// xy = inertial displacement, z = animation clock, w = line amplitude.
uniform vec4 live_motion = vec4(0.,0.,0.,.80);
uniform vec4 live_zone = vec4(.5,.32,.20,.075);
uniform vec4 live_pose = vec4(0.);
uniform vec4 anatomy = vec4(.5,.17,.07,.21);
uniform vec4 live_style = vec4(1.44,.60,1.44,.50);

vec2 painted_uv(vec2 p, vec4 motion, vec4 zone){
	vec2 d=(p-zone.xy)/max(zone.zw,vec2(.001));
	float influence=1.-smoothstep(.12,1.,dot(d,d));
	// The authored inertia stays, but paper re-sampling is only in the final alpha-edge helper.
	return p-motion.xy*influence;
}

vec2 live_uv(vec2 p){
	vec2 uv=painted_uv(p,live_motion,live_zone);
	float tips=smoothstep(anatomy.z,anatomy.w,p.y)*(1.-smoothstep(anatomy.w,anatomy.w+.035,p.y))*smoothstep(.085,.2,abs(p.x-anatomy.x));
	uv.x-=live_pose.z*tips;
	return uv;
}
