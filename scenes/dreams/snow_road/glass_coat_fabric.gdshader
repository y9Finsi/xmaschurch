shader_type spatial;
render_mode cull_disabled, ambient_light_disabled, specular_disabled;

float weave_noise(vec2 uv) {
	vec2 p=floor(uv), f=fract(uv);
	f=f*f*(3.0-2.0*f);
	vec4 h=fract(sin(vec4(p.x+p.y*57.0)*2.79+vec4(0.0,2.79,159.03,161.82))*43758.54);
	return mix(mix(h.x,h.y,f.x),mix(h.z,h.w,f.x),f.y);
}

void fragment() {
	float cuff=1.0-smoothstep(.031,.044,UV.y);
	float binding=smoothstep(.025,.030,UV.y)*(1.0-smoothstep(.035,.041,UV.y));
	float dy=max(fwidth(UV.y),.000001);
	float detail=1.0-smoothstep(.35,1.25,max(fwidth(UV.x)*34.0,dy*158.0));
	float rib=.5+.5*cos(UV.x*34.0*6.2831853);
	float nap=weave_noise(UV*vec2(120.0,940.0))-.5;
	float twill=sin((UV.y*211.0+UV.x*39.0)*6.2831853)*detail;
	float seam=1.0-smoothstep(.006,.030,abs(UV.x-.56));
	float stitch=smoothstep(.46,.67,fract(UV.y*132.0))*seam*detail;
	float weave=.071+.009*nap*detail+.009*twill+.013*stitch-.022*cuff+.009*rib*cuff*detail+.018*binding;
	ALBEDO=vec3(weave);
	EMISSION=vec3(weave*.194);
	ROUGHNESS=.94;
	SPECULAR=0.0;
}

void light() {
	float cold=dot(LIGHT_COLOR,vec3(.2126,.7152,.0722));
	float wrapped = max(dot(NORMAL,LIGHT),0.0);
	DIFFUSE_LIGHT+=vec3(min(.54,cold*ATTENUATION)*wrapped*.80);
}
