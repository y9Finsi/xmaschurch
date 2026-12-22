shader_type canvas_item;
render_mode unshaded;
#include "res://addons/sprite_rig/live/staged_painted_eyes.gdshaderinc"
uniform float glow=0.;
void fragment(){
	vec2 sample_at=staged_eye_uv(UV);
	vec4 ink=texture(TEXTURE,sample_at);
	vec2 center=UV.x<.4888?eye_left:eye_right;
	vec2 pupil=(sample_at-center)/max(eye_radius,vec2(.001));
	ink.rgb+=vec3(.40,.05,.025)*glow*(1.-smoothstep(.05,.43,length(pupil)));
	ink.a=staged_eye_alpha(ink.a);
	COLOR=ink;
}
