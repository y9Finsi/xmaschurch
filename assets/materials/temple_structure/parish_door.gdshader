shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx;
// Four rebuilt UV atlases deliberately preserve the model's real iron islands.
// Local metric wood grain/normal follows the hinged object, never world-space.
uniform sampler2D finish_atlas : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D base_relief : hint_normal,filter_linear_mipmap,repeat_disable;
uniform sampler2D base_orm : filter_linear_mipmap,repeat_disable;
uniform sampler2D wood_scan : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D wood_relief : hint_normal,filter_linear_mipmap,repeat_enable;
uniform sampler2D iron_scan : source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D iron_relief : hint_normal,filter_linear_mipmap,repeat_enable;
uniform int family=0;
uniform bool is_frame=false;
uniform bool old_pull=false;
uniform bool use_base_relief=true;
varying vec3 local_point;
varying vec3 stock_point;
varying vec3 local_n;
varying flat vec3 right_view;
varying flat vec3 up_view;
void vertex(){
 stock_point=VERTEX;
 local_point=VERTEX*vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
 local_n=NORMAL;right_view=normalize(MODELVIEW_MATRIX[0].xyz);up_view=normalize(MODELVIEW_MATRIX[1].xyz);
}
void fragment(){
 vec4 a=texture(finish_atlas,UV);vec2 arm=texture(base_orm,UV).rg;
 float wood=smoothstep(.22,.74,a.a);
 // The old baked-in single-leaf pull is hidden exactly where the existing
 // real handle replaces it; this does not change the mesh or collider.
 if(old_pull && abs(stock_point.x+.8802)<.042 && abs(stock_point.y-1.1184)<.183 && (stock_point.z<-.004||stock_point.z>.092)&&wood<.15){discard;}
 float planar=smoothstep(.27,.80,abs(local_n.z));
 // The source is grain-along-U. Rotate it for vertical stock / stile grain.
 vec2 grain_uv=vec2(local_point.y*.84,local_point.x*2.7);
 vec4 grain=texture(wood_scan,grain_uv);
 vec4 iron=texture(iron_scan,local_point.xy*7.7);
 float worn=1.-smoothstep(.10,.31,length(vec2(local_point.x+.88,(local_point.y-1.10)*.83)));
 float damp=(1.-smoothstep(.06,.68,local_point.y))*(family==0||family==2?1.0:.24);
 vec3 wood_color=mix(a.rgb,a.rgb*(.85+.9*grain.rgb),planar*.44);
 // Warmer nave and slightly cooler cottage joinery, no fake illumination.
 vec3 family_tint=(family==0)?vec3(.99,.88,.79):((family==2)?vec3(.87,.87,.82):((family==3||family==4)?vec3(1.,.96,.89):vec3(.92,.9,.85)));
 wood_color*=family_tint*(1.-damp*.082)*(1.+worn*.045);
 vec3 iron_color=mix(a.rgb,a.rgb*(.8+1.55*iron.rgb),planar*.30);
 ALBEDO=mix(iron_color,wood_color,wood);
 AO=mix(1.,arm.r,.63);AO_LIGHT_AFFECT=.11;
 ROUGHNESS=mix(max(.74,iron.a),max(.65,grain.a),wood);
 ROUGHNESS=mix(ROUGHNESS,clamp(arm.g*.20+ROUGHNESS*.80,.60,.97),.55);
 ROUGHNESS=mix(ROUGHNESS,max(.62,ROUGHNESS*.86),wood*worn*.36);
 METALLIC=(1.-wood)*.26;SPECULAR=mix(.28,.29,wood);
 vec3 n=normalize(NORMAL);vec3 grad=vec3(0.);
 if(use_base_relief && dot(TANGENT,TANGENT)>.02 && dot(BINORMAL,BINORMAL)>.02){
  vec2 slope=texture(base_relief,UV).rg*2.-1.;grad+=(normalize(TANGENT)*slope.x+normalize(BINORMAL)*slope.y)*.25;
 }
 vec2 slope=texture(wood_relief,grain_uv).rg*2.-1.;
 vec2 iron_slope=texture(iron_relief,local_point.xy*7.7).rg*2.-1.;
 grad+=planar*wood*(up_view*slope.x-right_view*slope.y)*.24;
 grad+=planar*(1.-wood)*(right_view*iron_slope.x-up_view*iron_slope.y)*.10;
 NORMAL=normalize(n+grad-n*dot(n,grad));
}
