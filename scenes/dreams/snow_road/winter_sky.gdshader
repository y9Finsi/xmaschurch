shader_type sky;
float grain(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(fract(sin(dot(i,vec2(23.3,83.7)))*4773.3),fract(sin(dot(i+vec2(1.,0.),vec2(23.3,83.7)))*4773.3),f.x),mix(fract(sin(dot(i+vec2(0.,1.),vec2(23.3,83.7)))*4773.3),fract(sin(dot(i+1.,vec2(23.3,83.7)))*4773.3),f.x),f.y);}
void sky(){
float y=max(0.,EYEDIR.y);
vec2 q=EYEDIR.xz/max(.14,y+.12);
float sh=grain(q*vec2(1.9,3.2))*.57+grain(q*vec2(5.0,7.2))*.28+grain(q*13.)*.15;
float silver=pow(max(0.,dot(EYEDIR,normalize(vec3(-.52,.28,-.76)))),12.)*.52;
vec3 top=vec3(.022,.037,.057);
vec3 horizon=vec3(.013,.024,.042);
vec3 back=mix(horizon,top,1.-exp(-y*5.4));
back+=vec3(.060,.062,.076)*silver*smoothstep(.22,.73,sh)*(1.-exp(-y*6.4));
back*=1.-.31*smoothstep(.40,.79,sh)*(1.-exp(-y*7.));
COLOR=back;
}
