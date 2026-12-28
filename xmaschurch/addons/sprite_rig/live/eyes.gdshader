shader_type canvas_item;
uniform vec2 glance;
uniform vec2 eye_left;
uniform vec2 eye_right;
uniform vec2 eye_radius;
uniform float glow;
uniform vec4 uv_rect = vec4(0.,0.,1.,1.);
void fragment(){
	vec2 canvas_uv = mix(uv_rect.xy, uv_rect.zw, UV);
	vec2 span = max(uv_rect.zw - uv_rect.xy, vec2(.0001));
	vec2 center = canvas_uv.x < (eye_left.x+eye_right.x)*.5 ? eye_left : eye_right;
	vec2 p = (canvas_uv-center)/max(eye_radius, vec2(.001));
	float weight = 1.-smoothstep(.28,1.,length(p));
	vec2 shift = glance*vec2(.21,.12);
	vec2 sample_uv = (canvas_uv - weight*shift*eye_radius - uv_rect.xy) / span;
	vec4 art = texture(TEXTURE,sample_uv);
	art.rgb+=vec3(1.,.07,.02)*glow*(1.-smoothstep(.05,.31,length(p-shift)));
	COLOR=art;
}
