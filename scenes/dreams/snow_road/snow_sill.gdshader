shader_type spatial;
render_mode blend_mix,cull_disabled;
uniform sampler2D powder:source_color,filter_linear_mipmap,repeat_enable;
varying vec3 point_world;
void vertex(){point_world=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){
 vec3 grains=texture(powder,point_world.xz*.83).rgb;
 float wind=.045*sin(UV.y*39.0)+.042*sin(UV.y*72.0)+.032*sin(UV.y*110.0);
 float softness=pow(smoothstep(.0,.24,UV.x)*(1.-smoothstep(.53+wind,1.,UV.x)),1.35);
 ALPHA=softness*.96;
 ALBEDO=mix(grains,vec3(.73,.79,.85),.34);
 ROUGHNESS=.92;
}
