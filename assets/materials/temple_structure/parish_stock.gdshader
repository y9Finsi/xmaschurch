shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
// Church-owned wood only: local projected real oak, old UV colour as a quiet
// patina layer, and separate genuine end grain for the cut face.
uniform sampler2D finish_map : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D relief_map : hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D original_atlas : source_color,filter_nearest_mipmap,repeat_disable;
uniform sampler2D end_map : source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D end_relief : hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D end_rough : filter_linear_mipmap,repeat_enable;
uniform vec3 stock_tint=vec3(1.0);
uniform int grain_axis=2;
uniform bool cross_stock=false;
uniform float arm_border=.15;
uniform vec2 repeat_rate=vec2(1.0,2.1);
uniform float original_weight=.16;
uniform float roughness_floor=.64;
varying vec3 metric_point;
varying vec3 stock_normal;
varying vec3 local_point;
varying flat vec3 vx;
varying flat vec3 vy;
varying flat vec3 vz;
void vertex(){
 local_point=VERTEX;
 metric_point=VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
 stock_normal=NORMAL;vx=normalize(MODELVIEW_MATRIX[0].xyz);vy=normalize(MODELVIEW_MATRIX[1].xyz);vz=normalize(MODELVIEW_MATRIX[2].xyz);
}
void fragment(){
 vec3 p=metric_point;vec3 n=normalize(stock_normal);vec3 ax=vx;vec3 ay=vy;vec3 az=vz;
 int axis=grain_axis;
 if(cross_stock&&abs(local_point.x)>arm_border){axis=1;}
 if(axis==2){p=p.yxz;n=n.yxz;ax=vy;ay=vx;}
 if(axis==3){p=p.zyx;n=n.zyx;ax=vz;az=vx;}
 vec3 w=pow(abs(n),vec3(5.));w/=max(dot(w,vec3(1.)),.001);
 vec2 u0=p.zy*2.7+vec2(.16,.27);
 vec2 u1=p.xz*repeat_rate+vec2(.39,.17);
 vec2 u2=p.xy*repeat_rate;
 vec4 a=texture(finish_map,u1);vec4 b=texture(finish_map,u2);
 vec3 ends=texture(end_map,u0).rgb;
 vec3 body=ends*w.x+a.rgb*w.y+b.rgb*w.z;
 ALBEDO=mix(body*stock_tint,texture(original_atlas,UV).rgb,original_weight);
 ROUGHNESS=max(roughness_floor,texture(end_rough,u0).r*w.x+a.a*w.y+b.a*w.z);
 METALLIC=0.;SPECULAR=.28;
 vec2 nr0=texture(end_relief,u0).rg*2.-1.;vec2 nr1=texture(relief_map,u1).rg*2.-1.;vec2 nr2=texture(relief_map,u2).rg*2.-1.;
 vec3 g=w.x*(az*nr0.x-ay*nr0.y)+w.y*(ax*nr1.x-az*nr1.y)+w.z*(ax*nr2.x-ay*nr2.y);
 vec3 base=normalize(NORMAL);NORMAL=normalize(base+.24*(g-base*dot(g,base)));
}
