shader_type spatial;
render_mode blend_mix,depth_prepass_alpha,cull_disabled;
#include "res://addons/sprite_rig/live/paint.gdshaderinc"
uniform sampler2D live_albedo : source_color,filter_linear,repeat_disable;
uniform sampler2D relief_map : hint_normal,filter_linear_mipmap,repeat_disable;
uniform vec4 tint : source_color = vec4(1.);
uniform float relief_depth = 0.;
uniform float readable_fill = 0.;
uniform int facing_mode = 0;
uniform vec4 live_body = vec4(0.);
uniform sampler2D stack : filter_linear,repeat_disable;
uniform bool use_stack;
#define LIVE_STACK
#include "res://addons/sprite_rig/live/light.gdshaderinc"
uniform vec2 sheet_size = vec2(1.);
// Opt-in authored stage card only. Art UVs and relief follow the
// displacement, while each boot is lifted/planted on its own beat.
uniform vec3 stage_boot_left = vec3(0.);
uniform vec3 stage_boot_right = vec3(0.);

void vertex(){
	if(facing_mode==0){
		vec3 front=normalize(mat3(MODEL_MATRIX)*vec3(sin(live_pose.x),0.,cos(live_pose.x)));
		vec3 up=normalize(MODEL_MATRIX[1].xyz);
		vec3 side=normalize(cross(up,front));
		MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(side*length(MODEL_MATRIX[0].xyz),0.),vec4(up*length(MODEL_MATRIX[1].xyz),0.),vec4(front,0.),MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX=transpose(inverse(mat3(MODELVIEW_MATRIX)));
	}
	float head=1.-smoothstep(anatomy.y-.045,anatomy.y+.04,UV.y);
	float bend=facing_mode==0?live_pose.y*head:0.;
	float dy=(anatomy.y-UV.y)*sheet_size.y;
	float upper=1.-smoothstep(.22,.65,UV.y);
	VERTEX.x+=sheet_size.x*(live_body.x*(1.-smoothstep(.44,.93,UV.y))+(facing_mode==0?.008*head*live_body.w:0.));
	VERTEX.z+=sheet_size.y*live_body.y*.026*upper;
	VERTEX.y+=(cos(bend)-1.)*dy;
	float dome=1./(1.+12.*pow(abs(UV.x-anatomy.x),2.));
	VERTEX.z+=sheet_size.y*(live_pose.w*(dome-.6)*(1.-smoothstep(.51,.94,UV.y)))+sin(bend)*dy;
	if(facing_mode==2){
		vec3 boot=mix(stage_boot_left,stage_boot_right,smoothstep(.458,.522,UV.x));
		VERTEX+=boot*smoothstep(.53,.95,UV.y);
	}
}

void fragment(){
	vec2 p=live_uv(UV);
	p.x+=live_body.z*.002*sin(p.y*124.+live_motion.z*6.)*(1.-smoothstep(.02,.11,p.y));
	vec4 ink=texture(live_albedo,p)*tint;
	if(facing_mode==2 && ink.a<.0015)discard;
	vec4 layers=texture(stack,p);
	vec3 n=texture(relief_map,p).rgb;
	if(use_stack && layers.a>.12)n=vec3(layers.rg/max(.01,layers.a),1.);
	float hair=use_stack?1.-smoothstep(.025,.06,abs(layers.b-.78)):0.;
	float cloth=1.-smoothstep(.02,.17,ink.r-ink.b);
	float gloss=mix(mix(.22,.09,cloth),.66,hair);
	float edge=1.-texture(live_albedo,p+vec2(.002,-.001)).a;
	float chin=1.-smoothstep(.01,.055,length((p-(anatomy.xy+vec2(0.,.015)))*vec2(.46,1.)));
	float value=dot(ink.rgb,vec3(.21,.72,.07));
	float tone=mix(1.,.92+.12*smoothstep(.08,.24,value),live_style.w);
	ALBEDO=ink.rgb*tone*(1.-chin*.18*live_style.y);
	NORMAL_MAP=n;
	NORMAL_MAP_DEPTH=relief_depth;
	ROUGHNESS=clamp(.96-.22*live_style.z*max(0.,ink.r-ink.b),.55,1.);
	SPECULAR=.16*live_style.z;
	EMISSION=ALBEDO*readable_fill+edge*live_style.x*vec3(.09,.045,.065);
	light_coord=p;
	surface_response=vec3(gloss,edge,layers.b);
	ALPHA=ink.a;
}
