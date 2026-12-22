shader_type spatial;
uniform sampler2D powder : source_color,repeat_enable,filter_linear_mipmap;
uniform sampler2D ridges : hint_normal,repeat_enable,filter_linear_mipmap;
varying vec3 pos;
uniform float father_path=0.;
void vertex(){pos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
float noise2(vec2 p){ vec2 h=floor(p); vec2 f=fract(p);f=f*f*(3.-2.*f);float a=fract(sin(dot(h,vec2(127.1,311.7)))*4375.54);float b=fract(sin(dot(h+vec2(1.,0.),vec2(127.1,311.7)))*4375.54);float c=fract(sin(dot(h+vec2(0.,1.),vec2(127.1,311.7)))*4375.54);float d=fract(sin(dot(h+1.,vec2(127.1,311.7)))*4375.54);return mix(mix(a,b,f.x),mix(c,d,f.x),f.y);}
void fragment(){
vec2 uv=pos.xz;
float n=noise2(uv*.34), scatter=noise2(uv*2.61), broad=noise2(uv*.075);
vec4 grain=texture(powder,uv*.77);
float swing_trace=smoothstep(16.,24.,-uv.y)*(1.-smoothstep(35.,45.,-uv.y));
float center=.32*sin(uv.y*.098)+.18*sin(uv.y*.19)-.62*swing_trace;
float ax=abs(uv.x-center);float track=(1.-smoothstep(1.58,3.58,ax+ .89*n-.39*scatter));
vec2 father_start=vec2(.0,-348.6), father_end=vec2(7.2,-349.8);
vec2 father_line=father_end-father_start;
float father_t=clamp(dot(uv-father_start,father_line)/dot(father_line,father_line),0.,1.);
float father_edge=length(uv-father_start-father_t*father_line);
float faint_path=(1.-smoothstep(.45,1.28,father_edge+.38*n-.24*scatter))*father_path;
track=max(track,faint_path*.88);
float late=smoothstep(158.,261.,-uv.y)*(1.-faint_path*.81);
float old_tracks=1.-smoothstep(.08,.33,abs(ax-.97-.047*sin(uv.y*.23)));
float wheels=(1.-smoothstep(.025,.125,abs(ax-.91-.11*sin(uv.y*.11))))*late*(.42+.58*scatter);
vec3 snow=vec3(.062,.094,.135)*(.68+grain.r*.22+.26*n+.10*broad);
vec3 packed=mix(vec3(.50,.57,.64),vec3(.231,.253,.279),late)*(.72+.35*n+.41*grain.r+.14*scatter);
ALBEDO=mix(snow,packed,track);ALBEDO=mix(ALBEDO,vec3(.084,.092,.103),wheels*.57);
float crust= smoothstep(.58,.84,n+.20*scatter)*.30;
ALBEDO+=vec3(.06,.056,.05)*crust*track;ALBEDO*=1.-.22*old_tracks*(.47+.53*n);
float ridge=exp(-pow((ax-2.05)*3.4,2.))*(.45+.55*n);
ridge*=mix(1.,.49+.55*smoothstep(.25,.63,noise2(uv*.64)),swing_trace);
ALBEDO+=vec3(.075,.089,.10)*ridge;
EMISSION=vec3(.016,.024,.033)*track*(.36+.64*grain.r)*(1.-.44*late);
NORMAL_MAP=texture(ridges,uv*.77).rgb;NORMAL_MAP_DEPTH=mix(.36,.23,track);
ROUGHNESS=mix(.94,.78,track*late)+.04*grain.a;SPECULAR=.24;
}
