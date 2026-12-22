shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
#include "res://addons/sprite_rig/live/paint.gdshaderinc"
#include "res://addons/sprite_rig/live/paper.gdshaderinc"
#include "res://addons/sprite_rig/live/light.gdshaderinc"
uniform sampler2D art : source_color, filter_linear_mipmap,repeat_disable;
uniform float relief = .7;
uniform float emissive;
uniform int billboard;
uniform bool pixel_art;
uniform float cutoff;

void vertex(){
	if(billboard==1 || billboard==2){
		vec3 up=billboard==2 ? vec3(0.,1.,0.) : INV_VIEW_MATRIX[1].xyz;
		vec3 side=cross(up,INV_VIEW_MATRIX[2].xyz);
		side=length(side)<.001 ? INV_VIEW_MATRIX[0].xyz : normalize(side);
		MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(side*length(MODEL_MATRIX[0].xyz),0.),
			vec4(up*length(MODEL_MATRIX[1].xyz),0.),vec4(cross(side,up),0.),MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX=transpose(inverse(mat3(MODELVIEW_MATRIX)));
	}
}
void fragment(){
	vec2 p=live_uv(UV);
	vec2 dims=vec2(textureSize(art,0));
	vec2 sample_uv=pixel_art ? (floor(p*dims)+.5)/dims : p;
	vec4 ink=textureLod(art,sample_uv,0.)*COLOR;
	if(ink.a<.003)discard;
	NORMAL_MAP=paper_normal(art,p,live_zone.xy,relief);
	ALBEDO=ink.rgb*(1.-emissive);
	EMISSION=ink.rgb*emissive;
	ROUGHNESS=.94;
	SPECULAR=.12;
	ALPHA=ink.a;
	if(cutoff>0. && texture(art,sample_uv).a<cutoff) discard;
	light_coord=p;
	surface_response=vec3(.11,1.-texture(art,p+vec2(.004,.002)).a,0.);
}
