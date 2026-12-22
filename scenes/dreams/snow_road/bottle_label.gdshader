shader_type spatial;
render_mode cull_disabled, depth_draw_never, fog_disabled;
#include "res://scenes/dreams/snow_road/snow_air.gdshaderinc"
uniform sampler2D water_mark: source_color,filter_linear_mipmap,repeat_disable;
uniform float paper_read=0.;
varying vec3 point_world;
void vertex(){point_world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
	vec4 paper=texture(water_mark,UV);
	float metres=length(point_world-CAMERA_POSITION_WORLD);
	vec4 fog=snow_air_along(CAMERA_POSITION_WORLD,(point_world-CAMERA_POSITION_WORLD)/max(.001,metres),min(178.,metres),6);
	ALBEDO=paper.rgb*vec3(.84,.81,.76)*fog.a;
	EMISSION=paper.rgb*vec3(.046,.038,.027)*fog.a+fog.rgb*(1.-fog.a);
	ROUGHNESS=.86;
	SPECULAR=.26*fog.a;
	ALPHA=paper.a*paper_read;
}
