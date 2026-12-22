shader_type spatial;
render_mode cull_disabled,depth_prepass_alpha;
uniform sampler2D weave:source_color,filter_linear_mipmap,repeat_disable;
uniform vec2 cloth_size=vec2(.15,.14);
uniform float hang=0.;
uniform float swing=0.;
uniform bool passage_air=false;
#define SNOW_AIR_TEXTURE_PROFILE
#include "res://scenes/dreams/snow_road/snow_air.gdshaderinc"
void vertex(){
	float tail=smoothstep(.23,.91,UV.y);
	VERTEX.x= (UV.x-.5)*cloth_size.x+tail*swing*.061;
	VERTEX.y=(.5-UV.y)*cloth_size.y;
	VERTEX.z=sin(UV.y*4.+.36)*tail*(.014*hang+.012*swing);
}
void fragment(){
	vec4 c=texture(weave,UV);if(c.a<.005){discard;}
	ALBEDO=c.rgb;ALPHA=c.a;ROUGHNESS=.96;SPECULAR=.09;EMISSION=c.rgb*.25;
	if (passage_air) {
		vec3 path = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - CAMERA_POSITION_WORLD;
		float metres = length(path);
		vec4 mist = snow_air_along(CAMERA_POSITION_WORLD, path / max(.001, metres), min(178.0, metres), 10);
		ALBEDO *= mist.a;
		EMISSION = EMISSION * mist.a + mist.rgb * (1.0 - mist.a);
		SPECULAR *= mist.a;
	}
}
