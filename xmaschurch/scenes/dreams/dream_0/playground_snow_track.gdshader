shader_type spatial;
render_mode depth_draw_opaque, cull_back;
uniform sampler2D powder_map : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D powder_normal : hint_normal, filter_linear_mipmap, repeat_enable;
varying vec2 world_xz;
void vertex(){world_xz=(MODEL_MATRIX*vec4(VERTEX,1.0)).xz;}
float lane(vec2 p,vec2 a,vec2 b,float width,float edge_noise){
	vec2 ab=b-a;float k=clamp(dot(p-a,ab)/max(.001,dot(ab,ab)),0.,1.);
	float d=length(p-a-ab*k);
	return 1.-smoothstep(width*.53,width+edge_noise,d);
}
void fragment(){
	vec2 p=world_xz;
	vec4 powder=texture(powder_map,p*.64);
	float roughness_mark=powder.a;
	float n=(dot(powder.rgb,vec3(.24,.63,.13))-.48)*.35;
	float mark=max(lane(p,vec2(19.65,55.55),vec2(22.1,55.8),.64,n),lane(p,vec2(22.1,55.8),vec2(22.7,51.25),.57,n));
	mark=max(mark,lane(p,vec2(22.1,55.8),vec2(22.4,57.85),.67,n));
	mark=max(mark,lane(p,vec2(22.1,55.8),vec2(24.85,56.15),.53,n));
	mark=max(mark,lane(p,vec2(22.7,51.25),vec2(19.2,51.2),.55,n));
	float tread=1.-smoothstep(.72,1.05,length(vec2((fract(p.y/.64)-.5)*3.2,(fract((p.x+.12*sin(p.y*8.))/.40)-.5)*2.8)));
	ALBEDO=vec3(.44,.49,.56)*(.86+.24*dot(powder.rgb,vec3(.24,.63,.13))-.08*tread);
	NORMAL_MAP=texture(powder_normal,p*.73).rgb;
	NORMAL_MAP_DEPTH=.18;
	ROUGHNESS=mix(.82,.92,roughness_mark);
	SPECULAR=.17;
	ALPHA=mark*.61;
	if(ALPHA<.007){discard;}
}
