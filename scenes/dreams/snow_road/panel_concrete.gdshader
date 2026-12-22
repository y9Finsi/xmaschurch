shader_type spatial;
varying vec3 p;
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
float noise2(vec2 q){vec2 i=floor(q),f=fract(q);f=f*f*(3.-2.*f);vec4 n=fract(sin(vec4(dot(i,vec2(42.1,16.7)),dot(i+vec2(1.,0.),vec2(42.1,16.7)),dot(i+vec2(0.,1.),vec2(42.1,16.7)),dot(i+vec2(1.),vec2(42.1,16.7))))*5315.25);return mix(mix(n.x,n.y,f.x),mix(n.z,n.w,f.x),f.y);}
void fragment(){vec2 uv=vec2(p.x+p.z,p.y);float stains=noise2(uv*vec2(1.22,.19));float salt=noise2(uv*8.6);
ALBEDO=mix(vec3(.14,.17,.185),vec3(.282,.285,.27),stains)*(.80+salt*.22);ROUGHNESS=.89;SPECULAR=.24;EMISSION=vec3(.004,.0055,.007);}
