// xy = inertial displacement, z = animation clock, w = line amplitude.
uniform vec4 live_motion = vec4(0.);
uniform vec4 live_zone = vec4(.5,.32,.20,.075);
uniform vec4 live_pose = vec4(0.);
uniform vec4 anatomy = vec4(.5,.17,.07,.21);
uniform vec4 live_style = vec4(0.);

vec2 painted_uv(vec2 p, vec4 motion, vec4 zone){
	vec2 d=(p-zone.xy)/max(zone.zw,vec2(.001));
	float influence=1.-smoothstep(.12,1.,dot(d,d));
	float tick=motion.z*9.;
	float q=floor(tick)+smoothstep(.65,1.,fract(tick));
	vec2 wave=sin(p.yx*vec2(129.,73.)+q*vec2(1.71,1.37));
	return p-motion.xy*influence+wave*motion.w*vec2(.00092,.00044);
}

vec2 live_uv(vec2 p){
	vec2 uv=painted_uv(p,live_motion,live_zone);
	float tips=smoothstep(anatomy.z,anatomy.w,p.y)*(1.-smoothstep(anatomy.w,anatomy.w+.035,p.y))*smoothstep(.085,.2,abs(p.x-anatomy.x));
	uv.x-=live_pose.z*tips;
	return uv;
}
