shader_type canvas_item;
uniform vec2 glance;
uniform vec2 eye_left;
uniform vec2 eye_right;
uniform vec2 eye_radius;
uniform float glow;
void fragment(){
	vec2 center = UV.x < (eye_left.x+eye_right.x)*.5 ? eye_left : eye_right;
	vec2 p = (UV-center)/eye_radius;
	float weight = 1.-smoothstep(.28,1.,length(p));
	vec2 shift = glance*vec2(.21,.12);
	vec4 art = texture(TEXTURE,UV-weight*shift*eye_radius);
	art.rgb+=vec3(1.,.07,.02)*glow*(1.-smoothstep(.05,.31,length(p-shift)));
	COLOR=art;
}
