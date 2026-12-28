shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha;
#include "res://addons/sprite_rig/live/paint.gdshaderinc"
#include "res://addons/sprite_rig/live/paper.gdshaderinc"
global uniform bool xmas_character_lite;
#include "res://addons/sprite_rig/live/light.gdshaderinc"
uniform sampler2D art : source_color, filter_linear_mipmap,repeat_disable;
uniform sampler2D sheet_normal : hint_normal, filter_linear_mipmap,repeat_disable;
uniform bool has_sheet_normal=false;
uniform float relief = 1.44;
uniform float emissive;
uniform int billboard;
uniform bool pixel_art;
uniform float cutoff;
uniform vec4 sheet_region = vec4(0.,0.,1.,1.);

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
	vec2 chest=(p-live_zone.xy)/max(live_zone.zw,vec2(.05));
	float chest_weight=exp(-dot(chest,chest)*.65);
	p.y+=.0032*sin(live_motion.z*2.15)*chest_weight;
	vec2 dims=vec2(textureSize(art,0));
	vec2 sample_uv=pixel_art ? (floor(p*dims)+.5)/dims : p;
	vec4 source=textureLod(art,clamp(sample_uv,sheet_region.xy,sheet_region.zw),0.);
	source.a*=step(sheet_region.x,sample_uv.x)*step(sheet_region.y,sample_uv.y)*step(sample_uv.x,sheet_region.z)*step(sample_uv.y,sheet_region.w);
	float authored_alpha=source.a;
	source=paper_cut_sample_region(art,p,source,sheet_region,live_motion.z,live_motion.w,true);
	float body=paper_body_fraction(authored_alpha,source.a);
	paper_light_coverage=body;
	vec4 ink=source*COLOR;
	if(ink.a<.003)discard;
	NORMAL_MAP=has_sheet_normal?texture(sheet_normal,p).rgb:paper_normal(art,p,live_zone.xy,1.);
	NORMAL_MAP_DEPTH=relief*body;
	ALBEDO=ink.rgb*(1.-emissive);
	EMISSION=ink.rgb*emissive;
	ROUGHNESS=.94;
	SPECULAR=.12*body;
	ALPHA=ink.a;
	if(cutoff>0. && source.a<cutoff) discard;
	light_coord=p;
	surface_response=vec3(.11,1.-texture(art,p+vec2(.004,.002)).a,0.);
}
