shader_type canvas_item;
render_mode unshaded;
#include "res://addons/sprite_rig/live/sleeve_warp.gdshaderinc"
varying vec4 tint;
void vertex(){ tint=COLOR; }
void fragment(){
	mat2 pullback;
	vec2 p=sleeve_uv(UV,pullback);
	if(any(lessThan(p,vec2(0.))) || any(greaterThan(p,vec2(1.)))) discard;
	COLOR=texture(TEXTURE,p)*tint;
}
