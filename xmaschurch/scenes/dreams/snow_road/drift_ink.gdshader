shader_type spatial;
render_mode unshaded, shadows_disabled, cull_disabled, depth_draw_opaque, fog_disabled;
// The object's true opaque depth is essential: an alpha-faded particle at this
// point would sample the sky depth and disappear under the fog compositor.
uniform sampler2D faded_map: source_color,hint_default_white,filter_linear_mipmap,repeat_enable;
uniform vec4 original:source_color=vec4(1.);
uniform vec3 uv_factor=vec3(1.);
uniform vec2 uv_bias=vec2(0.);
uniform float inner_water=0.;
uniform float photo_memory=0.;
uniform float batch_colours=0.;
uniform float liquid_front_z=-349.9;
instance uniform float suspended_presence:hint_range(0.,1.)=1.;
varying vec3 object_point;
varying vec3 world_point;
varying vec3 world_normal;
void vertex(){object_point=VERTEX;world_point=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;world_normal=normalize(MODEL_NORMAL_MATRIX*NORMAL);}
float ink_grain(vec3 cell){
 vec3 p=fract(cell*vec3(.1031,.11369,.13787));
 p+=dot(p,p.yzx+19.19);
 return fract((p.x+p.y)*p.z);
}
void fragment(){
 // A stable, object-space coverage ramp retains real depth. Putting the
 // furnishings in the transparent queue made the atmosphere sample sky
 // behind them and erased them, or snapped the depth on at full opacity.
 if(suspended_presence<.999){
   if(ink_grain(floor(object_point*155.))>=suspended_presence){discard;}
 }
 vec4 pigment=texture(faded_map,UV*uv_factor.xy+uv_bias)*original;
 pigment.rgb*=mix(vec3(1.),COLOR.rgb,batch_colours);
 if(pigment.a<.34){discard;}
 float v=clamp(dot(pigment.rgb,vec3(.22,.65,.13)),0.,1.);
 vec3 world_n=normalize(world_normal);
 float facet=pow(max(0.,dot(world_n,normalize(vec3(.50,.65,.57)))),.6);
 float paper=.72+.34*facet+.15*max(0.,-world_n.y);
 vec3 air=mix(vec3(.003,.0045,.0078),vec3(.026,.037,.056),.20+.64*sqrt(v))*paper;
 // A limited blue-grey value scale replaces bright source textures. Beer-law
 // absorption follows metres behind the front of the real tilted bottle.
 float path=max(0.,liquid_front_z-world_point.z);
 vec3 ink=vec3(.0024,.0058,.0068)+vec3(.013,.021,.021)*sqrt(v);
 ink*=vec3(.77,.90,.94)*exp(-vec3(.102,.066,.057)*path);
 vec3 water=mix(vec3(.0032,.0075,.0082),ink,.80)*(.72+.28*clamp(paper-.14,.54,1.));
 water=mix(water,(pigment.rgb*vec3(.14,.21,.23)+vec3(.008,.026,.028))*exp(-path*.079),photo_memory);
 ALBEDO=mix(air,water,inner_water);
}
