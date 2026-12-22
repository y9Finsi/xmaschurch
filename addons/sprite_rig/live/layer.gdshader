shader_type canvas_item;
render_mode unshaded;
#include "res://addons/sprite_rig/live/staged_painted_eyes.gdshaderinc"
uniform bool staged_eye_layer=false;
uniform sampler2D slope : hint_normal, filter_linear, repeat_disable;
uniform sampler2D field : filter_linear, repeat_disable;
uniform vec4 crop;
uniform float part;
uniform float volume;
uniform bool has_field;
uniform bool has_slope;
uniform vec4 join_zone;
varying vec2 axis;
void vertex(){
	axis=normalize(MODEL_MATRIX[0].xy);
}
void fragment(){
	vec2 ink_uv=staged_eye_layer?staged_eye_uv(UV):UV;
	vec4 source=texture(TEXTURE,ink_uv);
	if(source.a<.015)discard;
	if(staged_eye_layer)source.a=staged_eye_alpha(source.a);
	vec2 v=(ink_uv-crop.xy)/crop.zw;
	vec2 fine=has_slope?texture(slope,ink_uv).xy*2.-1.:vec2(0.);
	vec2 hull=has_field ? texture(field,v).xy*2.-1. : vec2(0.);
	if(!has_field && !has_slope){
		vec2 dx=vec2(.035,0.),dy=vec2(0.,.021);
		hull=.58*vec2(texture(TEXTURE,UV-dx).a-texture(TEXTURE,UV+dx).a,
			texture(TEXTURE,UV-dy).a-texture(TEXTURE,UV+dy).a);
	}
	hull.y=-hull.y;
	vec2 grad=fine*1.18+hull*volume;
	if(join_zone.z>0. && join_zone.w>0.){
		vec2 arm=(UV-join_zone.xy)/join_zone.zw;
		grad=mix(grad,vec2(arm.x*.15,-arm.y*.74),1.-smoothstep(.45,1.,length(arm)));
	}
	vec2 n=mat2(vec2(axis.x,-axis.y),vec2(axis.y,axis.x))*normalize(vec3(grad,1.)).xy;
	COLOR=vec4(.5+.5*n,part,source.a);
}
