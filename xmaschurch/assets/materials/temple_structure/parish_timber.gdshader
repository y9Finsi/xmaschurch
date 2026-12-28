shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// A real scanned wood set, projected in continuous physical coordinates.
// Kitchens and loft ceilings run down the nave; vertical boards follow
// the length of the wall framing, instead of changing at each CSG box.
uniform sampler2D pigment : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D relief : hint_normal, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D orm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 span_metres = vec2(2.0, 2.0);
uniform int grain_mode = 0;
uniform float relief_strength = 0.30;
uniform float roughness_floor = 0.69;
uniform vec3 tone = vec3(1.0);
varying vec3 world_p;
varying vec3 world_n;
void vertex(){
 world_p=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
 world_n=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment(){
 vec3 n=normalize(world_n);
 bool horizontal=abs(n.y)>.60;
 vec3 along=horizontal?vec3(0.,0.,1.):vec3(0.,1.,0.);
 vec3 across=horizontal?vec3(1.,0.,0.):vec3(1.,0.,1.);
 if(grain_mode==1){along=horizontal?vec3(0.,0.,1.):vec3(1.,0.,1.);across=horizontal?vec3(1.,0.,0.):vec3(0.,1.,0.);}
 if(grain_mode==2){along=vec3(0.,1.,0.);across=horizontal?vec3(1.,0.,0.):vec3(1.,0.,1.);}
 if(grain_mode==3){along=vec3(1.,0.,0.);across=horizontal?vec3(0.,0.,1.):vec3(0.,1.,1.);}
 // Endgrain on narrow sill caps keeps a stable chart, not zero UV.
 if(abs(dot(along,n))>.90)along=abs(n.z)<.90?vec3(0.,0.,1.):vec3(1.,0.,0.);
 if(abs(dot(across,n))>.90||abs(dot(normalize(across),normalize(along)))>.9)across=cross(n,along);
 vec3 t=normalize(along-n*dot(along,n));
 vec3 b=normalize(across-n*dot(across,n)-t*dot(across,t));
 vec2 uv=vec2(dot(world_p,along),dot(world_p,across))/span_metres;
 vec3 c=texture(pigment,uv).rgb;
 vec2 arm=texture(orm,uv).rg;
 vec2 slope=(texture(relief,uv).rg*2.-1.)*vec2(1.,-1.);
 NORMAL=normalize(mat3(VIEW_MATRIX)*normalize(n+relief_strength*(t*slope.x+b*slope.y)));
 ALBEDO=c*tone*(1.0+.043*sin(world_p.x*.47+world_p.z*.61)*sin(world_p.z*.31-world_p.y*.53));
 AO=mix(1.,arm.r,.63);AO_LIGHT_AFFECT=.1;
 ROUGHNESS=clamp(arm.g*.78+.18,roughness_floor,.97);
 SPECULAR=.29;METALLIC=0.;
}
