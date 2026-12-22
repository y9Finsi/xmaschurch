shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never;
uniform float seed=0.;
float ns(vec2 x){vec2 i=floor(x),f=fract(x);f=f*f*(3.-2.*f);return mix(mix(fract(sin(dot(i,vec2(57.1,22.7)))*4238.5),fract(sin(dot(i+vec2(1.,0.),vec2(57.1,22.7)))*4238.5),f.x),mix(fract(sin(dot(i+vec2(0.,1.),vec2(57.1,22.7)))*4238.5),fract(sin(dot(i+1.,vec2(57.1,22.7)))*4238.5),f.x),f.y);}
void fragment(){
vec2 p=UV*vec2(5.1,2.1)+vec2(-TIME*.106+seed,seed*.47);
float n=.58*ns(p)+.29*ns(p*2.4)+.13*ns(p*5.);
float sides=smoothstep(0.,.24,UV.x)*smoothstep(0.,.24,1.-UV.x);
float up=smoothstep(0.,.37,UV.y)*smoothstep(0.,.18,1.-UV.y);
float wisps=smoothstep(.38,.86,n)*sides*up;
ALBEDO=vec3(.13,.17,.21);ALPHA=wisps*.21;
}
