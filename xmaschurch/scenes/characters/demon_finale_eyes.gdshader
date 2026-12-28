shader_type canvas_item;
render_mode unshaded;
#include "res://addons/sprite_rig/live/staged_painted_eyes.gdshaderinc"
uniform float glow=0.;
void fragment(){
	vec2 canvas_at=staged_eye_canvas_uv(UV);
	vec2 span=max(uv_rect.zw-uv_rect.xy,vec2(.0001));
	vec2 sample_at=(canvas_at-uv_rect.xy)/span;
	vec4 ink=texture(TEXTURE,sample_at);
	float seam=eye_seam>0.?eye_seam:(eye_left.x+eye_right.x)*.5;
	vec2 center=canvas_at.x<seam?eye_left:eye_right;
	vec2 pupil=(canvas_at-center)/max(eye_radius,vec2(.001));
	ink.rgb+=vec3(.40,.05,.025)*glow*(1.-smoothstep(.05,.43,length(pupil)));
	ink.a=staged_eye_alpha(ink.a);
	COLOR=ink;
}
