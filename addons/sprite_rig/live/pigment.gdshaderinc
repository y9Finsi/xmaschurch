// Local signed midtone differences. Reject cut ink, occlusions and clear taps.
float pigment_tap(sampler2D paint, vec2 p, float center) {
	vec4 q = texture(paint,p);
	float v = sqrt(max(0.,dot(q.rgb,vec3(.2126,.7152,.0722))));
	float dv = v-center;
	return dv*smoothstep(.90,.995,q.a)*smoothstep(.23,.48,v)
		*(1.-smoothstep(.09,.22,abs(dv)));
}

vec2 pigment_gradient(sampler2D paint, vec2 p, vec2 px, vec3 pigment) {
	float mid = sqrt(max(0.,dot(pigment,vec3(.2126,.7152,.0722))));
	vec2 dx = vec2(px.x*2.,0.);
	vec2 dy = vec2(0.,px.y*2.);
	return vec2(pigment_tap(paint,p-dx,mid)-pigment_tap(paint,p+dx,mid),
		pigment_tap(paint,p-dy,mid)-pigment_tap(paint,p+dy,mid))*smoothstep(.26,.53,mid);
}

float pigment_peak(float gloss, float nh, float ndl, float exponent) {
	float silk = smoothstep(.42,.66,gloss);
	float power_glint = mix(mix(46.,14.,gloss),exponent,silk);
	return pow(clamp(nh,0.,1.),power_glint)*smoothstep(0.,.24,ndl)*(1.-.12*silk);
}
