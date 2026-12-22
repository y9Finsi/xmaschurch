shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, depth_test_disabled, fog_disabled;
uniform sampler2D depth_map:hint_depth_texture,repeat_disable,filter_nearest;
#include "res://scenes/dreams/snow_road/snow_air.gdshaderinc"
void vertex(){POSITION=vec4(VERTEX.xy,1.,1.);}
void fragment(){
 float depth=texture(depth_map,SCREEN_UV).r;
 vec3 ndc=vec3(SCREEN_UV*2.-1.,depth);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
 ndc.z=depth*2.-1.;
#endif
 vec4 local=INV_PROJECTION_MATRIX*vec4(ndc,1.);
 vec3 direction=normalize(local.xyz);
 vec3 ray=normalize((INV_VIEW_MATRIX*vec4(direction,0.)).xyz);
 vec3 cam=CAMERA_POSITION_WORLD;
 // Real depth, including during a turn. Do not clamp rays to a selected
 // room plane: that made objects behind it jump between two fog depths.
 float segment=min(178.,length(local.xyz)/max(.0001,local.w));
 vec4 fog=snow_air_along(cam,ray,segment,10);
 ALBEDO=fog.rgb;
 ALPHA=1.-fog.a;
}
